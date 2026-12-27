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
    Duration initialPosition = Duration.zero,
  }) async {
    _set(
      PlaybackState(
        status: PlaybackStatus.error,
        currentTrack: track,
        queue: queue ?? <TrackRef>[track],
        queueIndex: 0,
        position: initialPosition,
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
  Future<void> appendToQueue(List<TrackRef> tracks) async {
    if (_disposed || tracks.isEmpty) return;
    final next = List<TrackRef>.unmodifiable(<TrackRef>[
      ..._state.queue,
      ...tracks,
    ]);
    _set(
      _state.copyWith(
        queue: next,
        queueIndex: _state.queueIndex < 0 ? 0 : _state.queueIndex,
      ),
    );
  }

  @override
  Future<void> playNextInQueue(TrackRef track) async {
    if (_disposed) return;
    final q = List<TrackRef>.of(_state.queue);
    final idx = _state.queueIndex >= 0 ? _state.queueIndex : 0;
    q.insert(idx.clamp(0, q.length), track);
    _set(_state.copyWith(queue: List<TrackRef>.unmodifiable(q)));
  }

  @override
  Future<void> removeQueueItem(int index) async {
    if (_disposed || index < 0 || index >= _state.queue.length) return;
    final q = List<TrackRef>.of(_state.queue)..removeAt(index);
    var curIdx = _state.queueIndex;
    if (index < curIdx) curIdx -= 1;
    _set(
      _state.copyWith(
        queue: List<TrackRef>.unmodifiable(q),
        queueIndex: q.isEmpty ? -1 : curIdx.clamp(0, q.length - 1),
      ),
    );
  }

  @override
  Future<void> moveQueueItem(int oldIndex, int newIndex) async {
    if (_disposed ||
        oldIndex < 0 ||
        oldIndex >= _state.queue.length ||
        newIndex < 0 ||
        newIndex >= _state.queue.length ||
        oldIndex == newIndex) {
      return;
    }
    final q = List<TrackRef>.of(_state.queue);
    final curObj = (_state.queueIndex >= 0 && _state.queueIndex < q.length)
        ? q[_state.queueIndex]
        : null;
    final item = q.removeAt(oldIndex);
    q.insert(newIndex, item);
    final found = curObj == null
        ? -1
        : q.indexWhere((e) => identical(e, curObj));
    _set(
      _state.copyWith(
        queue: List<TrackRef>.unmodifiable(q),
        queueIndex: found >= 0 ? found : _state.queueIndex,
      ),
    );
  }

  @override
  Future<void> clearQueue({bool keepCurrent = true}) async {
    if (_disposed) return;
    if (keepCurrent &&
        _state.currentTrack != null &&
        _state.status != PlaybackStatus.idle &&
        _state.queue.isNotEmpty) {
      final cur =
          _state.queue[_state.queueIndex.clamp(0, _state.queue.length - 1)];
      _set(
        _state.copyWith(
          queue: List<TrackRef>.unmodifiable(<TrackRef>[cur]),
          queueIndex: 0,
        ),
      );
    } else {
      _set(PlaybackState.initial());
    }
  }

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
