/// 底层音频引擎事件类型（纯 Dart，不暴露具体播放插件类型）。
enum EngineEventType {
  position,
  duration,
  playingChanged,
  buffering,
  completed,
  error,
}

class EngineEvent {
  const EngineEvent._(this.type, {this.value, this.flag = false, this.message});

  final EngineEventType type;

  /// duration 型事件用（Duration? 允许空）。
  final Duration? value;

  /// playingChanged / buffering 事件携带的布尔值。
  final bool flag;
  final String? message;

  factory EngineEvent.position(Duration position) =>
      EngineEvent._(EngineEventType.position, value: position);
  factory EngineEvent.duration(Duration? duration) =>
      EngineEvent._(EngineEventType.duration, value: duration);
  factory EngineEvent.playingChanged(bool playing) =>
      EngineEvent._(EngineEventType.playingChanged, flag: playing);
  factory EngineEvent.buffering(bool buffering) =>
      EngineEvent._(EngineEventType.buffering, flag: buffering);
  factory EngineEvent.completed() =>
      const EngineEvent._(EngineEventType.completed);
  factory EngineEvent.error(String message) =>
      EngineEvent._(EngineEventType.error, message: message);
}

/// 底层音频播放引擎最小契约。
///
/// 约定：
/// - [load] 只加载指定音频源和请求头、定位到初始进度，**不自动播放**；
/// - [play] 立即返回（不等待整首播放结束），异步播放失败通过 [events] 发出 error；
/// - [load] 自身的加载失败直接 throw，不重复往 [events] 发 error（由上层统一处理重试）。
abstract interface class AudioEngine {
  Stream<EngineEvent> get events;

  Future<void> load({
    required String url,
    required Map<String, String> headers,
    required Duration initialPosition,
    required String tag,
  });

  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> setVolume(double volume);
  Future<void> stop();
  Future<void> dispose();
}
