import 'dart:async';

import 'package:audio_service/audio_service.dart' as svc;

import '../playback_service.dart';

/// 桥接 [PlaybackService] 与 Android 系统媒体会话（通知栏 / 锁屏 / 蓝牙按键 / 下拉快捷控制）。
///
/// 注意命名冲突隔离：audio_service 的 PlaybackState 一律用 `svc.` 前缀，
/// 项目自身的 PlaybackState 是业务状态。
class BiListenAudioHandler extends svc.BaseAudioHandler {
  BiListenAudioHandler(this._service) {
    _sub = _service.stateStream.listen(_publish);
    _publish(_service.currentState);
  }

  final PlaybackService _service;
  StreamSubscription<PlaybackState>? _sub;

  String _lastQueueSignature = '';
  int _lastQueueIndex = -1;
  String _lastTrackKey = '';
  Duration _lastPublishedPosition = Duration.zero;
  PlaybackStatus? _lastStatus;

  svc.MediaItem _toMediaItem(TrackRef track, Duration duration) {
    final art = track.coverUrl;
    final artUri = (art != null && art.isNotEmpty) ? Uri.tryParse(art) : null;
    return svc.MediaItem(
      id: track.key,
      title: track.displayTitle.isEmpty ? '未命名音频' : track.displayTitle,
      artist: track.upName ?? '哔哩哔哩',
      album: 'BiListen',
      duration: duration > Duration.zero
          ? duration
          : Duration(seconds: track.durationSec),
      artUri: artUri,
      playable: true,
      extras: <String, dynamic>{'bvid': track.bvid, 'cid': track.cid},
    );
  }

  void _publish(PlaybackState s) {
    final track = s.currentTrack;
    final queueSig = s.queue.map((e) => e.key).join('|');
    final queueChanged = queueSig != _lastQueueSignature;
    final queueIndexChanged = s.queueIndex != _lastQueueIndex;
    if (queueChanged) {
      _lastQueueSignature = queueSig;
      queue.add(
        s.queue
            .map((e) => _toMediaItem(e, Duration(seconds: e.durationSec)))
            .toList(growable: false),
      );
    }

    if (track != null) {
      final item = _toMediaItem(track, s.duration);
      if (_lastTrackKey != track.key || _lastStatus != s.status) {
        mediaItem.add(item);
      }
    } else if (_lastTrackKey.isNotEmpty) {
      mediaItem.add(null);
    }
    _lastTrackKey = track?.key ?? '';

    // 按 audio_service 官方建议：updatePosition 不随实时进度连续推送，
    // 只在状态、曲目切换或用户大幅 seek（>2s）时更新，进度推进由系统媒体会话负责。
    final positionJump =
        (s.position - _lastPublishedPosition).inSeconds.abs() > 2 ||
        s.position < _lastPublishedPosition;
    final statusChanged = _lastStatus != s.status;

    if (statusChanged ||
        positionJump ||
        queueChanged ||
        queueIndexChanged ||
        _lastPublishedPosition == Duration.zero ||
        s.position == Duration.zero) {
      _lastPublishedPosition = s.position;
      _lastStatus = s.status;
      _lastQueueIndex = s.queueIndex;

      final playing =
          s.status == PlaybackStatus.playing ||
          s.status == PlaybackStatus.loading;
      final asProcessing = switch (s.status) {
        PlaybackStatus.idle => svc.AudioProcessingState.idle,
        PlaybackStatus.loading => svc.AudioProcessingState.buffering,
        PlaybackStatus.playing => svc.AudioProcessingState.ready,
        PlaybackStatus.paused => svc.AudioProcessingState.ready,
        PlaybackStatus.completed => svc.AudioProcessingState.completed,
        PlaybackStatus.error => svc.AudioProcessingState.error,
      };

      final controls = <svc.MediaControl>[
        svc.MediaControl.skipToPrevious,
        if (playing) svc.MediaControl.pause else svc.MediaControl.play,
        svc.MediaControl.skipToNext,
      ];

      playbackState.add(
        svc.PlaybackState(
          processingState: asProcessing,
          playing: playing,
          controls: controls,
          androidCompactActionIndices: const <int>[0, 1, 2],
          systemActions: const <svc.MediaAction>{svc.MediaAction.seek},
          updatePosition: s.position,
          bufferedPosition: s.position,
          speed: 1.0, // 红线：固定原速，不做倍速
          queueIndex: s.queueIndex >= 0 ? s.queueIndex : null,
          errorMessage: s.errorMessage,
        ),
      );
    }
  }

  @override
  Future<void> play() => _service.play();

  @override
  Future<void> pause() => _service.pause();

  @override
  Future<void> stop() async {
    await _service.stop();
    await super.stop(); // 通知 audio_service 结束后台任务与前台服务。
  }

  @override
  Future<void> skipToNext() => _service.next();

  @override
  Future<void> skipToPrevious() => _service.previous();

  @override
  Future<void> seek(Duration position) => _service.seekTo(position);

  @override
  Future<void> skipToQueueItem(int index) => _service.playFromQueue(index);

  @override
  Future<void> playMediaItem(svc.MediaItem mediaItem) async {
    final q = _service.currentState.queue;
    final idx = q.indexWhere((e) => e.key == mediaItem.id);
    if (idx >= 0) {
      await _service.playFromQueue(idx);
    }
  }

  @override
  Future<void> setRepeatMode(svc.AudioServiceRepeatMode repeatMode) async {
    final mode = switch (repeatMode) {
      svc.AudioServiceRepeatMode.one => LoopMode.single,
      svc.AudioServiceRepeatMode.none ||
      svc.AudioServiceRepeatMode.all ||
      svc.AudioServiceRepeatMode.group => LoopMode.list,
    };
    await _service.setLoopMode(mode);
  }

  /// 释放 handler 对播放状态的订阅（供测试与手动清理调用）。
  Future<void> dispose() async {
    await _sub?.cancel();
    _sub = null;
  }

  @override
  Future<void> onTaskRemoved() async {
    // 用户划掉最近任务卡片时停止播放并结束后台服务，不留孤儿播放进程。
    await stop();
  }
}
