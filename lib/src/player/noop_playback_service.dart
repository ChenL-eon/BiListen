import 'dart:async';

import 'playback_service.dart';

/// 非 Android 平台的安全占位实现（Windows 播放器在阶段 4 接入 media_kit 后替换）。
///
/// 保证非 Android 环境（如 Linux CI、Widget 测试）绝不触发 MissingPluginException。
class NoopPlaybackService implements PlaybackService {
  final StreamController<PlaybackState> _controller =
      StreamController<PlaybackState>.broadcast();

  PlaybackState _state = PlaybackState.initial();
  bool _disposed = false;

  @override
  Stream<PlaybackState> get stateStream => _controller.stream;

  @override
  PlaybackState get currentState => _state;

  void _set(PlaybackState s) {
    if (_disposed) return;
    _state = s;
    _controller.add(s);
  }

  @override
  Future<void> playTrack(
    TrackRef track, {
    List<TrackRef>? queue,
    AudioQuality? quality,
  }) async {
    _set(
      PlaybackState(
        status: PlaybackStatus.error,
        currentTrack: track,
        queue: queue ?? <TrackRef>[track],
        queueIndex: 0,
        quality: quality ?? _state.quality,
        loopMode: _state.loopMode,
        errorMessage: '当前平台暂未接入音频播放器（Windows 播放将在阶段 4 提供）',
      ),
    );
  }

  @override
  Future<void> playPause() async {}

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> next() async {}

  @override
  Future<void> previous() async {}

  @override
  Future<void> seekTo(Duration position) async {}

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> setQuality(AudioQuality quality) async {
    _set(_state.copyWith(quality: quality));
  }

  @override
  Future<void> setLoopMode(LoopMode mode) async {
    _set(_state.copyWith(loopMode: mode));
  }

  @override
  Future<void> playFromQueue(int index) async {}

  @override
  Future<void> stop() async {
    _set(PlaybackState.initial());
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await _controller.close();
  }
}
