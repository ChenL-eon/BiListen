import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'desktop_models.dart';

/// 桌面壳本地偏好（独立于 `AppSettingsData`，不改动阶段 5 已验收的数据结构）。

/// 桌面壳本地偏好（独立于 `AppSettingsData`，不改动阶段 5 已验收的数据结构）。
///
/// 用户拍板默认值：
/// - [closeToTray] = true（点右上角 X 默认最小化到托盘，托盘右键「退出 BiListen」真正退出）；
/// - [minimizeToTray] = false（点最小化按钮默认走普通最小化缩到任务栏，不进托盘）。
class DesktopShellPrefs {
  const DesktopShellPrefs({
    this.windowBounds,
    this.isMaximized = false,
    this.closeToTray = true,
    this.minimizeToTray = false,
    this.smtcEnabled = true,
    this.lyricsEnabled = false,
    this.lyricsLocked = false,
  });

  final WindowBoundsData? windowBounds;
  final bool isMaximized;
  final bool closeToTray;
  final bool minimizeToTray;

  /// 是否启用 Windows SMTC 系统媒体面板（默认 true；开启且就绪期间接管物理媒体键）。
  final bool smtcEnabled;

  /// 是否启用 Windows 桌面悬浮歌词（二期 9C，默认 false，由用户主动开启）。
  final bool lyricsEnabled;

  /// 桌面悬浮歌词是否锁定为鼠标穿透态（默认 false；锁定后可通过设置页/托盘菜单解锁）。
  final bool lyricsLocked;

