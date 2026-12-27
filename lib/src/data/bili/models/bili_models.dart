import '../../../player/playback_service.dart';
import '../../../core/utils/format_utils.dart';

/// WBI 密钥对（imgKey / subKey）。
class WbiKeys {
  const WbiKeys(this.imgKey, this.subKey);

  final String imgKey;
  final String subKey;

  /// 从 nav 接口 `data.wbi_img` 提取；URL 最后一段去掉 `.png` 等后缀。
  factory WbiKeys.fromWbiImg(Map<String, dynamic> map) {
    final img = _keyFromUrl(map['img_url'] as String? ?? '');
    final sub = _keyFromUrl(map['sub_url'] as String? ?? '');
    if (img.isEmpty || sub.isEmpty) {
      throw const FormatException('wbi_img 缺少有效的 img_url/sub_url');
    }
    return WbiKeys(img, sub);
  }

  static String _keyFromUrl(String url) {
    if (url.isEmpty) return '';
    final last =
        Uri.tryParse(url)?.pathSegments.lastOrNull ?? url.split('/').last;
    final dot = last.lastIndexOf('.');
    return dot > 0 ? last.substring(0, dot) : last;
  }
}

extension _ListX<T> on List<T> {
  T? get lastOrNull => isEmpty ? null : last;
}

/// 登录用户信息。
class UserProfile {
  const UserProfile({
    required this.mid,
    required this.uname,
    required this.faceUrl,
  });

  final int mid;
  final String uname;
  final String faceUrl;
}

/// 二维码生成结果。
class QrCodeInfo {
  const QrCodeInfo({required this.url, required this.qrcodeKey});

  final String url;
  final String qrcodeKey;
}

enum QrPollStatus { waiting, scanning, expired, success }

class QrPollResult {
  const QrPollResult(this.status, {this.message = ''});

  final QrPollStatus status;
  final String message;
}

/// 视频搜索条目（协议层原样返回，不做时长/分区过滤）。
class VideoSearchItem {
  const VideoSearchItem({
    required this.bvid,
    required this.aid,
    required this.title,
    required this.coverUrl,
    required this.author,
    required this.durationSec,
    required this.playCount,
  });

  factory VideoSearchItem.fromJson(Map<String, dynamic> json) {
    final play = json['play'];
    return VideoSearchItem(
      bvid: json['bvid'] as String? ?? '',
      aid: (json['aid'] as num?)?.toInt() ?? 0,
      title: cleanHtmlText(json['title'] as String?),
      coverUrl: normalizeImageUrl(json['pic'] as String?),
      author: (json['author'] as String? ?? '').trim(),
      durationSec: parseDurationToSec(json['duration'] as String?),
      playCount: play is num ? play.toInt() : int.tryParse('$play') ?? -1,
    );
  }

  final String bvid;
  final int aid;
  final String title;
  final String coverUrl;
  final String author;
  final int durationSec;
  final int playCount;
}

class VideoSearchPage {
  const VideoSearchPage({
    required this.items,
    required this.page,
    required this.numPages,
    required this.hasMore,
  });

  final List<VideoSearchItem> items;
  final int page;
  final int numPages;
  final bool hasMore;
}

/// 稿件原始分 P。
class VideoPagePart {
  const VideoPagePart({
    required this.cid,
    required this.page,
    required this.part,
    required this.durationSec,
  });

  factory VideoPagePart.fromJson(Map<String, dynamic> json) => VideoPagePart(
    cid: (json['cid'] as num?)?.toInt() ?? 0,
    page: (json['page'] as num?)?.toInt() ?? 1,
    part: json['part'] as String? ?? '',
    durationSec: (json['duration'] as num?)?.toInt() ?? 0,
  );

  final int cid;
  final int page;
  final String part;
  final int durationSec;
}

/// 统一选集项（分 P 或合集剧集，跨稿件合集每集有各自 bvid + cid）。
class EpisodeItem {
  const EpisodeItem({
    required this.bvid,
    required this.cid,
    required this.title,
    required this.durationSec,
    required this.index,
    this.coverUrl,
  });

  final String bvid;
  final int cid;
  final String title;
  final int durationSec;

  /// 从 1 开始的展示序号。
  final int index;

  /// 合集单集独立封面（`arc.pic`）；分 P 时为空则回落稿件主封面。
  final String? coverUrl;
}

