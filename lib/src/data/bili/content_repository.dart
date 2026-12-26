import '../../core/constants/bili_constants.dart';
import '../../core/error/bili_exception.dart';
import '../../player/playback_service.dart';
import 'bili_client.dart';
import 'models/bili_models.dart';

/// 内容协议仓库：视频搜索、稿件详情（含分 P / 合集）、DASH 音频取流。
///
/// 红线（API.md 2.1 / AGENTS 铁律 12）：
/// - **不做**「10 分钟以下」过滤、不做分区/关键词过滤，原样返回全部结果；
/// - `cid` 未知时先用详情补全并缓存，禁止每次切歌重复请求 view。
class ContentRepository {
  ContentRepository(
    this._client, {
    this.riskRetryDelay = const Duration(milliseconds: 600),
  });

  final BiliClient _client;

  /// `v_voucher` 风控包重试前等待时长（测试可注入 Duration.zero）。
  final Duration riskRetryDelay;

  final Map<String, VideoDetail> _detailCache = {};
  final Map<String, Future<VideoDetail>> _detailInflight = {};

  /// 搜索视频稿件（`search_type` 固定为 `video`，v0.1 不做 UP 主搜索）。
  ///
  /// 风控包处理（API.md 2.1）：`code == 0` 但 `data.v_voucher` 非空时，
  /// 延迟 600ms 并**临时去掉 `buvid3`**（其他 Cookie 照常）重试一次；
  /// 重试仍是风控包则抛自定义码 `-1001`，绝不无限重试。
  /// `result` 为空/null 且没有 `v_voucher` 属于正常空结果。
  Future<VideoSearchPage> searchVideos(String keyword, {int page = 1}) async {
    final kw = keyword.trim();
    if (kw.isEmpty) {
      return const VideoSearchPage(
        items: [],
        page: 1,
        numPages: 0,
        hasMore: false,
      );
    }

    final first = await _doSearchOnce(kw, page);
    if (!first.hitRiskControl) return first.page;

    await Future<void>.delayed(riskRetryDelay);
    final jar = _client.cookieJar;
    jar.skipBuvid3 = true;
    try {
      final second = await _doSearchOnce(kw, page);
      if (second.hitRiskControl) {
        throw const BiliApiException(-1001, '搜索被风控，请稍后再试');
      }
      return second.page;
    } finally {
      jar.skipBuvid3 = false;
    }
  }

  Future<_SearchOutcome> _doSearchOnce(String keyword, int page) async {
    final data = await _client.getApiData(
      '${BiliConstants.apiBase}/x/web-interface/wbi/search/type',
      query: {'keyword': keyword, 'search_type': 'video', 'page': '$page'},
    );

    final voucher = data['v_voucher'];
    final hitRisk = voucher is String && voucher.isNotEmpty;

    final rawList = (data['result'] as List?) ?? const [];
    final items = <VideoSearchItem>[];
    if (!hitRisk) {
      for (final e in rawList) {
        if (e is Map) {
          final item = VideoSearchItem.fromJson(Map<String, dynamic>.from(e));
          if (item.bvid.isNotEmpty) items.add(item);
        }
      }
    }
    final numPages = (data['numPages'] as num?)?.toInt() ?? 0;
    // 不传 page_size（B 站默认每页 20 条），分页是否还有下一页按 API.md 2.1 判定。
    final hasMore = numPages > page || items.length >= 20;
    return _SearchOutcome(
      VideoSearchPage(
        items: items,
        page: (data['page'] as num?)?.toInt() ?? page,
        numPages: numPages,
        hasMore: hasMore,
      ),
      hitRisk,
    );
  }

  /// 获取稿件详情（含选集生成、付费标记）；结果按 `bvid` 内存缓存并合并并发请求。
  Future<VideoDetail> videoDetail(
    String bvid, {
    bool forceRefresh = false,
  }) async {
    final key = bvid.trim();
    if (key.isEmpty) {
      throw const BiliApiException(-400, 'bvid 不能为空');
    }
    if (!forceRefresh) {
      final cached = _detailCache[key];
      if (cached != null) return cached;
      final inflight = _detailInflight[key];
      if (inflight != null) return inflight;
    }

    final fut = _client
        .getApiData(
          '${BiliConstants.apiBase}/x/web-interface/wbi/view',
          query: {'bvid': key},
        )
        .then((data) {
          final detail = VideoDetail.fromJson(data, fallbackBvid: key);
          _detailCache[key] = detail;
          return detail;
        })
        .whenComplete(() {
          _detailInflight.remove(key);
        });
    _detailInflight[key] = fut;
    return fut;
  }

  /// 请求 DASH 播放地址。基线参数与 BiliPod 一致，不传 `qn`。
  Future<PlayUrlResult> playUrl(String bvid, int cid) async {
    if (cid <= 0) {
      throw const BiliApiException(-400, 'cid 无效（<=0），请先通过详情补全 cid');
    }
    final data = await _client.getApiData(
      '${BiliConstants.apiBase}/x/player/wbi/playurl',
      query: {
        'bvid': bvid,
        'cid': '$cid',
        'fnval': '16',
        'fnver': '0',
        'fourk': '1',
        'platform': 'pc',
      },
    );
    return PlayUrlResult.fromJson(data);
  }

  /// 从 playurl 结果中按音质偏好挑选流并组装 `StreamInfo`（供阶段 3 播放器直接使用）。
  ///
  /// 安全与播放红线（API.md 0.2 / 4.2）：
  /// - `headers` 固定使用桌面 [BiliConstants.mediaUa] + Referer + Origin，绝不用移动端 UA；
  /// - 已登录（存在 `SESSDATA`）时附 `Cookie: SESSDATA=...`；
  /// - 有效期取直链 `deadline` 参数，缺省按当前时间 + 2 小时估算，`StreamInfo.isExpiredAt` 自带 5 分钟余量。
  StreamInfo buildStreamInfo(PlayUrlResult result, AudioQuality quality) {
    final picked = pickDashAudio(result.audios, quality);
    final url = picked?.baseUrl ?? result.fallbackUrl;
    if (url == null || url.isEmpty) {
      throw const BiliApiException(-404, '未获取到可播放音频地址（请尝试登录或检查稿件权限）');
    }

    final headers = <String, String>{
      'User-Agent': BiliConstants.mediaUa,
      'Referer': BiliConstants.referer,
      'Origin': BiliConstants.origin,
    };
    final sessdata = _client.cookieJar.valueOf('SESSDATA');
    if (sessdata != null && sessdata.isNotEmpty) {
      headers['Cookie'] = 'SESSDATA=$sessdata';
    }

    final now = DateTime.now();
    var expiresAt = now.add(const Duration(hours: 2));
    final deadlineSec = int.tryParse(
      Uri.tryParse(url)?.queryParameters['deadline'] ?? '',
    );
    if (deadlineSec != null) {
      final fromDeadline = DateTime.fromMillisecondsSinceEpoch(
        deadlineSec * 1000,
      );
      if (fromDeadline.isAfter(now)) expiresAt = fromDeadline;
    }

    return StreamInfo(
      url: url,
      headers: headers,
      expiresAt: expiresAt,
      qualityId: picked?.id ?? 0,
      bandwidth: picked?.bandwidth ?? 0,
      mimeType: picked?.mimeType ?? '',
    );
  }

  void clearCache() {
    _detailCache.clear();
    _detailInflight.clear();
  }
}

class _SearchOutcome {
  const _SearchOutcome(this.page, this.hitRiskControl);

  final VideoSearchPage page;
  final bool hitRiskControl;
}
