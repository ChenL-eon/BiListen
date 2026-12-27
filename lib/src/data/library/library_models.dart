import '../../player/playback_service.dart';

/// 本地收藏记录（纯 Dart 模型，UI 与业务层不直接耦合 drift 生成类型）。
class FavoriteRecord {
  const FavoriteRecord({
    required this.bvid,
    required this.title,
    required this.createdAtMs,
    this.cid,
    this.partTitle,
    this.upName,
    this.coverUrl,
    this.durationSec = 0,
  });

  final String bvid;

  /// 选集 id（可空；起播时无 cid 由播放核心自动补第一集）。
  final int? cid;
  final String title;
  final String? partTitle;
  final String? upName;
  final String? coverUrl;
  final int durationSec;
  final int createdAtMs;

  /// 面向展示的主标题：优先分集名，避免多 P/合集记录标题全一样。
  String get displayTitle {
    final p = partTitle?.trim();
    return (p != null && p.isNotEmpty) ? p : title;
  }

  /// 转成播放核心使用的 TrackRef（若收藏时有 cid 则带 cid，否则为空由播放层补全）。
  TrackRef toTrackRef() => TrackRef(
    bvid: bvid,
    cid: cid != null && cid! > 0 ? cid : null,
    title: title,
    partTitle: partTitle,
    upName: upName,
    coverUrl: coverUrl,
    durationSec: durationSec,
  );
}

/// 本地播放历史记录（按 `(bvid, cid)` 区分单集，带断点进度）。
class HistoryRecord {
  const HistoryRecord({
    required this.id,
    required this.bvid,
    required this.cid,
    required this.title,
    required this.positionSec,
    required this.playedAtMs,
    this.partTitle,
    this.upName,
    this.coverUrl,
    this.durationSec = 0,
  });

  /// 数据库自增主键（删除单条精准定位用）。
  final int id;
  final String bvid;
  final int cid;
  final String title;
  final String? partTitle;
  final String? upName;
  final String? coverUrl;
  final int durationSec;

  /// 上次播放进度（秒）。
  final int positionSec;

  /// 最近播放时间（毫秒时间戳）。
  final int playedAtMs;

  /// 面向展示的主标题：优先分集名，避免多 P/合集记录标题全一样。
  String get displayTitle {
    final p = partTitle?.trim();
    return (p != null && p.isNotEmpty) ? p : title;
  }

  /// 转成带 cid 的 TrackRef；断点秒数由调用方转成 `Duration` 传给 `playTrack(initialPosition:)`。
  TrackRef toTrackRef() => TrackRef(
    bvid: bvid,
    cid: cid,
    title: title,
    partTitle: partTitle,
    upName: upName,
    coverUrl: coverUrl,
    durationSec: durationSec,
  );

  Duration get initialPosition =>
      Duration(seconds: positionSec > 0 ? positionSec : 0);
}