/// 稿件详情（含分 P / 合集 / 付费标记）。
class VideoDetail {
  const VideoDetail({
    required this.bvid,
    required this.aid,
    required this.title,
    required this.coverUrl,
    required this.desc,
    required this.durationSec,
    required this.ownerMid,
    required this.ownerName,
    required this.ownerFaceUrl,
    required this.pages,
    required this.episodes,
    required this.isSeason,
    required this.isPay,
  });

  factory VideoDetail.fromJson(
    Map<String, dynamic> json, {
    String fallbackBvid = '',
  }) {
    final bvid = (json['bvid'] as String?)?.isNotEmpty == true
        ? json['bvid'] as String
        : fallbackBvid;
    final title = json['title'] as String? ?? '';
    final pagesRaw = (json['pages'] as List?) ?? const [];
    final pages = pagesRaw
        .whereType<Map>()
        .map((e) => VideoPagePart.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final rights = json['rights'] is Map
        ? Map<String, dynamic>.from(json['rights'] as Map)
        : const <String, dynamic>{};
    final isPay =
        (rights['pay'] ?? 0) == 1 ||
        (rights['arc_pay'] ?? 0) == 1 ||
        (rights['ugc_pay'] ?? 0) == 1;

    // 选集规则（API.md 3.1）：ugc_season 有有效剧集优先用合集，否则 pages，再兜底单集。
    final seasonList = <EpisodeItem>[];
    final season = json['ugc_season'];
    if (season is Map) {
      final sections = (season['sections'] as List?) ?? const [];
      for (final sec in sections) {
        if (sec is! Map) continue;
        final eps = (sec['episodes'] as List?) ?? const [];
        for (final ep in eps) {
          if (ep is! Map) continue;
          final epBvid = ep['bvid'] as String? ?? '';
          final cid = (ep['cid'] as num?)?.toInt() ?? 0;
          if (epBvid.isEmpty || cid <= 0) continue;
          final arc = ep['arc'] is Map ? ep['arc'] as Map : const {};
          seasonList.add(
            EpisodeItem(
              bvid: epBvid,
              cid: cid,
              title: (ep['title'] as String?)?.isNotEmpty == true
                  ? ep['title'] as String
                  : (arc['title'] as String? ?? title),
              durationSec: (arc['duration'] as num?)?.toInt() ?? 0,
              index: seasonList.length + 1,
              coverUrl: normalizeImageUrl(arc['pic'] as String?),
            ),
          );
        }
      }
    }

    final episodes = <EpisodeItem>[];
    final isSeason = seasonList.isNotEmpty;
    if (isSeason) {
      episodes.addAll(seasonList);
    } else if (pages.isNotEmpty) {
      for (var i = 0; i < pages.length; i++) {
        final p = pages[i];
        episodes.add(
          EpisodeItem(
            bvid: bvid,
            cid: p.cid,
            title: p.part.isNotEmpty ? p.part : title,
            durationSec: p.durationSec,
            index: i + 1,
          ),
        );
      }
    } else {
      final firstCid = pages.isNotEmpty ? pages.first.cid : 0;
      episodes.add(
        EpisodeItem(
          bvid: bvid,
          cid: firstCid,
          title: title,
          durationSec: (json['duration'] as num?)?.toInt() ?? 0,
          index: 1,
        ),
      );
    }

    final owner = json['owner'] is Map
        ? Map<String, dynamic>.from(json['owner'] as Map)
        : const <String, dynamic>{};

    return VideoDetail(
      bvid: bvid,
      aid: (json['aid'] as num?)?.toInt() ?? 0,
      title: title,
      coverUrl: normalizeImageUrl(json['pic'] as String?),
      desc: json['desc'] as String? ?? '',
      durationSec: (json['duration'] as num?)?.toInt() ?? 0,
      ownerMid: (owner['mid'] as num?)?.toInt() ?? 0,
      ownerName: owner['name'] as String? ?? '',
      ownerFaceUrl: normalizeImageUrl(owner['face'] as String?),
      pages: pages,
      episodes: episodes,
      isSeason: isSeason,
      isPay: isPay,
    );
  }

  final String bvid;
  final int aid;
  final String title;
  final String coverUrl;
  final String desc;
  final int durationSec;
  final int ownerMid;
  final String ownerName;
  final String ownerFaceUrl;
  final List<VideoPagePart> pages;
  final List<EpisodeItem> episodes;
  final bool isSeason;
  final bool isPay;

  /// 当前稿件自身首个分 P 的 cid（供起播自动补 cid 使用）。
  ///
  /// 注意：属于 ugc_season 跨稿件合集时，`episodes` 是合集全部剧集（各自有不同 bvid），
  /// 首项可能属于另一个 BV；因此必须优先取本稿件 `pages` 的 cid，保证 bvid 与 cid 配对。
  int get firstCid {
    for (final p in pages) {
      if (p.cid > 0) return p.cid;
    }
    for (final ep in episodes) {
      if (ep.cid > 0 && ep.bvid == bvid) return ep.cid;
    }
    return 0;
  }
}

/// DASH 音频候选流。
class DashAudioOption {
  const DashAudioOption({
    required this.id,
    required this.baseUrl,
    required this.bandwidth,
    required this.mimeType,
    required this.codecid,
  });

