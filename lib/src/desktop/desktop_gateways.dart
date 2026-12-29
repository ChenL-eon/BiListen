import 'desktop_models.dart';

/// 一次窗口关闭请求的决议句柄。
///
/// 原生 `WindowCloseRequestedEvent` 到来时必须**同步**决定是否 [cancel]：
/// 一旦在 `await` 之后再取消，原生关闭可能已按默认放行执行。
class DesktopWindowCloseDecision {
  DesktopWindowCloseDecision({
    required this.isCancelable,
    required this.onCancel,
  });

  final bool isCancelable;
  final void Function() onCancel;
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  /// 同步取消关闭请求（幂等；不可取消请求返回 false）。
  bool cancel() {
    if (_cancelled) return true;
    if (!isCancelable) return false;
    _cancelled = true;
    onCancel();
    return true;
  }
}

sealed class DesktopWindowEvent {
  const DesktopWindowEvent();
}

class DesktopWindowCloseRequestedEvent extends DesktopWindowEvent {
  const DesktopWindowCloseRequestedEvent(this.decision);

  final DesktopWindowCloseDecision decision;
}

/// 窗口移动或尺寸变化（去抖与持久化策略由上层统一处理）。
class DesktopWindowGeometryChangedEvent extends DesktopWindowEvent {
  const DesktopWindowGeometryChangedEvent();
}

class DesktopWindowMinimizedEvent extends DesktopWindowEvent {
  const DesktopWindowMinimizedEvent();
}

class DesktopWindowRestoredEvent extends DesktopWindowEvent {
  const DesktopWindowRestoredEvent();
}

class DesktopWindowMaximizedEvent extends DesktopWindowEvent {
  const DesktopWindowMaximizedEvent();
}

class DesktopWindowClosedEvent extends DesktopWindowEvent {
  const DesktopWindowClosedEvent();
}

typedef DesktopWindowEventListener = void Function(DesktopWindowEvent event);

/// 主窗口原生能力抽象（真实实现走 window_manager，测试走 fake）。
abstract interface class DesktopWindowGateway {
  bool get isVisible;
  bool get isMinimized;
  bool get isMaximized;

  WindowBoundsData get bounds;

  void setBounds(WindowBoundsData bounds);
  void setMinimumSize(double width, double height);

  void show();
  void hide();
  void focus();
  void maximize();
  void minimize();
  void restore();

  /// 还原最小化/隐藏并激活到前台（幂等）。
  void showAndFocus();

  /// 请求正常关闭窗口（触发 `WindowCloseRequestedEvent` 流程）。
  bool requestClose();

  /// 绕过可取消请求钩子，直接向原生窗口投递 `WM_CLOSE`（退出兜底使用，绝不粗暴杀进程）。
  void postNativeCloseMessage();

  void addListener(DesktopWindowEventListener listener);
  void removeListener(DesktopWindowEventListener listener);
  void dispose();
}

/// 系统托盘原生能力抽象。
abstract interface class DesktopTrayGateway {
  bool initialize({
    required void Function() onActivateWindow,
    required void Function() onTogglePlay,
    required void Function() onNext,
    required void Function() onQuit,
    void Function()? onToggleLyrics,
    void Function()? onToggleLyricsLock,
  });

  /// 更新右键菜单第二项文案（播放中显示「暂停」，其余显示「播放」）。
  void setPlayPauseLabel(String label);

  /// 更新桌面歌词菜单项文案（开启/关闭、锁定/解锁穿透，保障穿透态可一键解锁）。
  void setLyricsMenuLabels({
    required String toggleLabel,
    required String lockLabel,
  });

  void setTooltip(String tooltip);

  /// 移除托盘图标并释放原生菜单/监听器句柄（退出前必须主动调用，避免任务栏残留幽灵图标）。
  void dispose();
}

/// 全局媒体键 / 备用组合键抽象。
abstract interface class DesktopHotkeyGateway {
  /// 注册全局热键并返回成功注册项的描述列表；被系统或其他软件占用时跳过不抛异常。
  ///
  /// [includePhysicalMediaKeys] 为 false 时只注册 Ctrl+Alt 备用组合键、跳过物理媒体键
  /// （阶段 9B：SMTC 就绪接管物理媒体键期间防止一次按键同时触发 SMTC 与 App 热键跳两首）。
  List<String> register({
    required void Function(DesktopMediaAction action) onAction,
    bool includePhysicalMediaKeys = true,
  });

  void dispose();
}
