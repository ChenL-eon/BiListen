// 二期 9C：Windows 桌面悬浮歌词原生桥接口与事件/坐标模型（纯 Dart，可离线单测）。

/// 原生窗口事件码（与 `bilisten_lyrics.cpp` 对齐）：
/// - `1`：用户点击悬浮歌词右上角的「关闭」按钮；
/// - `2`：用户点击悬浮歌词右上角的「锁定」按钮（请求锁定鼠标穿透）；
/// - `3`：用户拖动结束或滚轮调整字号（请求读取并持久化最新坐标与缩放）。
class DesktopLyricsEvent {
  const DesktopLyricsEvent(this.code, this.value);

  final int code;
  final int value;
}

/// 桌面悬浮歌词窗的位置与缩放信息。
class DesktopLyricsBounds {
  const DesktopLyricsBounds({
    required this.x,
    required this.y,
    required this.fontScalePercent,
  });

  final int x;
  final int y;
  final int fontScalePercent;
}

/// 桌面悬浮歌词原生窗口能力抽象。
abstract interface class DesktopLyricsBridge {
  /// 创建或复用桌面歌词置顶窗口并显示（不抢输入焦点）；返回 true 表示窗口已显示。
  ///
  /// [x] / [y] 传 null（或负数）时由原生放置到屏幕上方居中默认位置。
  bool show({
    required int ownerHwnd,
    int? x,
    int? y,
    required int fontScalePercent,
  });

  /// 更新显示的两行文本：[hasLyric] 为 false 时 [currentLine] 作为柔和提示文案显示。
  void update({
    required String currentLine,
    required String nextLine,
    required bool hasLyric,
  });

  /// 设置鼠标穿透锁定（true 时设 `WS_EX_TRANSPARENT` 穿透鼠标，取消时恢复可拖动可点击）。
  void setLocked(bool locked);

  void setVisible(bool visible);

  /// 非阻塞拉取一条原生窗口事件；无事件时返回 null。
  DesktopLyricsEvent? pollEvent();

  /// 读取当前窗口坐标与字号百分比（窗口未创建时返回当前缓存值或默认）。
  DesktopLyricsBounds? getBounds();

  /// 销毁原生悬浮窗并释放全部原生资源（退出 App 时必须调用）。
  void dispose();
}

/// 非 Windows / 测试环境 / DLL 加载失败时的空实现。
class NoopDesktopLyricsBridge implements DesktopLyricsBridge {
  const NoopDesktopLyricsBridge();

  @override
  bool show({
    required int ownerHwnd,
    int? x,
    int? y,
    required int fontScalePercent,
  }) => false;

  @override
  void update({
    required String currentLine,
    required String nextLine,
    required bool hasLyric,
  }) {}

  @override
  void setLocked(bool locked) {}

  @override
  void setVisible(bool visible) {}

  @override
  DesktopLyricsEvent? pollEvent() => null;

  @override
  DesktopLyricsBounds? getBounds() => null;

  @override
  void dispose() {}
}
