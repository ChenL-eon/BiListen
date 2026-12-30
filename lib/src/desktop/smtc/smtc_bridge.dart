/// 阶段 9B：Windows SMTC 系统媒体面板桥接抽象（纯 Dart，零 FFI / 零平台插件依赖，便于单测）。
///
/// 状态码与原生 `windows/bilisten_smtc/bilisten_smtc.cpp` 严格一致：
/// - statusCode：0 = Stopped/Idle，1 = Playing，2 = Paused；
/// - 事件编码：见 [SmtcEventType.code]。
library;

/// SMTC 上报给 Dart 的事件类型。
enum SmtcEventType {
  play(1),
  pause(2),
  next(3),
  previous(4),
  stop(5),
  seek(6),
  initResult(7);

  const SmtcEventType(this.code);

  final int code;

  static SmtcEventType? fromCode(int code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return null;
  }
}

/// 一次从 SMTC 事件队列取出的控制事件。
class SmtcEvent {
  const SmtcEvent(this.type, {this.value = 0});

  final SmtcEventType type;

  /// `seek` 事件时为目标毫秒位置；`initResult` 事件时为 0（成功）或 HRESULT 错误码。
  final int value;
}

/// SMTC 原生能力抽象接口（Dart 侧只同步非阻塞调用，绝不跨线程回调）。
abstract interface class SmtcBridge {
  /// 启动原生 STA 工作线程并绑定主窗口 [hwnd]；返回 true 表示已发起初始化。
  bool start(int hwnd);

  /// 开启/关闭系统媒体面板接管。
  void setEnabled(bool enabled);

  /// 推送当前曲目元数据（标题、UP 主、封面 URL / 本地封面文件路径、总时长毫秒与前后曲可用性）。
  void setMetadata({
    required String title,
    required String artist,
    String? coverUrl,
    String? coverPath,
    required int durationMs,
    required bool canNext,
    required bool canPrevious,
  });

  /// 推送播放状态与进度/总时长（毫秒）。
  void setPlayback({
    required int statusCode,
    required int positionMs,
    required int durationMs,
  });

  /// 主动拉取并清空当前已积压的 SMTC 控制事件（由 Dart Timer 周期性调用）。
  List<SmtcEvent> pollEvents();

  /// 关闭面板、注销事件订阅并 join 原生工作线程（幂等，释放后工作线程零残留）。
  void stop();
}

/// 非 Windows / 测试宿主 / DLL 缺失时的空实现：绝不抛异常、绝不触发 SMTC 就绪回调，
/// 从而保证原物理媒体键全局热键始终按原逻辑工作。
class NoopSmtcBridge implements SmtcBridge {
  const NoopSmtcBridge();

  @override
  bool start(int hwnd) => false;

  @override
  void setEnabled(bool enabled) {}

  @override
  void setMetadata({
    required String title,
    required String artist,
    String? coverUrl,
    String? coverPath,
    required int durationMs,
    required bool canNext,
    required bool canPrevious,
  }) {}

  @override
  void setPlayback({
    required int statusCode,
    required int positionMs,
    required int durationMs,
  }) {}

  @override
  List<SmtcEvent> pollEvents() => const <SmtcEvent>[];

  @override
  void stop() {}
}
