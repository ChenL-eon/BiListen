import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../bili/bili_client.dart';
import '../../core/constants/bili_constants.dart';
import 'lrc_parser.dart';
import 'lyric_models.dart';

/// 歌词手动匹配记忆的持久化存储抽象（纯 Dart 接口，生产实现用 `shared_preferences`）。
abstract interface class LyricsManualMatchStore {
  Future<String?> readAllJson();
  Future<bool> writeAllJson(String json);
}

/// 二期 9C：歌词仓库（B 站 CC 字幕优先 + 网易云公开 LRC 文本兜底）。
///
/// 安全与协议红线（严格遵守）：
/// 1. **B 站接口请求只经 [BiliClient]**（`/x/player/wbi/v2` 由 BiliClient 自动 WBI 签名与带 Cookie）；
/// 2. **字幕静态 JSON 与网易云歌词请求均使用独立 Dio 实例**，绝不挂 B 站 Cookie 拦截器、
///    绝不发送 `Cookie` / `SESSDATA`；字幕静态文件只请求白名单 CDN 域名（`hdslb.com` / `bilibili.com`）；
/// 3. **音频流始终 100% 来自 B 站 `playurl`**，本仓库只拉歌词文本与元信息，绝不下载或播放第三方音频；
/// 4. 不做付费绕过、不做 10 分钟过滤、不修改 B 站云端数据。
/// 手动歌词搜索遇到网络超时、HTTP/业务状态非 200 等异常时抛出（供 UI 区分「真无结果」）。
class LyricsSearchException implements Exception {
  const LyricsSearchException(this.message);

  final String message;

  @override
  String toString() => 'LyricsSearchException: $message';
}

/// 内部信号：网易云节流队列中的任务在真正发出请求前已被切歌/销毁作废，直接跳过重试与退避。
class _LyricsQueueSkipException implements Exception {
  const _LyricsQueueSkipException();
}

