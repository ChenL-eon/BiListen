import 'dart:ffi' as ffi;
import 'dart:ui' show Rect, Size;

import 'package:hotkey_manager/native.dart' as hk;
import 'package:tray_manager/tray_manager.dart' as tm;
import 'package:window_manager/window_manager.dart' as wm;

import 'desktop_gateways.dart';
import 'desktop_models.dart';

/// 基于 `window_manager` 0.7.x（nativeapi 新 API）的窗口网关。
///
/// 注意：不使用 `window_manager/legacy.dart`（其中类全部 `@Deprecated`，会触发 analyze 警告）。
class NativeDesktopWindowGateway implements DesktopWindowGateway {
  NativeDesktopWindowGateway._(this._window);

  final wm.Window _window;
  final List<DesktopWindowEventListener> _listeners =
      <DesktopWindowEventListener>[];
  int? _nativeListenerId;
  bool _disposed = false;

  /// 获取主窗口网关；窗口尚未创建或原生库不可用时返回 null。
  static NativeDesktopWindowGateway? tryCreate() {
    try {
      final w = wm.WindowManager.instance.getCurrent();
      if (w == null) return null;
      return NativeDesktopWindowGateway._(w);
    } on Object {
      return null;
    }
  }

  @override
  bool get isVisible {
    try {
      return _window.isVisible;
    } on Object {
      return false;
    }
  }

  @override
  bool get isMinimized {
    try {
      return _window.isMinimized;
    } on Object {
      return true;
    }
  }

  @override
  bool get isMaximized {
    try {
      return _window.isMaximized;
    } on Object {
      return false;
    }
  }

  @override
  WindowBoundsData get bounds {
    try {
      final r = _window.bounds.toRect();
      return WindowBoundsData(
        x: r.left,
        y: r.top,
        width: r.width,
        height: r.height,
      );
    } on Object {
      return const WindowBoundsData(x: 80, y: 50, width: 1280, height: 800);
    }
  }

  /// 非接口扩展：主窗口 Win32 HWND（供 SMTC `GetForWindow` 绑定，失败返回 null）。
  int? get nativeHwndOrNull {
    try {
      final address = _window.nativeObject.address;
      return address > 0 ? address : null;
    } on Object {
      return null;
    }
  }

  @override
  void setBounds(WindowBoundsData bounds) {
    try {
      _window.bounds = Rect.fromLTWH(
        bounds.x,
        bounds.y,
        bounds.width,
        bounds.height,
      ).toNative();
    } on Object {
      // 窗口无效时忽略几何写入。
    }
  }

  @override
  void setMinimumSize(double width, double height) {
    try {
      _window.minimumSize = Size(width, height).toNative();
    } on Object {
      // 忽略设置失败。
    }
  }

