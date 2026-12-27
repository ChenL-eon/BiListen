/// 桌面壳纯 Dart 数据模型与窗口恢复计算（不依赖 Flutter 或原生 FFI，便于单测）。
library;

/// 桌面主窗口最小尺寸约束（逻辑像素，与原生 runner 最小尺寸保护一致）。
const double kDesktopMinWindowWidth = 960;
const double kDesktopMinWindowHeight = 640;

/// 全局媒体/快捷键动作类型。
enum DesktopMediaAction {
  togglePlay('播放 / 暂停'),
  next('下一首'),
  previous('上一首');

  const DesktopMediaAction(this.label);

  final String label;
}

/// 窗口外框矩形（逻辑坐标，与 `Window.bounds` 读写语义一致）。
class WindowBoundsData {
  const WindowBoundsData({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  final double x;
  final double y;
  final double width;
  final double height;

  WindowBoundsData copyWith({
    double? x,
    double? y,
    double? width,
    double? height,
  }) {
    return WindowBoundsData(
      x: x ?? this.x,
      y: y ?? this.y,
      width: width ?? this.width,
      height: height ?? this.height,
    );
  }

  bool hasValidGeometry({required double minWidth, required double minHeight}) {
    if (!x.isFinite || !y.isFinite || !width.isFinite || !height.isFinite) {
      return false;
    }
    return width >= minWidth && height >= minHeight;
  }

  Map<String, double> toJson() => <String, double>{
    'x': x,
    'y': y,
    'width': width,
    'height': height,
  };

  static WindowBoundsData? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final x = _asFiniteDouble(raw['x']);
    final y = _asFiniteDouble(raw['y']);
    final w = _asFiniteDouble(raw['width']);
    final h = _asFiniteDouble(raw['height']);
    if (x == null || y == null || w == null || h == null) return null;
    return WindowBoundsData(x: x, y: y, width: w, height: h);
  }

  static double? _asFiniteDouble(Object? v) {
    if (v is num) {
      final d = v.toDouble();
      return d.isFinite ? d : null;
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is WindowBoundsData &&
      other.x == x &&
      other.y == y &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(x, y, width, height);

  @override
  String toString() =>
      'WindowBoundsData(x: $x, y: $y, width: $width, height: $height)';
}

/// 启动时窗口恢复方案。
class WindowStartupPlacement {
  const WindowStartupPlacement({
    required this.bounds,
    required this.shouldMaximize,
    required this.usedSavedBounds,
    required this.fellBackToCenter,
  });

  /// 正常（非最大化）状态下的窗口 bounds。
  final WindowBoundsData bounds;

  /// 首帧显示完成后是否需要执行最大化。
  final bool shouldMaximize;

  /// 是否采用了上次保存的坐标（false 表示使用默认尺寸）。
  final bool usedSavedBounds;

  /// 是否因为缓存越界/非法触发了屏幕居中回落保护。
  final bool fellBackToCenter;
}

/// 计算启动窗口恢复方案（含屏幕外坐标回落保护）。
///
/// 规则：
/// 1. 无缓存或缓存尺寸非法（非有限值、小于最小尺寸、负坐标异常离谱如 -32000）：
///    - 默认首次启动（savedBounds 为 null）：交给原生模板默认位置（返回居中参考值但
///      `usedSavedBounds=false`、`fellBackToCenter=false`，调用方选择不改动原生默认位置）；
///    - 非法非空缓存：`fellBackToCenter=true`，回落主屏居中且**不执行最大化**。
/// 2. 有合法尺寸缓存，但 `isOnAnyMonitor(savedBounds)` 为 false（外接屏拔掉后完全在屏幕外）：
///    回落主屏居中，`fellBackToCenter=true`，且**不执行最大化**（避免最大化到异常虚拟屏）。
/// 3. 尺寸合法且在当前显示器内：恢复保存的 bounds；若上次为最大化则置 `shouldMaximize=true`。
WindowStartupPlacement resolveWindowStartupPlacement({
  required WindowBoundsData? savedBounds,
  required bool savedIsMaximized,
  required WindowBoundsData primaryWorkArea,
  required bool isOnAnyMonitor,
  double defaultWidth = 1280,
  double defaultHeight = 800,
  double minWidth = kDesktopMinWindowWidth,
  double minHeight = kDesktopMinWindowHeight,
}) {
  WindowBoundsData defaultCentered() {
    final maxW = primaryWorkArea.width;
    final maxH = primaryWorkArea.height;
    final w = defaultWidth
        .clamp(minWidth, maxW > minWidth ? maxW : minWidth)
        .toDouble();
    final h = defaultHeight
        .clamp(minHeight, maxH > minHeight ? maxH : minHeight)
        .toDouble();
    final x = primaryWorkArea.x + ((primaryWorkArea.width - w) / 2);
    final y = primaryWorkArea.y + ((primaryWorkArea.height - h) / 2);
    return WindowBoundsData(x: x, y: y, width: w, height: h);
  }

  if (savedBounds == null) {
    return WindowStartupPlacement(
      bounds: defaultCentered(),
      shouldMaximize: false,
      usedSavedBounds: false,
      fellBackToCenter: false,
    );
  }

  // Windows 最小化窗口的经典虚拟坐标是 (-32000, -32000)：若被误写入缓存一律视为非法。
  final hasSaneCoordinate =
      savedBounds.x > -20000 &&
      savedBounds.y > -20000 &&
      savedBounds.x < 50000 &&
      savedBounds.y < 50000;
  if (!savedBounds.hasValidGeometry(minWidth: minWidth, minHeight: minHeight) ||
      !hasSaneCoordinate) {
    return WindowStartupPlacement(
      bounds: defaultCentered(),
      shouldMaximize: false,
      usedSavedBounds: false,
      fellBackToCenter: true,
    );
  }

  if (!isOnAnyMonitor) {
    return WindowStartupPlacement(
      bounds: defaultCentered(),
      shouldMaximize: false,
      usedSavedBounds: false,
      fellBackToCenter: true,
    );
  }

  // 若窗口比主屏还大很多（例如曾放在大尺寸外接屏），适当收敛宽高到当前主屏可用范围，保留左上角。
  final clampedW = savedBounds.width.clamp(
    minWidth,
    primaryWorkArea.width > minWidth ? primaryWorkArea.width : minWidth,
  );
  final clampedH = savedBounds.height.clamp(
    minHeight,
    primaryWorkArea.height > minHeight ? primaryWorkArea.height : minHeight,
  );
  final restored = savedBounds.copyWith(
    width: clampedW.toDouble(),
    height: clampedH.toDouble(),
  );

  return WindowStartupPlacement(
    bounds: restored,
    shouldMaximize: savedIsMaximized,
    usedSavedBounds: true,
    fellBackToCenter: false,
  );
}
