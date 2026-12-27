import 'dart:io';

import 'desktop_models.dart';
import 'desktop_monitors.dart';
import 'desktop_shell_storage.dart';
import 'native_desktop_gateways.dart';

/// `main()` 预恢复窗口位置与桌面壳首帧后最大化动作之间的单次交接数据。
class DesktopStartupHandoff {
  DesktopStartupHandoff._();

  static bool _pendingStartMaximized = false;

  static void record(bool value) => _pendingStartMaximized = value;

  /// 读取一次后清零（防止热重载/容器重建导致重复最大化）。
  static bool consumeStartMaximized() {
    final v = _pendingStartMaximized;
    _pendingStartMaximized = false;
    return v;
  }

  static void resetForTest() {
    _pendingStartMaximized = false;
  }
}

/// 在 `runApp()` 之前（原生 Flutter 模板尚未 `Show()` 主窗口时）执行：
/// 1. 设置最小窗口尺寸（960×640）；
/// 2. 若存在合法且未越出屏幕的尺寸记忆，提前把窗口 bounds 设为记忆值——这样首帧绘制完成后
///    原生 runner 第一次 `Show()` 出来就是最终尺寸与位置，**不会出现「先 1280×800 弹出再跳变」的闪动**；
/// 3. 若记忆坐标落在所有显示器之外（如外接屏拔掉）或缓存损坏，回落到主屏工作区居中，
///    且取消本次自动最大化（避免最大化到不可见坐标）；
/// 4. 若上次是最大化退出，先恢复其非最大化 bounds，并记录标记交给桌面壳在首帧显示后再 `maximize()`。
///
/// 非 Windows 或测试环境下立即返回；内部所有原生调用均被容错保护，绝不阻塞 `runApp`。
Future<void> prepareDesktopStartup() async {
  if (!Platform.isWindows || Platform.environment['FLUTTER_TEST'] == 'true') {
    return;
  }
  try {
    final storage = DesktopShellStorage();
    final prefs = await storage.load();
    final monitor = Win32DesktopMonitorProvider();

    final placement = resolveWindowStartupPlacement(
      savedBounds: prefs.windowBounds,
      savedIsMaximized: prefs.isMaximized,
      primaryWorkArea: monitor.primaryWorkArea,
      isOnAnyMonitor:
          prefs.windowBounds != null &&
          monitor.isBoundsOnAnyMonitor(prefs.windowBounds!),
    );

    final gateway = NativeDesktopWindowGateway.tryCreate();
    if (gateway != null) {
      try {
        gateway.setMinimumSize(kDesktopMinWindowWidth, kDesktopMinWindowHeight);
        // 首次无缓存且缓存非损坏时，保留原生模板的默认位置不强行改动；
        // 有记忆 bounds 或触发越界/非法回落保护时，显式设置计算好的 bounds。
        if (placement.usedSavedBounds || placement.fellBackToCenter) {
          gateway.setBounds(placement.bounds);
        }
      } finally {
        gateway.dispose();
      }
    }

    DesktopStartupHandoff.record(placement.shouldMaximize);
  } on Object {
    DesktopStartupHandoff.record(false);
  }
}