  @override
  void show() {
    try {
      _window.show();
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
  }

  @override
  void hide() {
    try {
      _window.hide();
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
  }

  @override
  void focus() {
    try {
      _window.focus();
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
  }

  @override
  void maximize() {
    try {
      _window.maximize();
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
  }

  @override
  void minimize() {
    try {
      _window.minimize();
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
  }

  @override
  void restore() {
    try {
      _window.restore();
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
  }

  @override
  void showAndFocus() {
    try {
      if (_window.isMinimized) {
        _window.restore();
      }
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
    show();
    focus();
  }

  @override
  bool requestClose() {
    try {
      return _window.close();
    } on Object {
      return false;
    }
  }

  @override
  void postNativeCloseMessage() {
    try {
      final hwnd = _window.nativeObject.address;
      if (hwnd == 0) return;
      final lib = ffi.DynamicLibrary.open('user32.dll');
      final postMessage = lib
          .lookupFunction<
            ffi.Int32 Function(ffi.IntPtr, ffi.Uint32, ffi.IntPtr, ffi.IntPtr),
            int Function(int, int, int, int)
          >('PostMessageW');
      // WM_CLOSE = 0x0010。走宿主 WM_CLOSE 流程，让 SetQuitOnClose 正常退出消息循环。
      postMessage(hwnd, 0x0010, 0, 0);
    } on Object {
      // 兜底失败不抛异常。
    }
  }

  @override
  void addListener(DesktopWindowEventListener listener) {
    if (_disposed || _listeners.contains(listener)) return;
    _listeners.add(listener);
    _nativeListenerId ??= _window.addListener(_handleNativeEvent);
  }

  @override
  void removeListener(DesktopWindowEventListener listener) {
    _listeners.remove(listener);
    if (_listeners.isEmpty && _nativeListenerId != null) {
      try {
        _window.removeListener(_nativeListenerId!);
      } on Object {
        // 桌面原生调用异常安全忽略，不影响主流程。
      }
      _nativeListenerId = null;
    }
  }

  void _handleNativeEvent(wm.WindowEvent event) {
    if (_disposed || _listeners.isEmpty) return;
    // 关键：关闭请求事件必须在原生回调栈内同步派发、同步执行 cancel()，
    // 不能在中间 await，否则原生层会按未取消放行关闭窗口。
    if (event is wm.WindowCloseRequestedEvent) {
      final decision = DesktopWindowCloseDecision(
        isCancelable: event.request.isCancelable,
        onCancel: () {
          if (event.request.isPending) {
            event.request.cancel();
          }
        },
      );
      final snapshot = List<DesktopWindowEventListener>.of(_listeners);
      final mapped = DesktopWindowCloseRequestedEvent(decision);
      for (final l in snapshot) {
        l(mapped);
      }
      return;
    }

    final DesktopWindowEvent? mapped = switch (event) {
      wm.WindowResizedEvent() => const DesktopWindowGeometryChangedEvent(),
      wm.WindowMovedEvent() => const DesktopWindowGeometryChangedEvent(),
      wm.WindowMinimizedEvent() => const DesktopWindowMinimizedEvent(),
      wm.WindowRestoredEvent() => const DesktopWindowRestoredEvent(),
      wm.WindowMaximizedEvent() => const DesktopWindowMaximizedEvent(),
      wm.WindowClosedEvent() => const DesktopWindowClosedEvent(),
      _ => null,
    };
    if (mapped == null) return;
    final snapshot = List<DesktopWindowEventListener>.of(_listeners);
    for (final l in snapshot) {
      l(mapped);
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _listeners.clear();
    final id = _nativeListenerId;
    _nativeListenerId = null;
    if (id != null) {
      try {
        _window.removeListener(id);
      } on Object {
        // 桌面原生调用异常安全忽略，不影响主流程。
      }
    }
    // 不调用 _window.dispose()：原生窗口由 Flutter runner 拥有与销毁，
    // 这里仅注销我们自己的监听器；Dart wrapper 由 GC NativeFinalizer 释放。
  }
}

/// 基于 `tray_manager` 0.9.x（nativeapi 新 API）的系统托盘网关。
class NativeDesktopTrayGateway implements DesktopTrayGateway {
  tm.TrayIcon? _tray;
  tm.Menu? _menu;
  tm.MenuItem? _playPauseItem;
  tm.MenuItem? _lyricsToggleItem;
  tm.MenuItem? _lyricsLockItem;
  final List<tm.MenuItem> _items = <tm.MenuItem>[];
  final List<int> _itemListenerIds = <int>[];
  final List<int> _trayListenerIds = <int>[];
  tm.Image? _iconImage;
  bool _initialized = false;
  bool _disposed = false;
  String? _lastPlayPauseLabel;
  String? _lastLyricsToggleLabel;
  String? _lastLyricsLockLabel;

  @override
  bool initialize({
    required void Function() onActivateWindow,
    required void Function() onTogglePlay,
    required void Function() onNext,
    required void Function() onQuit,
    void Function()? onToggleLyrics,
    void Function()? onToggleLyricsLock,
  }) {
    if (_initialized || _disposed) return _initialized;
    try {
      final tray = tm.TrayIcon.create();
      if (tray == null) return false;
      _tray = tray;

      final icon = tm.ImageAsset.fromAsset(
        'windows/runner/resources/app_icon.ico',
      );
      _iconImage = icon;
      if (icon != null) {
        tray.icon = icon;
      }
      tray.setTooltip('BiListen');

      final menu = tm.Menu.create();
      if (menu == null) {
        tray.setVisible(false);
        tray.dispose();
        _tray = null;
        return false;
      }
      _menu = menu;

      final showItem = tm.MenuItem.createWithLabelAndType(
        '显示主窗口',
        tm.MenuItemType.normal,
      );
      final playPauseItem = tm.MenuItem.createWithLabelAndType(
        '播放',
        tm.MenuItemType.normal,
      );
      final nextItem = tm.MenuItem.createWithLabelAndType(
        '下一首',
        tm.MenuItemType.normal,
      );
      final quitItem = tm.MenuItem.createWithLabelAndType(
        '退出 BiListen',
        tm.MenuItemType.normal,
      );

      _bindMenuItem(showItem, menu, onActivateWindow);
      _bindMenuItem(playPauseItem, menu, onTogglePlay);
      _bindMenuItem(nextItem, menu, onNext);
      _playPauseItem = playPauseItem;

      menu.addSeparator();

      if (onToggleLyrics != null) {
        final lyricsToggleItem = tm.MenuItem.createWithLabelAndType(
          '开启桌面歌词',
          tm.MenuItemType.normal,
        );
        _lyricsToggleItem = lyricsToggleItem;
        _bindMenuItem(lyricsToggleItem, menu, onToggleLyrics);
      }
      if (onToggleLyricsLock != null) {
        final lyricsLockItem = tm.MenuItem.createWithLabelAndType(
          '锁定桌面歌词',
          tm.MenuItemType.normal,
        );
        _lyricsLockItem = lyricsLockItem;
        _bindMenuItem(lyricsLockItem, menu, onToggleLyricsLock);
      }

      menu.addSeparator();

      if (quitItem != null) {
        _items.add(quitItem);
        menu.addItem(quitItem);
        _itemListenerIds.add(
          quitItem.addListener((event) {
            if (event is tm.MenuItemClickedEvent) onQuit();
          }),
        );
      }

      tray.setContextMenu(menu);
      // 默认触发器是 none，必须显式设为右键弹菜单（左键留给恢复主窗口）。
      tray.setContextMenuTrigger(tm.ContextMenuTrigger.rightClicked);
      tray.setVisible(true);

      _trayListenerIds.add(
        tray.addListener((event) {
          switch (event) {
            case tm.TrayIconClickedEvent():
              onActivateWindow();
            case tm.TrayIconDoubleClickedEvent():
              onActivateWindow();
            case tm.TrayIconRightClickedEvent():
              // 右键由 ContextMenuTrigger.rightClicked 自动弹菜单，这里不重复处理。
              break;
          }
        }),
      );

      _initialized = true;
      return true;
    } on Object {
      _disposeInternal();
      return false;
    }
  }

  void _bindMenuItem(tm.MenuItem? item, tm.Menu menu, void Function() action) {
    if (item == null) return;
    _items.add(item);
    menu.addItem(item);
    _itemListenerIds.add(
      item.addListener((event) {
        if (event is tm.MenuItemClickedEvent) action();
      }),
    );
  }

  @override
  void setPlayPauseLabel(String label) {
    if (_disposed || label == _lastPlayPauseLabel) return;
    _lastPlayPauseLabel = label;
    try {
      final item = _playPauseItem;
      if (item != null) item.label = label;
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
  }

  @override
  void setLyricsMenuLabels({
    required String toggleLabel,
    required String lockLabel,
  }) {
    if (_disposed) return;
    try {
      if (toggleLabel != _lastLyricsToggleLabel) {
        _lastLyricsToggleLabel = toggleLabel;
        final item = _lyricsToggleItem;
        if (item != null) item.label = toggleLabel;
      }
      if (lockLabel != _lastLyricsLockLabel) {
        _lastLyricsLockLabel = lockLabel;
        final item = _lyricsLockItem;
        if (item != null) item.label = lockLabel;
      }
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
  }

  @override
  void setTooltip(String tooltip) {
    if (_disposed) return;
    try {
      _tray?.setTooltip(tooltip);
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
  }

  void _disposeInternal() {
    // 先隐藏托盘图标并摘下右键菜单，避免退出/重建期间出现点击死图标。
    final tray = _tray;
    if (tray != null) {
      try {
        tray.setVisible(false);
      } on Object {
        // 桌面原生调用异常安全忽略，不影响主流程。
      }
      try {
        tray.setContextMenu(null);
      } on Object {
        // 桌面原生调用异常安全忽略，不影响主流程。
      }
      for (final id in _trayListenerIds) {
        try {
          tray.removeListener(id);
        } on Object {
          // 桌面原生调用异常安全忽略，不影响主流程。
        }
      }
      try {
        tray.dispose();
      } on Object {
        // 桌面原生调用异常安全忽略，不影响主流程。
      }
    }
    _trayListenerIds.clear();
    _tray = null;

    for (var i = 0; i < _items.length; i++) {
      final item = _items[i];
      try {
        if (i < _itemListenerIds.length) {
          item.removeListener(_itemListenerIds[i]);
        }
      } on Object {
        // 桌面原生调用异常安全忽略，不影响主流程。
      }
      try {
        item.dispose();
      } on Object {
        // 桌面原生调用异常安全忽略，不影响主流程。
      }
    }
    _items.clear();
    _itemListenerIds.clear();
    _playPauseItem = null;

    final menu = _menu;
    if (menu != null) {
      try {
        menu.dispose();
      } on Object {
        // 桌面原生调用异常安全忽略，不影响主流程。
      }
    }
    _menu = null;

    final icon = _iconImage;
    if (icon != null) {
      try {
        icon.dispose();
      } on Object {
        // 桌面原生调用异常安全忽略，不影响主流程。
      }
    }
    _iconImage = null;
    _initialized = false;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _disposeInternal();
  }
}

/// 基于 `hotkey_manager` 0.4.x（`hotkey_manager/native.dart` 新 API）的全局热键网关。
///
/// 按模式注册：
/// 1. Windows 专用媒体键（播放/暂停、下一首、上一首）——仅当 [register] 的
///    `includePhysicalMediaKeys` 为 true（SMTC 关闭、未就绪或启动失败降级）时注册；
/// 2. 备用组合键（Ctrl+Alt+P / Ctrl+Alt+Right / Ctrl+Alt+Left）——始终注册，
///    防止媒体键被系统 SMTC 接管或被其他软件占用时仍有全局快捷键可用。
class NativeDesktopHotkeyGateway implements DesktopHotkeyGateway {
  final Map<int, DesktopMediaAction> _shortcutIdToAction =
      <int, DesktopMediaAction>{};
  final List<hk.Shortcut> _registered = <hk.Shortcut>[];
  int? _listenerId;
  bool _disposed = false;

  static const String _nativeMediaPlayPause =
      'NativeKey179'; // VK_MEDIA_PLAY_PAUSE (0xB3)
  static const String _nativeMediaNext =
      'NativeKey176'; // VK_MEDIA_NEXT_TRACK (0xB0)
  static const String _nativeMediaPrevious =
      'NativeKey177'; // VK_MEDIA_PREVIOUS_TRACK (0xB1)

  static const Map<String, (DesktopMediaAction, String)> _bindings = {
    // hotkey_manager 0.4.x 的 Windows C++ 实现只识别 `NativeKey<1..255>` 前缀
    // 解析原始 Win32 虚拟键码，不识别 `MediaPlayPause` 字符串，因此媒体键必须用 NativeKey 写法。
    _nativeMediaPlayPause: (DesktopMediaAction.togglePlay, '媒体键 播放/暂停'),
    _nativeMediaNext: (DesktopMediaAction.next, '媒体键 下一首'),
    _nativeMediaPrevious: (DesktopMediaAction.previous, '媒体键 上一首'),
    'Ctrl+Alt+P': (DesktopMediaAction.togglePlay, 'Ctrl+Alt+P'),
    'Ctrl+Alt+Right': (DesktopMediaAction.next, 'Ctrl+Alt+→'),
    'Ctrl+Alt+Left': (DesktopMediaAction.previous, 'Ctrl+Alt+←'),
  };

  @override
  List<String> register({
    required void Function(DesktopMediaAction action) onAction,
    bool includePhysicalMediaKeys = true,
  }) {
    final okLabels = <String>[];
    if (_disposed) return okLabels;
    _cleanupRegistered();

    final manager = hk.ShortcutManager.instance;
    _listenerId = manager.addListener((event) {
      if (event is hk.ShortcutActivatedEvent) {
        final action = _shortcutIdToAction[event.shortcutId];
        if (action != null) onAction(action);
      }
    });

    for (final entry in _bindings.entries) {
      // SMTC 就绪接管物理媒体键期间仅注册 Ctrl+Alt 备用组合键，避免一次按键触发两次控制。
      if (!includePhysicalMediaKeys && entry.key.startsWith('NativeKey')) {
        continue;
      }
      try {
        final shortcut = manager.registerWithOptions(
          hk.ShortcutOptions(
            accelerator: entry.key,
            description: 'BiListen ${entry.value.$2}',
            scope: hk.ShortcutScope.global,
            enabled: true,
          ),
        );
        if (shortcut != null) {
          _registered.add(shortcut);
          _shortcutIdToAction[shortcut.id] = entry.value.$1;
          okLabels.add(entry.value.$2);
        }
      } on Object {
        // 单个快捷键被占用或注册失败时跳过，绝不影响启动与其他快捷键。
      }
    }
    return List<String>.unmodifiable(okLabels);
  }

  void _cleanupRegistered() {
    final id = _listenerId;
    _listenerId = null;
    if (id != null) {
      try {
        hk.ShortcutManager.instance.removeListener(id);
      } on Object {
        // 桌面原生调用异常安全忽略，不影响主流程。
      }
    }

    _shortcutIdToAction.clear();
    final snapshot = List<hk.Shortcut>.of(_registered);
    _registered.clear();
    for (final s in snapshot) {
      // 官方文档要求：先 unregisterWithId 注销系统热键，再 dispose 释放句柄。
      try {
        hk.ShortcutManager.instance.unregisterWithId(s.id);
      } on Object {
        // 桌面原生调用异常安全忽略，不影响主流程。
      }
      try {
        s.dispose();
      } on Object {
        // 桌面原生调用异常安全忽略，不影响主流程。
      }
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _cleanupRegistered();
  }
}