  DesktopShellPrefs copyWith({
    WindowBoundsData? windowBounds,
    bool? isMaximized,
    bool? closeToTray,
    bool? minimizeToTray,
    bool? smtcEnabled,
    bool? lyricsEnabled,
    bool? lyricsLocked,
  }) {
    return DesktopShellPrefs(
      windowBounds: windowBounds ?? this.windowBounds,
      isMaximized: isMaximized ?? this.isMaximized,
      closeToTray: closeToTray ?? this.closeToTray,
      minimizeToTray: minimizeToTray ?? this.minimizeToTray,
      smtcEnabled: smtcEnabled ?? this.smtcEnabled,
      lyricsEnabled: lyricsEnabled ?? this.lyricsEnabled,
      lyricsLocked: lyricsLocked ?? this.lyricsLocked,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DesktopShellPrefs &&
      other.windowBounds == windowBounds &&
      other.isMaximized == isMaximized &&
      other.closeToTray == closeToTray &&
      other.minimizeToTray == minimizeToTray &&
      other.smtcEnabled == smtcEnabled &&
      other.lyricsEnabled == lyricsEnabled &&
      other.lyricsLocked == lyricsLocked;

  @override
  int get hashCode => Object.hash(
    windowBounds,
    isMaximized,
    closeToTray,
    minimizeToTray,
    smtcEnabled,
    lyricsEnabled,
    lyricsLocked,
  );

  @override
  String toString() =>
      'DesktopShellPrefs(bounds: $windowBounds, max: $isMaximized, '
      'closeToTray: $closeToTray, minimizeToTray: $minimizeToTray, '
      'smtcEnabled: $smtcEnabled)';
}

/// 基于 `shared_preferences` 的桌面壳设置持久化（带内存兜底，绝不存敏感信息）。
class DesktopShellStorage {
  static const String keyWindowBounds = 'biting.desktop.window_bounds';
  static const String keyWindowMaximized = 'biting.desktop.window_maximized';
  static const String keyCloseToTray = 'biting.desktop.close_to_tray';
  static const String keyMinimizeToTray = 'biting.desktop.minimize_to_tray';
  static const String keySmtcEnabled = 'biting.desktop.smtc_enabled';
  static const String keyLyricsEnabled = 'biting.desktop.lyrics_enabled';
  static const String keyLyricsLocked = 'biting.desktop.lyrics_locked';
  static const String keyLyricsWindowX = 'biting.desktop.lyrics_window_x';
  static const String keyLyricsWindowY = 'biting.desktop.lyrics_window_y';
  static const String keyLyricsFontScale = 'biting.desktop.lyrics_font_scale';

  static const double minWindowWidth = kDesktopMinWindowWidth;
  static const double minWindowHeight = kDesktopMinWindowHeight;

  factory DesktopShellStorage({SharedPreferences? prefs}) =>
      DesktopShellStorage._(prefs);

  DesktopShellStorage._(this._prefs);

  SharedPreferences? _prefs;
  DesktopShellPrefs _memory = const DesktopShellPrefs();
  int? _lyricsX;
  int? _lyricsY;
  int _lyricsFontScale = 100;

  int? get lyricsX => _lyricsX;
  int? get lyricsY => _lyricsY;
  int get lyricsFontScale => _lyricsFontScale;

  Future<SharedPreferences?> _resolvePrefs() async {
    if (_prefs != null) return _prefs;
    try {
      _prefs = await SharedPreferences.getInstance();
    } on Object {
      _prefs = null;
    }
    return _prefs;
  }

  Future<DesktopShellPrefs> load() async {
    final prefs = await _resolvePrefs();
    if (prefs == null) return _memory;
    try {
      final boundsRaw = prefs.getString(keyWindowBounds);
      WindowBoundsData? bounds;
      if (boundsRaw != null && boundsRaw.isNotEmpty) {
        try {
          bounds = WindowBoundsData.tryFromJson(jsonDecode(boundsRaw));
        } on Object {
          bounds = null;
        }
      }
      final loaded = DesktopShellPrefs(
        windowBounds: bounds,
        isMaximized: prefs.getBool(keyWindowMaximized) ?? false,
        closeToTray: prefs.getBool(keyCloseToTray) ?? true,
        minimizeToTray: prefs.getBool(keyMinimizeToTray) ?? false,
        smtcEnabled: prefs.getBool(keySmtcEnabled) ?? true,
        lyricsEnabled: prefs.getBool(keyLyricsEnabled) ?? false,
        lyricsLocked: prefs.getBool(keyLyricsLocked) ?? false,
      );
      _lyricsX = prefs.getInt(keyLyricsWindowX);
      _lyricsY = prefs.getInt(keyLyricsWindowY);
      _lyricsFontScale = (prefs.getInt(keyLyricsFontScale) ?? 100).clamp(
        80,
        160,
      );
      _memory = loaded;
      return loaded;
    } on Object {
      return _memory;
    }
  }

  Future<void> saveWindowPlacement({
    required WindowBoundsData? bounds,
    required bool isMaximized,
  }) async {
    _memory = _memory.copyWith(windowBounds: bounds, isMaximized: isMaximized);
    final prefs = await _resolvePrefs();
    if (prefs == null) return;
    try {
      await Future.wait([
        if (bounds != null)
          prefs.setString(keyWindowBounds, jsonEncode(bounds.toJson())),
        prefs.setBool(keyWindowMaximized, isMaximized),
      ]);
    } on Object {
      // 持久化失败时保留内存态，不影响桌面交互。
    }
  }

  Future<void> saveCloseToTray(bool value) async {
    _memory = _memory.copyWith(closeToTray: value);
    final prefs = await _resolvePrefs();
    if (prefs == null) return;
    try {
      await prefs.setBool(keyCloseToTray, value);
    } on Object {
      // 忽略写入异常，保留会话值。
    }
  }

  Future<void> saveMinimizeToTray(bool value) async {
    _memory = _memory.copyWith(minimizeToTray: value);
    final prefs = await _resolvePrefs();
    if (prefs == null) return;
    try {
      await prefs.setBool(keyMinimizeToTray, value);
    } on Object {
      // 忽略写入异常，保留会话值。
    }
  }

  Future<void> saveSmtcEnabled(bool value) async {
    _memory = _memory.copyWith(smtcEnabled: value);
    final prefs = await _resolvePrefs();
    if (prefs == null) return;
    try {
      await prefs.setBool(keySmtcEnabled, value);
    } on Object {
      // 忽略写入异常，保留会话值。
    }
  }

  Future<void> saveLyricsEnabled(bool value) async {
    _memory = _memory.copyWith(lyricsEnabled: value);
    final prefs = await _resolvePrefs();
    if (prefs == null) return;
    try {
      await prefs.setBool(keyLyricsEnabled, value);
    } on Object {
      // 忽略写入异常，保留会话值。
    }
  }

  Future<void> saveLyricsLocked(bool value) async {
    _memory = _memory.copyWith(lyricsLocked: value);
    final prefs = await _resolvePrefs();
    if (prefs == null) return;
    try {
      await prefs.setBool(keyLyricsLocked, value);
    } on Object {
      // 忽略写入异常，保留会话值。
    }
  }

  /// 保存桌面悬浮歌词窗口坐标与字号缩放百分比（拖动结束、滚轮缩放或退出前调用）。
  Future<void> saveLyricsPlacement(int? x, int? y, int fontScale) async {
    _lyricsX = x;
    _lyricsY = y;
    _lyricsFontScale = fontScale.clamp(80, 160);
    final prefs = await _resolvePrefs();
    if (prefs == null) return;
    try {
      await Future.wait([
        if (x != null)
          prefs.setInt(keyLyricsWindowX, x)
        else
          prefs.remove(keyLyricsWindowX),
        if (y != null)
          prefs.setInt(keyLyricsWindowY, y)
        else
          prefs.remove(keyLyricsWindowY),
        prefs.setInt(keyLyricsFontScale, _lyricsFontScale),
      ]);
    } on Object {
      // 忽略写入异常，保留会话值。
    }
  }
}
