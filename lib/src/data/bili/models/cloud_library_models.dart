import '../../../core/utils/format_utils.dart';
import '../../../player/playback_service.dart';

/// 云端收藏夹条目（`x/v3/fav/folder/created/list-all`，API.md 5.1）。
///
/// 注意：夹内查询参数 `media_id` 取这里的 [id]（接口字段名就是 `id`，不是 `fid`）。
class CloudFavoriteFolder {
  const CloudFavoriteFolder({
    required this.id,
    required this.fid,
    required this.mid,
    required this.title,
    required this.mediaCount,
  });

  factory CloudFavoriteFolder.fromJson(Map<String, dynamic> json) {
    return CloudFavoriteFolder(
      id: (json['id'] as num?)?.toInt() ?? 0,
      fid: (json['fid'] as num?)?.toInt() ?? 0,
      mid: (json['mid'] as num?)?.toInt() ?? 0,
      title: (json['title'] as String? ?? '').trim(),
      mediaCount: (json['media_count'] as num?)?.toInt() ?? 0,
    );
  }

  final int id;
  final int fid;
  final int mid;
  final String title;
  final int mediaCount;
}

/// 云端收藏夹内条目（`x/v3/fav/resource/list`，API.md 5.2）。
///
/// 铁律 12：协议层原样解析全部条目，不按 `type` 或时长丢弃；
/// 非普通视频稿件（如 `type != 2` 或 `bvid` 为空）由 UI 显式标注并提示。
class CloudMediaItem {
  const CloudMediaItem({
    required this.id,
    required this.type,
    required this.bvid,
    required this.title,
    required this.coverUrl,
    required this.durationSec,
    required this.upperName,
  });

  factory CloudMediaItem.fromJson(Map<String, dynamic> json) {
    final rawDuration = json['duration'];
    final duration = rawDuration is String
        ? parseDurationToSec(rawDuration)
        : (rawDuration as num?)?.toInt() ?? 0;
    final upper = json['upper'];
    return CloudMediaItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      type: (json['type'] as num?)?.toInt() ?? 0,
      bvid: (json['bvid'] as String? ?? '').trim(),
      title: cleanHtmlText(json['title'] as String?),
      coverUrl: normalizeImageUrl(json['cover'] as String?),
      durationSec: duration,
      upperName: upper is Map ? (upper['name'] as String? ?? '').trim() : '',
    );
  }

  final int id;

  /// B 站资源类型：2 为普通视频稿件；其他值原样保留，UI 负责提示。
  final int type;
  final String bvid;
  final String title;
  final String coverUrl;
  final int durationSec;
  final String upperName;

  bool get canPlayAudio => bvid.isNotEmpty && type == 2;

  /// 转为播放条目；`resource/list` 不返回 `cid`，传 null 交给播放前详情补全并缓存。
  TrackRef toTrackRef() => TrackRef(
    bvid: bvid,
    title: title,
    upName: upperName.isNotEmpty ? upperName : null,
    coverUrl: coverUrl.isNotEmpty ? coverUrl : null,
    durationSec: durationSec,
  );
}

class CloudMediaPage {
  const CloudMediaPage({
    required this.items,
    required this.page,
    required this.hasMore,
  });

  final List<CloudMediaItem> items;
  final int page;
  final bool hasMore;
}

/// 云端播放历史条目（`x/web-interface/history/cursor`，API.md 5.3）。
class CloudHistoryItem {
  const CloudHistoryItem({
    required this.bvid,
    required this.cid,
    required this.business,
    required this.title,
    required this.coverUrl,
    required this.durationSec,
    required this.authorName,
    required this.viewAt,
    required this.progressSec,
  });

  factory CloudHistoryItem.fromJson(Map<String, dynamic> json) {
    final history = json['history'];
    final h = history is Map ? Map<String, dynamic>.from(history) : const {};
    final rawDuration = json['duration'];
    final duration = rawDuration is String
        ? parseDurationToSec(rawDuration)
        : (rawDuration as num?)?.toInt() ?? 0;
    return CloudHistoryItem(
      bvid: (h['bvid'] as String? ?? json['bvid'] as String? ?? '').trim(),
      cid: (h['cid'] as num?)?.toInt() ?? 0,
      business: (h['business'] as String? ?? '').trim(),
      title: cleanHtmlText(json['title'] as String?),
      coverUrl: normalizeImageUrl(json['cover'] as String?),
      durationSec: duration,
      authorName: (json['author_name'] as String? ?? '').trim(),
      viewAt: (json['view_at'] as num?)?.toInt() ?? 0,
      progressSec: (json['progress'] as num?)?.toInt() ?? 0,
    );
  }

  final String bvid;
  final int cid;
  final String business;
  final String title;
  final String coverUrl;
  final int durationSec;
  final String authorName;

  /// 最后观看时间（秒级时间戳）。
  final int viewAt;

  /// 上次观看进度（秒，接口未返回或缺省时为 0）。
  final int progressSec;

  bool get canPlayAudio => bvid.isNotEmpty;

  TrackRef toTrackRef() => TrackRef(
    bvid: bvid,
    cid: cid > 0 ? cid : null,
    title: title,
    upName: authorName.isNotEmpty ? authorName : null,
    coverUrl: coverUrl.isNotEmpty ? coverUrl : null,
    durationSec: durationSec,
  );
}

class CloudHistoryPage {
  const CloudHistoryPage({
    required this.items,
    required this.hasMore,
    required this.nextMax,
    required this.nextViewAt,
    required this.nextBusiness,
  });

  final List<CloudHistoryItem> items;

  /// 按 API.md 5.3：`cursor.max == 0` 表示没有下一页。
  final bool hasMore;
  final int nextMax;
  final int nextViewAt;
  final String nextBusiness;
}
