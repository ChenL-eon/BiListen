import 'dart:ffi';
import 'dart:io';

import 'desktop_models.dart';

/// 显示器工作区与窗口越界查询抽象（纯 Dart 接口，便于测试注入模拟多显示器状态）。
abstract interface class DesktopMonitorProvider {
  /// 主屏工作区（逻辑像素/像素比例由 Win32 返回值决定，用于居中与回落计算）。
  WindowBoundsData get primaryWorkArea;

  /// 窗口矩形是否与虚拟桌面（所有显示器并集包围盒）存在实际重叠。
  bool isBoundsOnAnyMonitor(WindowBoundsData bounds);
}

/// 非 Windows 或 Win32 查询失败时的保守兜底实现。
class FallbackDesktopMonitorProvider implements DesktopMonitorProvider {
  const FallbackDesktopMonitorProvider();

  @override
  WindowBoundsData get primaryWorkArea =>
      const WindowBoundsData(x: 0, y: 0, width: 1920, height: 1040);

  @override
  bool isBoundsOnAnyMonitor(WindowBoundsData bounds) {
    final area = primaryWorkArea;
    final overlapX =
        bounds.x < area.x + area.width && bounds.x + bounds.width > area.x;
    final overlapY =
        bounds.y < area.y + area.height && bounds.y + bounds.height > area.y;
    return overlapX && overlapY;
  }
}

typedef _GetSystemMetricsNative = Int32 Function(Int32 nIndex);
typedef _GetSystemMetricsDart = int Function(int nIndex);

/// 基于 Win32 `GetSystemMetrics` 的轻量显示器范围查询（纯值参数与返回值，零内存分配、无第三方 FFI 包依赖）。
class Win32DesktopMonitorProvider implements DesktopMonitorProvider {
  Win32DesktopMonitorProvider();

  static const int _smCxScreen = 0;
  static const int _smCyScreen = 1;
  static const int _smXVVirtualScreen = 76;
  static const int _smYVirtualScreen = 77;
  static const int _smCxVirtualScreen = 78;
  static const int _smCyVirtualScreen = 79;

  static final _GetSystemMetricsDart? _metrics = _loadMetrics();

  static _GetSystemMetricsDart? _loadMetrics() {
    if (!Platform.isWindows) return null;
    try {
      final user32 = DynamicLibrary.open('user32.dll');
      return user32
          .lookupFunction<_GetSystemMetricsNative, _GetSystemMetricsDart>(
            'GetSystemMetrics',
          );
    } on Object {
      // 原生动态库不可用时回落到默认桌面尺寸。
      return null;
    }
  }

  @override
  WindowBoundsData get primaryWorkArea {
    final metrics = _metrics;
    if (metrics == null) {
      return const FallbackDesktopMonitorProvider().primaryWorkArea;
    }
    try {
      final w = metrics(_smCxScreen);
      final h = metrics(_smCyScreen);
      if (w <= 0 || h <= 0) {
        return const FallbackDesktopMonitorProvider().primaryWorkArea;
      }
      return WindowBoundsData(
        x: 0,
        y: 0,
        width: w.toDouble(),
        height: h.toDouble(),
      );
    } on Object {
      // 查询失败回落默认工作区。
      return const FallbackDesktopMonitorProvider().primaryWorkArea;
    }
  }

  @override
  bool isBoundsOnAnyMonitor(WindowBoundsData bounds) {
    final metrics = _metrics;
    if (metrics == null) {
      return const FallbackDesktopMonitorProvider().isBoundsOnAnyMonitor(
        bounds,
      );
    }
    try {
      final vx = metrics(_smXVVirtualScreen);
      final vy = metrics(_smYVirtualScreen);
      final vw = metrics(_smCxVirtualScreen);
      final vh = metrics(_smCyVirtualScreen);
      if (vw <= 0 || vh <= 0) {
        return const FallbackDesktopMonitorProvider().isBoundsOnAnyMonitor(
          bounds,
        );
      }
      final virtualRect = WindowBoundsData(
        x: vx.toDouble(),
        y: vy.toDouble(),
        width: vw.toDouble(),
        height: vh.toDouble(),
      );
      final overlapX =
          bounds.x < virtualRect.x + virtualRect.width &&
          bounds.x + bounds.width > virtualRect.x;
      final overlapY =
          bounds.y < virtualRect.y + virtualRect.height &&
          bounds.y + bounds.height > virtualRect.y;
      return overlapX && overlapY;
    } on Object {
      // 查询失败回落保守判定。
      return const FallbackDesktopMonitorProvider().isBoundsOnAnyMonitor(
        bounds,
      );
    }
  }
}
