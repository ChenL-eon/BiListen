import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/library/library_models.dart';
import '../../data/library/library_service.dart';
import '../../player/playback_providers.dart';
import 'library_providers.dart';

/// 播放历史自动记录器（挂在 `BiListenPlaybackService` 之外，不侵入纯 Dart 播放核心）。
///
/// 规则（对应 PRD / 阶段 5 任务包）：
/// 1. 曲目进入 playing 立即 upsert 一条历史（含断点起播时的初始秒数）；
/// 2. 播放中每 [tickInterval]（默认 10 秒）节流回写一次最新进度；
/// 3. 暂停、切歌（上一首非 playing）时立即把上一首最后进度再写一次，防杀进程丢进度；
/// 4. 同集按 `(bvid, cid)` 去重，列表由仓储层裁剪上限 500 条；
/// 5. 所有写库异常静默兜底，绝不因本地存储问题影响播放。
class PlaybackHistoryRecorder {
  PlaybackHistoryRecorder({
    required this.playback,
    required this.library,
    this.tickInterval = const Duration(seconds: 10),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       _prev = playback.currentState {
    _subscription = playback.stateStream.listen(_onState);
    _timer = Timer.periodic(tickInterval, (_) => _onTick());
  }

  final PlaybackService playback;
  final LibraryService library;
  final Duration tickInterval;
  final DateTime Function() _clock;

  late final StreamSubscription<PlaybackState> _subscription;
  late final Timer _timer;

  PlaybackState _prev;
  final Set<String> _upsertedKeys = <String>{};
  bool _disposed = false;

  static String _itemKey(TrackRef t) => '${t.bvid}:${t.cid ?? 0}';

  bool _isRecordable(PlaybackState s) {
    final t = s.currentTrack;
    return t != null && t.cid != null && t.cid! > 0;
  }

  HistoryRecord _toRecord(PlaybackState s) {
    final t = s.currentTrack!;
    return HistoryRecord(
      id: 0,
      bvid: t.bvid,
      cid: t.cid!,
      title: t.title,
      partTitle: t.partTitle,
      upName: t.upName,
      coverUrl: t.coverUrl,
      durationSec: t.durationSec > 0 ? t.durationSec : s.duration.inSeconds,
      positionSec: s.position.inSeconds > 0 ? s.position.inSeconds : 0,
      playedAtMs: _clock().millisecondsSinceEpoch,
    );
  }

  void _onState(PlaybackState next) {
    if (_disposed) return;
    final prev = _prev;
    final prevTrackKey = prev.currentTrack == null
        ? null
        : _itemKey(prev.currentTrack!);
    final nextTrackKey = next.currentTrack == null
        ? null
        : _itemKey(next.currentTrack!);

    // 切歌瞬间把上一首最后进度落盘一次（仅上一首确实在播且可记录时）。
    if (prevTrackKey != null &&
        prevTrackKey != nextTrackKey &&
        prev.status == PlaybackStatus.playing &&
        _isRecordable(prev)) {
      unawaited(_writeProgress(prev, ensureUpsert: false));
    }

    // 新曲目开始播放：立即写入历史。
    final startedPlaying =
        next.status == PlaybackStatus.playing &&
        (prev.status != PlaybackStatus.playing || prevTrackKey != nextTrackKey);
    if (startedPlaying && _isRecordable(next)) {
      unawaited(_recordHistory(next));
    } else if (prev.status == PlaybackStatus.playing &&
        next.status == PlaybackStatus.paused &&
        _isRecordable(next)) {
      // 暂停立即回写一次，保证暂停后杀进程进度仍接近最后位置。
      unawaited(_writeProgress(next, ensureUpsert: true));
    }

    _prev = next;
  }

  void _onTick() {
    if (_disposed) return;
    final s = _prev;
    if (s.status == PlaybackStatus.playing && _isRecordable(s)) {
      unawaited(_writeProgress(s, ensureUpsert: false));
    }
  }

  Future<void> _recordHistory(PlaybackState s) async {
    final t = s.currentTrack!;
    _upsertedKeys.add(_itemKey(t));
    await _guard(() => library.recordHistory(_toRecord(s)));
  }

  Future<void> _writeProgress(
    PlaybackState s, {
    required bool ensureUpsert,
  }) async {
    if (!_isRecordable(s)) return;
    final t = s.currentTrack!;
    final key = _itemKey(t);
    // 切歌时若目标集本次会话尚未 upsert（例如从外部切入的当前集但起播回调未触发），补一次完整 upsert。
    if (ensureUpsert || !_upsertedKeys.contains(key)) {
      if (!_upsertedKeys.contains(key)) {
        await _recordHistory(s);
        return;
      }
    }
    final sec = s.position.inSeconds;
    if (sec < 0) return;
    await _guard(
      () => library.updateHistoryProgress(
        bvid: t.bvid,
        cid: t.cid!,
        positionSec: sec,
      ),
    );
  }

  Future<void> _guard(Future<void> Function() op) async {
    try {
      await op();
    } catch (_) {
      // 本地落库失败不抛出到播放链路。
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_subscription.cancel());
    _timer.cancel();
  }
}

/// 全局历史记录器 Provider：在 `BiListenApp` 中 watch 激活，随容器销毁自动清理定时器与订阅。
final historyRecorderProvider = Provider<PlaybackHistoryRecorder>((ref) {
  final recorder = PlaybackHistoryRecorder(
    playback: ref.watch(playbackServiceProvider),
    library: ref.watch(libraryServiceProvider),
  );
  ref.onDispose(recorder.dispose);
  return recorder;
});
