import 'dart:async';

import '../audio_engine.dart';
import 'media_kit_player_port.dart';

/// Windows 端基于 `media_kit`（libmpv）的底层音频引擎实现（纯 Dart 逻辑，可单测）。
///
/// 通过 [MediaKitPlayerPort] 与原生 `media_kit` 隔离，实现 `AudioEngine` 统一契约：
/// - `load` 只加载定位不自动播放（内部传 `play: false`），加载失败直接 throw 由业务层恢复；
/// - `play` 非阻塞立即返回，异步播放失败经 [events] 上报 error；
/// - 音量契约 0~1 在此换算为 mpv 的 0~100；
/// - 播完去抖：mpv 自然播完时会连续发出 `playing(false)` 与 `completed(true)`，
///   这里对 `playing(false)` 做 120ms 延迟合并（若窗口内收到 `completed` 则吞掉它），
///   确保自然播完只向上层发一个 `completed` 事件、不闪 `paused`；
/// - `load` 切换窗口内忽略旧的 `completed(true)`，防止切歌时旧流 EOF 误触发连跳两首。
class MediaKitAudioEngine implements AudioEngine {
  MediaKitAudioEngine({required this.port}) {
    _subs.addAll(<StreamSubscription<dynamic>>[
      port.positionStream.listen((p) => _emit(EngineEvent.position(p))),
      port.durationStream.listen((d) {
        if (d > Duration.zero) _emit(EngineEvent.duration(d));
      }),
      port.playingStream.listen(_onPlayingChanged),
      port.bufferingStream.listen((b) => _emit(EngineEvent.buffering(b))),
      port.completedStream.listen((c) {
        if (!c || _loading || _disposed) return;
        _cancelPendingPause();
        _emit(EngineEvent.completed());
      }),
      port.errorStream.listen((msg) => _emit(EngineEvent.error(msg))),
    ]);
  }

  final MediaKitPlayerPort port;
  final StreamController<EngineEvent> _controller =
      StreamController<EngineEvent>.broadcast();
  final List<StreamSubscription<dynamic>> _subs =
      <StreamSubscription<dynamic>>[];

  bool _disposed = false;
  bool _loading = false;
  Timer? _pendingPauseTimer;

  void _emit(EngineEvent e) {
    if (_disposed || _controller.isClosed) return;
    _controller.add(e);
  }

  void _onPlayingChanged(bool playing) {
    if (_disposed) return;
    if (playing) {
      _cancelPendingPause();
      _emit(EngineEvent.playingChanged(true));
      return;
    }
    // 收到 playing=false 时延迟短暂窗口确认是否紧跟着 completed（自然播完场景）。
    _pendingPauseTimer?.cancel();
    _pendingPauseTimer = Timer(const Duration(milliseconds: 120), () {
      _pendingPauseTimer = null;
      _emit(EngineEvent.playingChanged(false));
    });
  }

  void _cancelPendingPause() {
    _pendingPauseTimer?.cancel();
    _pendingPauseTimer = null;
  }

  @override
  Stream<EngineEvent> get events => _controller.stream;

  @override
  Future<void> load({
    required String url,
    required Map<String, String> headers,
    required Duration initialPosition,
    required String tag,
  }) async {
    if (_disposed) return;
    _cancelPendingPause();
    _loading = true;
    try {
      await port.openUrl(
        url: url,
        headers: headers,
        start: initialPosition > Duration.zero ? initialPosition : null,
        play: false,
      );
    } finally {
      // 即便加载抛错也要复位 _loading，异常原样向上抛出供 _runSession 有界重试处理。
      _loading = false;
    }
  }

  @override
  Future<void> play() async {
    if (_disposed) return;
    _cancelPendingPause();
    unawaited(
      port.play().catchError((Object e) {
        _emit(EngineEvent.error(e.toString()));
      }),
    );
  }

  @override
  Future<void> pause() async {
    if (_disposed) return;
    _cancelPendingPause();
    await port.pause();
  }

  @override
  Future<void> seek(Duration position) async {
    if (_disposed) return;
    await port.seek(position);
  }

  @override
  Future<void> setVolume(double volume) async {
    if (_disposed) return;
    final v01 = volume.clamp(0.0, 1.0).toDouble();
    // 业务契约 0.0~1.0 -> mpv volume 属性 0.0~100.0。
    await port.setVolume(v01 * 100.0);
  }

  @override
  Future<void> stop() async {
    if (_disposed) return;
    _cancelPendingPause();
    await port.stop();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _cancelPendingPause();
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    await _controller.close();
    await port.dispose();
  }
}