class LyricsRepository {
  LyricsRepository({
    required BiliClient biliClient,
    Dio? neteaseDio,
    Dio? subtitleDio,
    bool Function()? isLoggedIn,
    this.manualStore,
    this.requestTimeout = const Duration(seconds: 6),
    this.searchRetryDelay = const Duration(milliseconds: 350),
    this.durationToleranceMs = 30000,
    Duration? minNeteaseInterval,
  }) : _biliClient = biliClient,
       _neteaseDio =
           neteaseDio ??
           Dio(
             BaseOptions(
               baseUrl: 'https://music.163.com',
               responseType: ResponseType.plain,
               connectTimeout: requestTimeout,
               receiveTimeout: requestTimeout,
               validateStatus: (s) => s != null && s < 600,
               headers: <String, String>{
                 'User-Agent': _neteaseUa,
                 'Referer': 'https://music.163.com/',
                 'Accept': 'application/json, text/plain, */*',
               },
             ),
           ),
       _subtitleDio =
           subtitleDio ??
           Dio(
             BaseOptions(
               responseType: ResponseType.plain,
               connectTimeout: requestTimeout,
               receiveTimeout: requestTimeout,
               validateStatus: (s) => s != null && s < 600,
               headers: <String, String>{
                 'User-Agent': BiliConstants.mediaUa,
                 'Referer': BiliConstants.referer,
               },
             ),
           ),
       _isLoggedIn = isLoggedIn ?? (() => biliClient.cookieJar.hasSessdata),
       _minNeteaseInterval =
           minNeteaseInterval ?? const Duration(milliseconds: 450) {
    // 防御性确保即使调用方传入自定义 Dio，网易云请求也绝不携带 Cookie 头。
    _neteaseDio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          options.headers.remove('Cookie');
          options.headers.remove('cookie');
          options.headers['Referer'] = 'https://music.163.com/';
          options.headers['User-Agent'] = _neteaseUa;
          handler.next(options);
        },
      ),
    );
  }

  static const String _neteaseUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';

  static const String manualMatchPrefsKey = 'biting.lyrics.manual_matches';
  static const int _maxRememberedMatches = 200;

  final BiliClient _biliClient;
  final Dio _neteaseDio;
  final Dio _subtitleDio;
  final bool Function() _isLoggedIn;
  final LyricsManualMatchStore? manualStore;
  final Duration requestTimeout;

  /// 单次搜索遇网络超时/连接异常时的重试退避间隔（真空结果不触发重试）。
  final Duration searchRetryDelay;

  /// 自动匹配时允许的分集时长最大偏差（默认 30 秒；超出则交给用户确认候选防止错配）。
  final int durationToleranceMs;

  /// 网易云请求最小间隔节流，避免快速切歌高频打公开接口触发风控。
  final Duration _minNeteaseInterval;
  Future<void> _neteaseChain = Future<void>.value();
  DateTime _lastNeteaseAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// 手动匹配记忆缓存（`trackKey -> {'songId', 'name', 'artist'}`）。
  Map<String, Map<String, dynamic>>? _manualCache;

  /// 当前进程内已解析结果缓存（手动重搜不读此缓存）。
  final Map<String, LyricResolveResult> _sessionCache =
      <String, LyricResolveResult>{};

  /// 把给定 `[task]` 包进网易云串行节流队列（测试注入 fake Dio 时设 `minNeteaseInterval: Duration.zero` 即零等待）。
  /// [shouldSkip] 在排队执行前与节流 sleep 后各检查一次：一旦切歌作废，直接抛 [_LyricsQueueSkipException]
  /// 跳过真实网络请求，且**不更新 `_lastNeteaseAt`**（不占节流配额、不拖慢排在新歌后面的用户手动重搜）。
  Future<T> _scheduleNetease<T>(
    Future<T> Function() task, {
    bool Function()? shouldSkip,
  }) {
    final completer = Completer<T>();
    _neteaseChain = _neteaseChain.then((_) async {
      if (shouldSkip?.call() ?? false) {
        completer.completeError(const _LyricsQueueSkipException());
        return;
      }
      final now = DateTime.now();
      final elapsed = now.difference(_lastNeteaseAt);
      if (elapsed < _minNeteaseInterval) {
        await Future<void>.delayed(_minNeteaseInterval - elapsed);
      }
      if (shouldSkip?.call() ?? false) {
        completer.completeError(const _LyricsQueueSkipException());
        return;
      }
      _lastNeteaseAt = DateTime.now();
      try {
        completer.complete(await task());
      } on Object catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  static String trackKeyOf(String bvid, int? cid) => '$bvid:${cid ?? 0}';

  /// 从 B 站标题/分集名清洗出适合搜歌词的关键词。
  ///
  /// 只剔除内容含噪声词（Hi-Res/无损/中字/字幕/Official MV 等）的方头括号块；若方括号里是歌名
  /// （如 `【夜に駆ける】`）只去括号保留歌名文字，防止误删真实歌名。
  static String cleanKeywordFromTitle(String rawTitle, {String? partTitle}) {
    String pick(String s) {
      var t = s.trim();
      // 1) 清理方头括号块：噪声块整块去掉，非噪声块去括号留字。
      t = t.replaceAllMapped(RegExp(r'【([^】]*)】|\[([^\]]*)\]'), (m) {
        final inner = (m.group(1) ?? m.group(2) ?? '').trim();
        final isNoise = RegExp(
          r'hi-?res|24bit|48khz|无损|中字|字幕|歌词|翻译|音源|音频|高音质|音质|画质|'
          r'4k|8k|1080p|720p|60帧|超清|高清|官方|mv|music video|official|纯享',
          caseSensitive: false,
        ).hasMatch(inner);
        if (isNoise) return ' ';
        // 若括号块包含日文/中文长句且前后紧跟文字，直接保留 inner。
        return ' $inner ';
      });
      // 2) 去除书名号类符号保留内部文字。
      t = t.replaceAll(RegExp(r'[《》〈〉「」『』【】\[\]]'), ' ');
      // 3) 去除英文宣传短语（保留 "From THE FIRST TAKE" 等版本标识，有利于区分版本）。
      t = t.replaceAll(
        RegExp(
          r'\b(official\s+(music\s+)?video|official\s+mv|music\s+video|lyric\s+video|lyrics)\b',
          caseSensitive: false,
        ),
        ' ',
      );
      // 4) 压缩空白、清理两端孤立分隔符。
      t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
      t = t.replaceAll(RegExp(r'^[\s\-—–_｜|:：,，、·]+|[\s\-—–_｜|:：,，、·]+$'), '');
      return t.trim();
    }

    final part = partTitle?.trim() ?? '';
    final partPicked = part.isNotEmpty ? pick(part) : '';
    // 护栏：自动投稿分集名常为 `Video_179...第2版` / 纯数字集号等无意义串，不能替代主标题歌名。
    if (partPicked.isNotEmpty && !_isMeaninglessPartTitle(partPicked)) {
      return partPicked;
    }
    final fromTitle = pick(rawTitle);
    if (fromTitle.isNotEmpty) return fromTitle;
    return rawTitle.trim();
  }

  /// 分集名是否为系统/搬运默认无意义串（如 `Video_1793868048939_667`、`P1`、纯集号）。
  static bool _isMeaninglessPartTitle(String s) {
    final t = s.trim();
    if (t.isEmpty) return true;
    // 含 6 位以上连续数字时间戳的分集名通常是自动文件名。
    if (RegExp(r'\d{6,}').hasMatch(t)) return true;
    return RegExp(
      r'^(video[_\s-]?.*|studio[_\s-]?video.*|part\s*\d+.*|p\s*\d+.*|分[ppP]\s*\d*|[\d\s第集期话版\-—–_｜|:：.]+)$',
      caseSensitive: false,
    ).hasMatch(t);
  }

  /// 主关键词搜不到时的短关键词兜底（优先取连字符首段歌名，避免取末段歌手名搜出其它歌曲）。
  static String fallbackShortKeyword(String keyword) {
    final parts = keyword
        .split(RegExp(r'\s+[-—–－]\s+|[-—–－]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.length >= 2) {
      final first = parts.first;
      if (first.length >= 2 && first != keyword) return first;
    }
    return '';
  }

  /// 解析当前曲目的歌词（自动优先用户手动选过的版本，其次 B 站 CC，最后网易云按时长优选）。
  ///
  /// [ignoreSessionCache] 为 true 时绕开内存会话缓存重新匹配，但仍优先尊重用户手动记忆
  /// （用于引擎后报真实分集时长时自动修正被整稿估值时长污染的首搜，绝不覆盖用户手动选词）。
  Future<LyricResolveResult> resolveLyrics({
    required String bvid,
    required int? cid,
    required String title,
    String? partTitle,
    String? upName,
    required int durationMs,
    bool forceRefresh = false,
    bool ignoreSessionCache = false,
    bool Function()? shouldSkip,
  }) async {
    bool skipped() => shouldSkip?.call() ?? false;
    if (skipped()) return LyricResolveResult.empty('');
    final key = trackKeyOf(bvid, cid);
    if (!forceRefresh &&
        !ignoreSessionCache &&
        _sessionCache.containsKey(key)) {
      return _sessionCache[key]!;
    }

    // 1) 用户手动选过的版本优先（尊重用户选择，不强制时长容差）。
    if (!forceRefresh) {
      final remembered = await _readManualMatch(key);
      if (remembered != null) {
        final songId = (remembered['songId'] as num?)?.toInt() ?? 0;
        if (songId > 0) {
          final rawName = '${remembered['name'] ?? ''}'.trim();
          final rawArtist = '${remembered['artist'] ?? ''}'.trim();
          final label = rawArtist.isEmpty ? rawName : '$rawName · $rawArtist';
          final rememberedBundle = await _fetchNeteaseBundleById(
            trackKey: key,
            songId: songId,
            sourceLabel: label.isEmpty ? '网易云歌词' : label,
            shouldSkip: shouldSkip,
          );
          if (skipped()) {
            // 切歌作废：绝不继续走到下面误删用户的手动记忆。
            return LyricResolveResult.empty('');
          }
          if (rememberedBundle != null) {
            final res = LyricResolveResult.bundle(rememberedBundle);
            _sessionCache[key] = res;
            return res;
          }
          // 手动记忆拉取失败则清掉该记忆，继续走自动流程。
          await _removeManualMatch(key);
        }
      }
    }

    if (skipped()) return LyricResolveResult.empty('');
    // 2) B 站 CC 字幕优先：仅登录态（有 SESSDATA）才查——2026-12-29 实测游客 `subtitles` 恒空。
    if (_isLoggedIn() && cid != null && cid > 0) {
      final ccBundle = await _tryBiliCc(bvid: bvid, cid: cid, trackKey: key);
      if (skipped()) return LyricResolveResult.empty('');
      if (ccBundle != null) {
        final res = LyricResolveResult.bundle(ccBundle);
        _sessionCache[key] = res;
        return res;
      }
    }

    if (skipped()) return LyricResolveResult.empty('');
    // 3) 网易云公开 LRC 文本兜底。
    final kw1 = cleanKeywordFromTitle(title, partTitle: partTitle);
    var candidates = await searchCandidates(kw1, shouldSkip: shouldSkip);
    if (candidates.isEmpty && !skipped()) {
      final shortKw = fallbackShortKeyword(kw1);
      if (shortKw.isNotEmpty && shortKw != kw1) {
        candidates = await searchCandidates(shortKw, shouldSkip: shouldSkip);
      }
    }
    if (candidates.isEmpty) {
      return LyricResolveResult.empty('未找到匹配歌词，可点击重搜按钮手动输入歌名关键词搜索');
    }

    // 按时长接近度排序候选（时长未知的候选排最后）。
    final ranked = List<LyricCandidate>.from(candidates)
      ..sort((a, b) {
        final da = a.durationMs > 0 && durationMs > 0
            ? (a.durationMs - durationMs).abs()
            : 0x7fffffff;
        final db = b.durationMs > 0 && durationMs > 0
            ? (b.durationMs - durationMs).abs()
            : 0x7fffffff;
        return da.compareTo(db);
      });

    final top = ranked.first;
    if (durationMs > 0 && top.durationMs > 0) {
      final bestDiff = (top.durationMs - durationMs).abs();
      if (bestDiff > durationToleranceMs) {
        // 时长差距过大不盲目自动上屏（防把不同版本歌词配错），交用户从候选中一键确认。
        return LyricResolveResult.candidates(
          ranked.take(8).toList(),
          message: '找到同名歌曲但版本时长差距较大，请手动确认歌词版本',
        );
      }

      // 在时长容差范围内最多尝试前 3 个候选拉 LRC。
      var tried = 0;
      var sawPureMusic = false;
      for (final c in ranked) {
        if (tried >= 3) break;
        if (c.durationMs > 0 &&
            (c.durationMs - durationMs).abs() > durationToleranceMs) {
          break;
        }
        tried++;
        if (skipped()) return LyricResolveResult.empty('');
        final b = await _fetchNeteaseBundleById(
          trackKey: key,
          songId: c.id,
          sourceLabel: '${c.name} · ${c.artist}',
          shouldSkip: shouldSkip,
        );
        if (skipped()) return LyricResolveResult.empty('');
        if (b != null) {
          _sessionCache[key] = LyricResolveResult.bundle(b);
          return LyricResolveResult.bundle(b);
        }
        if (_pureMusicCache[c.id] == true) sawPureMusic = true;
      }
      if (sawPureMusic) {
        return LyricResolveResult.empty('该曲目匹配到纯音乐或无词版本，可手动选择其他版本');
      }
      return LyricResolveResult.candidates(
        ranked.take(8).toList(),
        message: '自动候选暂未获取到有效歌词，请手动选择其他版本',
      );
    }

    // 当前分集时长未知：依次尝试前 3 个候选。
    for (final c in ranked.take(3)) {
      if (skipped()) return LyricResolveResult.empty('');
      final b = await _fetchNeteaseBundleById(
        trackKey: key,
        songId: c.id,
        sourceLabel: '${c.name} · ${c.artist}',
        shouldSkip: shouldSkip,
      );
      if (skipped()) return LyricResolveResult.empty('');
      if (b != null) {
        _sessionCache[key] = LyricResolveResult.bundle(b);
        return LyricResolveResult.bundle(b);
      }
    }
    return LyricResolveResult.candidates(ranked.take(8).toList());
  }

  final Map<int, bool> _pureMusicCache = <int, bool>{};

  /// 搜索网易云公开歌词候选（匿名、不带任何 B 站 Cookie）。
  /// [throwOnError] 为 true 时把网络超时/HTTP 非 200/业务 code 非 200 抛为
  /// [LyricsSearchException]；[code=200] 且 `songCount=0`（无 `songs` 键）仍返回空列表。
  Future<List<LyricCandidate>> searchCandidates(
    String keyword, {
    int limit = 8,
    bool throwOnError = false,
    bool Function()? shouldSkip,
  }) async {
    final kw = keyword.trim();
    if (kw.isEmpty) return const <LyricCandidate>[];
    Object? lastError;
    // 最多 2 次尝试：实测 music.163.com 偶发首次冷连接 receive timeout（6s 挂起），
    // 重试若复用同一超时半开连接池易再次失败；因此重试强制带 Connection: close 走干净连接，
    // 且重试退避放在串行节流链外，不阻塞其它排队请求。真空结果（songCount=0 无 songs）在
    // _searchOnce 内正常返回空列表，不抛异常、绝不重试。
    for (var attempt = 0; attempt < 2; attempt++) {
      if (shouldSkip?.call() ?? false) return const <LyricCandidate>[];
      try {
        return await _scheduleNetease(
          () => _searchOnce(kw, limit, forceNewConnection: attempt > 0),
          shouldSkip: shouldSkip,
        );
      } on _LyricsQueueSkipException {
        // 排队期间已切歌作废：立即退出，不重试也不 sleep 退避，避免拖累新任务的队列。
        return const <LyricCandidate>[];
      } on Object catch (e) {
        lastError = e;
        if (attempt == 0 && searchRetryDelay > Duration.zero) {
          await Future<void>.delayed(searchRetryDelay);
        }
      }
    }
    if (throwOnError) {
      throw LyricsSearchException('${lastError ?? 'network error'}');
    }
    return const <LyricCandidate>[];
  }

  Future<List<LyricCandidate>> _searchOnce(
    String kw,
    int limit, {
    required bool forceNewConnection,
  }) async {
    final resp = await _neteaseDio.post<String>(
      '/api/cloudsearch/pc',
      data: <String, dynamic>{
        's': kw,
        'type': '1',
        'limit': '$limit',
        'offset': '0',
      },
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        headers: forceNewConnection
            ? <String, String>{'Connection': 'close'}
            : null,
      ),
    );
    if (resp.statusCode != 200 || resp.data == null) {
      throw LyricsSearchException('HTTP ${resp.statusCode ?? 0}');
    }
    final decoded = jsonDecode(resp.data!) as Map<String, dynamic>;
    if ((decoded['code'] as num?)?.toInt() != 200) {
      throw LyricsSearchException('code=${decoded['code']}');
    }
    final result = decoded['result'];
    if (result is! Map) {
      throw const LyricsSearchException('invalid result payload');
    }
    final rawSongs = result['songs'];
    // 实测网易云 songCount=0 时返回 {"result":{"songCount":0}}（省略 songs 键）。
    if (rawSongs == null) return const <LyricCandidate>[];
    if (rawSongs is! List) {
      throw const LyricsSearchException('invalid songs field');
    }
    final out = <LyricCandidate>[];
    final seen = <int>{};
    for (final raw in rawSongs) {
      if (raw is! Map) continue;
      final c = LyricCandidate.fromJson(Map<String, dynamic>.from(raw));
      if (c.id > 0 && c.name.isNotEmpty && seen.add(c.id)) {
        out.add(c);
        if (out.length >= limit) break;
      }
    }
    return List<LyricCandidate>.unmodifiable(out);
  }

  /// 用户手动点选候选后拉取歌词；[remember] 为 true 时持久化到本地偏好（仅存 songId 等公开元信息）。
  Future<LyricResolveResult> loadFromCandidate({
    required String bvid,
    required int? cid,
    required LyricCandidate candidate,
    bool remember = true,
  }) async {
    final key = trackKeyOf(bvid, cid);
    final bundle = await _fetchNeteaseBundleById(
      trackKey: key,
      songId: candidate.id,
      sourceLabel: '${candidate.name} · ${candidate.artist}',
    );
    if (bundle == null) {
      return LyricResolveResult.empty('所选版本暂无有效歌词或为纯音乐，请换一个候选试试');
    }
    if (remember) {
      await _rememberManualMatch(key, candidate);
    }
    _sessionCache[key] = LyricResolveResult.bundle(bundle);
    return LyricResolveResult.bundle(bundle);
  }

  /// 清除指定曲目的手动匹配记忆并强制走自动匹配。
  Future<LyricResolveResult> restoreAutoForTrack({
    required String bvid,
    required int? cid,
    required String title,
    String? partTitle,
    String? upName,
    required int durationMs,
  }) async {
    final key = trackKeyOf(bvid, cid);
    await _removeManualMatch(key);
    _sessionCache.remove(key);
    return resolveLyrics(
      bvid: bvid,
      cid: cid,
      title: title,
      partTitle: partTitle,
      upName: upName,
      durationMs: durationMs,
      forceRefresh: true,
    );
  }

  void clearSessionCache() => _sessionCache.clear();

  Future<LyricBundle?> _tryBiliCc({
    required String bvid,
    required int cid,
    required String trackKey,
  }) async {
    try {
      final data = await _biliClient.getApiData(
        '${BiliConstants.apiBase}/x/player/wbi/v2',
        query: <String, Object?>{'bvid': bvid, 'cid': cid},
      );
      final subtitle = data['subtitle'];
      if (subtitle is! Map) return null;
      final rawList = subtitle['subtitles'];
      if (rawList is! List || rawList.isEmpty) return null;

      final tracks = <Map<String, dynamic>>[];
      for (final raw in rawList) {
        if (raw is Map) tracks.add(Map<String, dynamic>.from(raw));
      }
      if (tracks.isEmpty) return null;

      // 轨道优先级：人工中文字幕 > 其它人工字幕 > AI 字幕（AI 字幕同音错字多，排后）。
      tracks.sort((a, b) {
        int rank(Map<String, dynamic> t) {
          final lan = (t['lan'] as String? ?? '').toLowerCase();
          final aiType = (t['ai_type'] as num?)?.toInt() ?? 0;
          final isAi = aiType != 0 || lan.startsWith('ai-');
          final isZh = lan.contains('zh') || lan.contains('cmn');
          if (!isAi && isZh) return 0;
          if (!isAi) return 1;
          if (isZh) return 2;
          return 3;
        }

        return rank(a).compareTo(rank(b));
      });

      // 最多尝试前 2 条轨道：少于 3 行字幕通常是片头问候而非完整歌词，跳过继续兜底。
      for (final t in tracks.take(2)) {
        final urlRaw = t['subtitle_url'] as String?;
        if (urlRaw == null || urlRaw.isEmpty) continue;
        final url = urlRaw.startsWith('//') ? 'https:$urlRaw' : urlRaw;
        final uri = Uri.tryParse(url);
        if (uri == null ||
            uri.scheme != 'https' ||
            !_isAllowedSubtitleHost(uri.host)) {
          continue;
        }

        try {
          final resp = await _subtitleDio.get<String>(url);
          if (resp.statusCode != 200 || resp.data == null) continue;
          final decoded = jsonDecode(resp.data!);
          if (decoded is! Map) continue;
          final lines = parseBilibiliSubtitleBody(decoded['body']);
          if (lines.length < 3) continue;

          final lan = (t['lan'] as String? ?? '').toLowerCase();
          final aiType = (t['ai_type'] as num?)?.toInt() ?? 0;
          final isAi = aiType != 0 || lan.startsWith('ai-');
          final lanDoc = (t['lan_doc'] as String?)?.trim();
          return LyricBundle(
            trackKey: trackKey,
            lines: lines,
            source: isAi ? LyricSource.bilibiliAiCc : LyricSource.bilibiliCc,
            sourceLabel: (lanDoc != null && lanDoc.isNotEmpty)
                ? lanDoc
                : (isAi ? 'AI 字幕' : 'CC 字幕'),
          );
        } on Object {
          continue;
        }
      }
    } on Object {
      return null;
    }
    return null;
  }

  static bool _isAllowedSubtitleHost(String host) {
    final h = host.toLowerCase();
    return h == 'hdslb.com' ||
        h.endsWith('.hdslb.com') ||
        h == 'bilibili.com' ||
        h.endsWith('.bilibili.com');
  }

  /// 拉取网易云歌词并解析为 `LyricBundle`（无有效歌词或纯音乐返回 null）。
  Future<LyricBundle?> _fetchNeteaseBundleById({
    required String trackKey,
    required int songId,
    required String sourceLabel,
    bool Function()? shouldSkip,
  }) async {
    if (songId <= 0) return null;
    try {
      final body = await _scheduleNetease(() async {
        final resp = await _neteaseDio.get<String>(
          '/api/song/lyric',
          queryParameters: <String, dynamic>{
            'id': '$songId',
            'lv': '1',
            'kv': '1',
            'tv': '-1',
          },
        );
        return resp.statusCode == 200 ? resp.data : null;
      }, shouldSkip: shouldSkip);
      if (body == null || body.isEmpty) return null;
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      if ((decoded['code'] as num?)?.toInt() != 200) {
        _pureMusicCache[songId] = false;
        return null;
      }
      final lrcObj = decoded['lrc'];
      final rawLrc = lrcObj is Map ? (lrcObj['lyric'] as String?) : null;
      final lines = rawLrc != null ? parseLrc(rawLrc) : const <LyricLine>[];
      final nolyric = decoded['nolyric'] == true;
      final isPure = looksLikePureMusicNotice(lines, nolyric: nolyric);
      _pureMusicCache[songId] = isPure;
      if (isPure || lines.length < 2) return null;

      return LyricBundle(
        trackKey: trackKey,
        lines: lines,
        source: LyricSource.netease,
        sourceLabel: sourceLabel.isNotEmpty ? sourceLabel : '网易云歌词',
      );
    } on Object {
      return null;
    }
  }

  Future<Map<String, Map<String, dynamic>>> _loadManualMap() async {
    if (_manualCache != null) return _manualCache!;
    final store = manualStore;
    if (store == null) return _manualCache = <String, Map<String, dynamic>>{};
    try {
      final raw = await store.readAllJson();
      if (raw == null || raw.isEmpty) {
        return _manualCache = <String, Map<String, dynamic>>{};
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return _manualCache = <String, Map<String, dynamic>>{};
      }
      final out = <String, Map<String, dynamic>>{};
      decoded.forEach((k, v) {
        if (k is String && v is Map) {
          out[k] = Map<String, dynamic>.from(v);
        }
      });
      return _manualCache = out;
    } on Object {
      return _manualCache = <String, Map<String, dynamic>>{};
    }
  }

  Future<Map<String, dynamic>?> _readManualMatch(String key) async {
    final map = await _loadManualMap();
    return map[key];
  }

  Future<void> _rememberManualMatch(
    String key,
    LyricCandidate candidate,
  ) async {
    final map = Map<String, Map<String, dynamic>>.from(await _loadManualMap());
    map.remove(key);
    map[key] = <String, dynamic>{
      'songId': candidate.id,
      'name': candidate.name,
      'artist': candidate.artist,
    };
    while (map.length > _maxRememberedMatches) {
      map.remove(map.keys.first);
    }
    _manualCache = map;
    try {
      await manualStore?.writeAllJson(jsonEncode(map));
    } on Object {
      // 偏好写入失败不影响当前会话使用。
    }
  }

  Future<void> _removeManualMatch(String key) async {
    final map = Map<String, Map<String, dynamic>>.from(await _loadManualMap());
    if (!map.containsKey(key)) return;
    map.remove(key);
    _manualCache = map;
    try {
      await manualStore?.writeAllJson(jsonEncode(map));
    } on Object {
      // 忽略持久化异常。
    }
  }
}
