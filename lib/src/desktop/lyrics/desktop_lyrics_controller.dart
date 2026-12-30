import 'dart:async';

import '../../data/lyrics/lrc_parser.dart';
import '../../data/lyrics/lyric_models.dart';
import '../../player/playback_service.dart';
import 'desktop_lyrics_bridge.dart';

/// 二期 9C：Windows 桌面悬浮歌词纯 Dart 协调器。
///
/// 单一职责与真源划分：
/// - `enabled` / `locked` 的用户持久化真源由 `DesktopShellService.prefs` 持有（与设置页开关、
///   托盘菜单共享 `prefsStream`）；本控制器执行窗口显示、穿透样式与歌词推送。
/// - 原生悬浮窗上的「关闭」「锁定」按钮点击、拖动结束、滚轮缩放通过轮询事件队列上行，
///   再通过 [onNativeToggleRequested] / [onPlacementChanged] 回调回写外部持久化，三端同步。
/// - 每秒（或播放器推流频率）从 `playback.stateStream` 读取进度计算当前行与下一行，**仅当文本变化时**
///   才调用 `bridge.update` 重绘，相同帧零 FFI 写入。
class DesktopLyricsController {
  DesktopLyricsController({
    required this.playback,
    required this.bridge,
    required this.hwndProvider,
    this.pollInterval = const Duration(milliseconds: 150),
    this.onNativeToggleRequested,
    this.onPlacementChanged,
  });

  final PlaybackService playback;
  final DesktopLyricsBridge bridge;
  final int? Function() hwndProvider;

  /// 原生事件轮询间隔（仅窗口开启时轮询，关闭时绝不空转）。
  final Duration pollInterval;

  /// 原生窗口按钮请求切换开关或锁定态回调（参数：`enabled, locked`）。
  void Function(bool enabled, bool locked)? onNativeToggleRequested;

  /// 拖动或滚轮调整后的最新位置与缩放回调（供持久化落盘）。
  void Function(int? x, int? y, int fontScalePercent)? onPlacementChanged;

  bool _enabled = false;
  bool _locked = false;
  int? _x;
  int? _y;
  int _fontScale = 100;

  List<LyricLine> _lines = const <LyricLine>[];
  String _emptyStatusText = 'BiListen 桌面歌词 · 播放音乐自动匹配';

  String _lastCur = '\u0000';
  String _lastNext = '\u0000';
  bool _lastHasLyric = false;

  StreamSubscription<PlaybackState>? _playbackSub;
  Timer? _pollTimer;
  bool _disposed = false;
  bool _initialized = false;

  bool get enabled => _enabled;
  bool get locked => _locked;

  /// 桌面壳启动完成后调用（幂等）。
  void initialize({
    required bool initialEnabled,
    required bool initialLocked,
    int? x,
    int? y,
    int fontScale = 100,
  }) {
    if (_disposed || _initialized) return;
    _initialized = true;
    _locked = initialLocked;
    _x = x;
    _y = y;
    _fontScale = fontScale.clamp(80, 160);

    bridge.setLocked(_locked);
    _playbackSub = playback.stateStream.listen((_) {
      _pushLyricIfNeeded(force: false);
    });

    // 先用当前播放器快照填充一次文本（避免开启后第一帧空白），再按 initialEnabled 显示窗口。
    _pushLyricIfNeeded(force: true);
    if (initialEnabled) {
      setEnabled(true);
    }
  }

  void setEnabled(bool value) {
    if (_disposed) return;
    if (_enabled == value) return;
    _enabled = value;
    if (value) {
      final hwnd = hwndProvider();
      final ok = bridge.show(
        ownerHwnd: hwnd ?? 0,
        x: _x,
        y: _y,
        fontScalePercent: _fontScale,
      );
      if (ok) {
        bridge.setLocked(_locked);
        _pushLyricIfNeeded(force: true);
        _pollTimer ??= Timer.periodic(pollInterval, (_) => pollNativeEvents());
      } else {
        // 原生窗口显示失败（如 DLL 缺失）：回滚内部状态，外部 prefs 由上层同步回 false。
        _enabled = false;
      }
    } else {
      _pollTimer?.cancel();
      _pollTimer = null;
      bridge.setVisible(false);
    }
  }

  void setLocked(bool value) {
    if (_disposed) return;
    if (_locked == value) return;
    _locked = value;
    bridge.setLocked(value);
  }

  /// 更新桌面歌词文本来源（由歌词控制器在匹配结果变化时同步推送）。
  ///
  /// [lines] 为空时，桌面歌词当前行显示 [statusText]（例如「正在匹配歌词…」「暂无歌词」）。
  void setLyricLines(List<LyricLine> lines, {String statusText = ''}) {
    if (_disposed) return;
    _lines = List<LyricLine>.unmodifiable(lines);
    if (statusText.isNotEmpty) {
      _emptyStatusText = statusText;
    }
    _pushLyricIfNeeded(force: true);
  }

  void _pushLyricIfNeeded({required bool force}) {
    if (_disposed || !_enabled) return;

    String cur;
    String next;
    bool hasLyric;

    if (_lines.isEmpty) {
      hasLyric = false;
      cur = _emptyStatusText;
      next = '';
    } else {
      hasLyric = true;
      final posMs = playback.currentState.position.inMilliseconds;
      final idx = findActiveLineIndex(_lines, posMs);
      if (idx < 0) {
        cur = '♪ 前奏中 · 即将开始';
        next = _lines.first.text;
      } else {
        cur = _lines[idx].text;
        next = (idx + 1 < _lines.length) ? _lines[idx + 1].text : '';
      }
    }

    if (!force &&
        cur == _lastCur &&
        next == _lastNext &&
        hasLyric == _lastHasLyric) {
      return;
    }
    _lastCur = cur;
    _lastNext = next;
    _lastHasLyric = hasLyric;
    bridge.update(currentLine: cur, nextLine: next, hasLyric: hasLyric);
  }

  /// 拉取并处理原生悬浮窗用户交互事件（公开供单测手动推进）。
  void pollNativeEvents() {
    if (_disposed) return;
    for (var i = 0; i < 10; i++) {
      final evt = bridge.pollEvent();
      if (evt == null) return;
      switch (evt.code) {
        case 1: // 原生窗口点「关闭」
          setEnabled(false);
          onNativeToggleRequested?.call(false, _locked);
        case 2: // 原生窗口点「锁定」
          setLocked(true);
          onNativeToggleRequested?.call(true, true);
        case 3: // 拖动结束或滚轮缩放
          final b = bridge.getBounds();
          if (b != null) {
            _x = b.x;
            _y = b.y;
            _fontScale = b.fontScalePercent.clamp(80, 160);
            onPlacementChanged?.call(_x, _y, _fontScale);
          }
      }
    }
  }

  /// 退出 App 前同步调用：取消 Timer/流订阅并销毁原生悬浮窗，零残留。
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _pollTimer?.cancel();
    _pollTimer = null;
    unawaited(_playbackSub?.cancel());
    _playbackSub = null;

    if (_enabled) {
      final b = bridge.getBounds();
      if (b != null) {
        onPlacementChanged?.call(b.x, b.y, b.fontScalePercent);
      }
    }
    bridge.dispose();
  }
}