  factory DashAudioOption.fromJson(Map<String, dynamic> json) {
    // 兼容 snake_case 与 camelCase（B 站不同接口/版本命名有差异）。
    final url = (json['base_url'] ?? json['baseUrl'] ?? '') as String;
    return DashAudioOption(
      id: (json['id'] as num?)?.toInt() ?? 0,
      baseUrl: url,
      bandwidth: (json['bandwidth'] as num?)?.toInt() ?? 0,
      mimeType:
          json['mime_type'] as String? ?? json['mimeType'] as String? ?? '',
      codecid: (json['codecid'] as num?)?.toInt() ?? 0,
    );
  }

  final int id;
  final String baseUrl;
  final int bandwidth;
  final String mimeType;
  final int codecid;
}

/// playurl 解析结果（包含 DASH 音频候选与 durl 兜底）。
class PlayUrlResult {
  const PlayUrlResult({
    required this.audios,
    required this.fallbackUrl,
    required this.durationMs,
  });

  factory PlayUrlResult.fromJson(Map<String, dynamic> json) {
    final dash = json['dash'];
    final audios = <DashAudioOption>[];
    if (dash is Map) {
      final list = (dash['audio'] as List?) ?? const [];
      for (final a in list) {
        if (a is Map) {
          final item = DashAudioOption.fromJson(Map<String, dynamic>.from(a));
          if (item.baseUrl.isNotEmpty) audios.add(item);
        }
      }
    }
    String? fallback;
    if (audios.isEmpty) {
      final durl = (json['durl'] as List?) ?? const [];
      if (durl.isNotEmpty && durl.first is Map) {
        final first = durl.first as Map;
        final u = (first['url'] ?? first['base_url']) as String?;
        if (u != null && u.isNotEmpty) fallback = u;
      }
    }
    return PlayUrlResult(
      audios: audios,
      fallbackUrl: fallback,
      durationMs: (json['timelength'] as num?)?.toInt() ?? 0,
    );
  }

  final List<DashAudioOption> audios;
  final String? fallbackUrl;
  final int durationMs;
}

/// 已验证的音质的档位 id 映射（仅包含实测确认的 id，不猜 FLAC/Hi-Res id）。
const int kAudioId64 = 30216;
const int kAudioId132 = 30232;
const int kAudioId192 = 30280;

/// 按音质偏好从候选中挑一个音频流。
///
/// 规则（API.md 4.1）：
/// - `auto` 取 `bandwidth` 最大；
/// - 64K/132K/192K 先按已验证 id 精确匹配，找不到则在不超过目标带宽的候选里取最高带宽，
///   若都比目标低或没有更低候选，退而取全体最高带宽（自动降级）；
/// - FLAC / Hi-Res 的 id 未经登录实测验证前，匹配不到时降级到当前可用最高 `bandwidth`。
DashAudioOption? pickDashAudio(
  List<DashAudioOption> audios,
  AudioQuality quality,
) {
  if (audios.isEmpty) return null;
  final sorted = [...audios]
    ..sort((a, b) => b.bandwidth.compareTo(a.bandwidth));
  final best = sorted.first;

  int? targetId;
  switch (quality) {
    case AudioQuality.auto:
      return best;
    case AudioQuality.k64:
      targetId = kAudioId64;
    case AudioQuality.k132:
      targetId = kAudioId132;
    case AudioQuality.k192:
      targetId = kAudioId192;
    case AudioQuality.flac:
    case AudioQuality.hiRes:
      // 未验证 id，直接降级到当前账号可用最高码率。
      return best;
  }

  for (final a in sorted) {
    if (a.id == targetId) return a;
  }
  return best;
}
