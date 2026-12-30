import 'dart:async';

import '../player/playback_service.dart';
import 'desktop_gateways.dart';
import 'desktop_models.dart';
import 'desktop_shell_storage.dart';
import 'lyrics/desktop_lyrics_controller.dart';
import 'smtc/smtc_controller.dart';

/// Windows 桌面壳核心协调器（纯 Dart 策略，不直接 import 原生插件或 FFI）。
///
/// 负责把「窗口 / 托盘 / 全局热键」三个原生网关与「播放服务」连接起来，
/// 并处理：
/// - 关闭按钮最小化到托盘（默认开启）与托盘「退出 BiListen」真正退出；
/// - 最小化按钮默认普通最小化（进任务栏），可选开关开启后缩进托盘；
/// - 窗口位置与尺寸去抖记忆、最大化状态记忆与还原后正常尺寸恢复、最小化 -32000 坐标免疫；
/// - 全局媒体键与备用组合键控制播放，托盘菜单播放/暂停文案实时同步；
/// - 退出前主动注销全局热键并移除托盘图标，避免系统任务栏残留幽灵图标与孤儿热键。
class DesktopShellService {
  DesktopShellService({
    required this.windowGateway,
    required this.trayGateway,
    required this.hotkeyGateway,
    required this.playback,
    DesktopShellStorage? storage,
    this.debounceDuration = const Duration(milliseconds: 500),
    this.quitFallbackDelay = const Duration(seconds: 3),
    this.smtcController,
    this.lyricsController,
  }) : storage = storage ?? DesktopShellStorage() {
    smtcController?.onSmtcActiveChanged = _handleSmtcActiveChanged;
    lyricsController?.onNativeToggleRequested = (enabled, locked) {
      unawaited(setLyricsEnabled(enabled));
      if (enabled) unawaited(setLyricsLocked(locked));
    };
    lyricsController?.onPlacementChanged = (x, y, fontScale) {
      unawaited(this.storage.saveLyricsPlacement(x, y, fontScale));
    };
  }

  final DesktopWindowGateway windowGateway;
  final DesktopTrayGateway trayGateway;
  final DesktopHotkeyGateway hotkeyGateway;
  final PlaybackService playback;
  final DesktopShellStorage storage;

  /// 窗口移动/缩放去抖落盘间隔（PRD 建议去抖合并，避免拖动期间高频写 prefs）。
  final Duration debounceDuration;

  /// 请求退出后若窗口未销毁的兜底重试延迟（兜底也走 WM_CLOSE，绝不粗暴 kill）。
  final Duration quitFallbackDelay;

  /// 阶段 9B：SMTC 协调器（可选注入；未注入时保持纯物理媒体键 + Ctrl+Alt 模式，原行为不变）。
  final SmtcController? smtcController;

  /// 二期 9C：Windows 桌面悬浮歌词控制器（可选注入；未注入时桌面歌词开关安全 no-op）。
  final DesktopLyricsController? lyricsController;

  final StreamController<DesktopShellPrefs> _prefsController =
      StreamController<DesktopShellPrefs>.broadcast(sync: true);
  final StreamController<void> _hotkeysRevisionController =
      StreamController<void>.broadcast(sync: true);

  Stream<DesktopShellPrefs> get prefsStream => _prefsController.stream;

  /// 全局热键按策略重注册（例如 SMTC 就绪接管物理媒体键、关闭后恢复）时发出通知。
  Stream<void> get hotkeysRevisionStream => _hotkeysRevisionController.stream;
  DesktopShellPrefs get prefs => _prefs;

  DesktopShellPrefs _prefs = const DesktopShellPrefs();
  List<String> _registeredHotkeys = const <String>[];
  List<String> get registeredHotkeys => _registeredHotkeys;

  bool get isTrayAvailable => _trayAvailable;
  bool get isQuitting => _isQuitting;

  bool _trayAvailable = false;
  bool _started = false;
  bool _disposed = false;
  bool _isQuitting = false;
  bool _windowClosed = false;
  bool _resourcesCleaned = false;
  bool _smtcActive = false;

  /// 当前 SMTC 是否已就绪并正在接管键盘物理媒体键。
  bool get isSmtcActive => _smtcActive;

  Timer? _boundsDebounce;
  Timer? _maximizeStartTimer;
  Timer? _quitFallbackTimer;
  StreamSubscription<PlaybackState>? _playbackSub;

  WindowBoundsData? _lastNormalBounds;

  /// 启动桌面壳（幂等，重复调用只生效一次）。
  ///
  /// 注意：窗口事件监听在第一行同步订阅（不等异步 load prefs），确保应用刚启动
  /// 点击关闭按钮也能立即被拦截到托盘（初始内存默认值即为 `closeToTray=true`）。
  Future<void> start({
    bool startMaximized = false,
    Duration initialMaximizeDelay = const Duration(milliseconds: 200),
  }) async {
    if (_started || _disposed) return;
    _started = true;

    windowGateway.addListener(_handleWindowEvent);

    // 播放状态流驱动托盘「播放 / 暂停」菜单文案。
    _trayAvailable = _safeInitTray();
    _refreshTrayPlayPauseLabel();
    _playbackSub = playback.stateStream.listen(
      (_) => _refreshTrayPlayPauseLabel(),
      onError: (Object _) {},
    );

    // 全局媒体键与备用组合键注册（占用失败由网关内部跳过，这里再兜底一层）。
    _registerHotkeysByPolicy();

    // 异步读取持久化的开关与 bounds（不影响上面的即时交互保护）。
    final loaded = await storage.load();
    if (_disposed) return;
    _prefs = loaded;
    if (!_prefsController.isClosed) _prefsController.add(_prefs);
    _lastNormalBounds = loaded.windowBounds;

    // SMTC 按持久化开关启动（默认开启；未收到原生 initResult 成功前绝不改动物理媒体键热键）。
    try {
      smtcController?.start(enabled: _prefs.smtcEnabled);
    } on Object {
      // SMTC 启动异常不影响桌面壳与热键运行。
    }

    // 二期 9C：按持久化开关恢复桌面悬浮歌词（默认关闭；开启且上次锁定时会恢复穿透态，
    // 用户可随时从设置页、播放页或托盘右键菜单解锁）。
    try {
      lyricsController?.initialize(
        initialEnabled: _prefs.lyricsEnabled,
        initialLocked: _prefs.lyricsLocked,
        x: storage.lyricsX,
        y: storage.lyricsY,
        fontScale: storage.lyricsFontScale,
      );
      if (_prefs.lyricsEnabled &&
          lyricsController != null &&
          !lyricsController!.enabled) {
        _prefs = _prefs.copyWith(lyricsEnabled: false);
      }
    } on Object {
      // 桌面歌词恢复失败不影响桌面壳其它功能。
    }
    _refreshTrayLyricsLabels();

    // 上次退出为最大化时：等首帧渲染并 Show() 完成后再执行最大化，避免窗口未显示时黑闪。
    if (startMaximized) {
      _maximizeStartTimer = Timer(initialMaximizeDelay, () {
        _maximizeStartTimer = null;
        if (_disposed || _isQuitting) return;
        windowGateway.maximize();
      });
    }
  }

  bool _safeInitTray() {
    try {
      final ok = trayGateway.initialize(
        onActivateWindow: showMainWindow,
        onTogglePlay: () => _safeInvoke(playback.playPause),
        onNext: () => _safeInvoke(playback.next),
        onQuit: () {
          unawaited(quitApplication());
        },
        onToggleLyrics: () {
          unawaited(setLyricsEnabled(!_prefs.lyricsEnabled));
        },
        onToggleLyricsLock: () {
          unawaited(toggleLyricsLockFromTray());
        },
      );
      if (ok) {
        trayGateway.setTooltip('BiListen');
        _refreshTrayLyricsLabels();
      }
      return ok;
    } on Object {
      // 托盘初始化失败时窗口关闭逻辑继续按内存开关兜底运行。
      return false;
    }
  }

  void _refreshTrayLyricsLabels() {
    if (!_trayAvailable || _disposed) return;
    final toggleLabel = _prefs.lyricsEnabled ? '关闭桌面歌词' : '开启桌面歌词';
    final lockLabel = _prefs.lyricsLocked ? '解锁桌面歌词（鼠标穿透中）' : '锁定桌面歌词';
    try {
      trayGateway.setLyricsMenuLabels(
        toggleLabel: toggleLabel,
        lockLabel: lockLabel,
      );
    } on Object {
      // 桌面原生调用异常安全忽略。
    }
  }

  /// 托盘点击「锁定/解锁桌面歌词」：未开启时先开启再切换锁定，保证用户点击必有可见反馈。
  Future<void> toggleLyricsLockFromTray() async {
    if (!_prefs.lyricsEnabled) {
      await setLyricsEnabled(true);
      await setLyricsLocked(true);
      return;
    }
    await setLyricsLocked(!_prefs.lyricsLocked);
  }

  String? _lastTrayPlayLabel;

  void _refreshTrayPlayPauseLabel() {
    if (!_trayAvailable || _disposed || _resourcesCleaned) return;
    final isPlaying = playback.currentState.status == PlaybackStatus.playing;
    final label = isPlaying ? '暂停' : '播放';
    // 播放进度流每秒高频发射，仅在「播放/暂停」状态真正变化时写原生菜单文本。
    if (_lastTrayPlayLabel == label) return;
    _lastTrayPlayLabel = label;
    try {
      trayGateway.setPlayPauseLabel(label);
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
  }

  void _handleWindowEvent(DesktopWindowEvent event) {
    if (_disposed) return;

    switch (event) {
      case DesktopWindowCloseRequestedEvent(:final decision):
        // 第一优先级同步判断，绝不在 cancel 之前 await。
        // 不可取消请求（系统关机、外部直接 WM_CLOSE）绝不能 cancel 或 hide 截留，
        // 否则窗口已被系统销毁但进程/托盘走偏，留下幽灵托盘图标！
        if (!decision.isCancelable || _isQuitting) {
          _cleanupResourcesBeforeExit();
          unawaited(_persistWindowStateNow());
          return;
        }
        if (_prefs.closeToTray) {
          decision.cancel();
          // 取消关闭后立即隐藏到托盘，bounds 落盘异步在后台进行，窗口消失零延迟。
          windowGateway.hide();
          unawaited(_persistWindowStateNow());
          return;
        }
        // closeToTray == false：用户选择点 X 直接退出（不取消原生关闭）。
        // 主动清理托盘图标与热键，保证直接点 X 退出也不留幽灵托盘图标。
        _cleanupResourcesBeforeExit();
        unawaited(_persistWindowStateNow());

      case DesktopWindowGeometryChangedEvent():
        if (_isQuitting) return;
        // 内存缓存立即采集正常 bounds（防止「刚拖完尺寸立刻点最大化」在去抖窗口内丢失正常尺寸），
        // 磁盘落盘仍走 500ms 去抖合并。
        _captureNormalBoundsNow();
        _scheduleBoundsPersist();

      case DesktopWindowMaximizedEvent():
        if (_isQuitting) return;
        _scheduleBoundsPersist();

      case DesktopWindowRestoredEvent():
        if (_isQuitting) return;
        _scheduleBoundsPersist();

      case DesktopWindowMinimizedEvent():
        // 用户开启「最小化到托盘」时才把最小化转为缩进托盘；默认关闭即普通最小化到任务栏。
        // 注意：最小化后原生 bounds 会变成 (-32000, -32000)，绝不在这里采样 bounds。
        if (!_prefs.minimizeToTray || _isQuitting) return;
        windowGateway.hide();

      case DesktopWindowClosedEvent():
        _windowClosed = true;
        _boundsDebounce?.cancel();
        _boundsDebounce = null;
    }
  }

  void _captureNormalBoundsNow() {
    if (windowGateway.isMinimized || windowGateway.isMaximized) return;
    final b = windowGateway.bounds;
    if (b.hasValidGeometry(
      minWidth: DesktopShellStorage.minWindowWidth,
      minHeight: DesktopShellStorage.minWindowHeight,
    )) {
      _lastNormalBounds = b;
    }
  }

  void _scheduleBoundsPersist() {
    _boundsDebounce?.cancel();
    _boundsDebounce = Timer(debounceDuration, () {
      _boundsDebounce = null;
      unawaited(_persistWindowStateNow());
    });
  }

  /// 将当前窗口几何状态持久化。
  ///
  /// 最大化 / 最小化状态下不覆盖 [_lastNormalBounds]（最大化时的 bounds 是全屏尺寸、
  /// 最小化时的 bounds 是 -32000 虚拟坐标，都不能作为「还原后的正常尺寸」保存）。
  Future<void> _persistWindowStateNow() async {
    if (_disposed) return;
    final minimized = windowGateway.isMinimized;
    final maximized = windowGateway.isMaximized;

    if (!minimized && !maximized) {
      final b = windowGateway.bounds;
      if (b.hasValidGeometry(
        minWidth: DesktopShellStorage.minWindowWidth,
        minHeight: DesktopShellStorage.minWindowHeight,
      )) {
        _lastNormalBounds = b;
      }
    }

    try {
      await storage.saveWindowPlacement(
        bounds: _lastNormalBounds,
        isMaximized: !minimized && maximized,
      );
    } on Object {
      // 持久化失败不抛异常。
    }
  }

  void _handleMediaAction(DesktopMediaAction action) {
    if (_disposed || _isQuitting) return;
    switch (action) {
      case DesktopMediaAction.togglePlay:
        _safeInvoke(playback.playPause);
      case DesktopMediaAction.next:
        _safeInvoke(playback.next);
      case DesktopMediaAction.previous:
        _safeInvoke(playback.previous);
    }
  }

  Future<void> _safeInvoke(Future<void> Function() action) async {
    try {
      await action();
    } on Object {
      // 播放服务的异常通过其状态流呈现，快捷键/托盘回调本身不向外抛出未捕获异常。
    }
  }

  /// 显示并激活主窗口（托盘单击、双击或右键「显示主窗口」调用，幂等）。
  void showMainWindow() {
    if (_disposed || _isQuitting) return;
    try {
      windowGateway.showAndFocus();
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
  }

  Future<void> setCloseToTray(bool value) async {
    if (_disposed) return;
    _prefs = _prefs.copyWith(closeToTray: value);
    if (!_prefsController.isClosed) _prefsController.add(_prefs);
    await storage.saveCloseToTray(value);
  }

  Future<void> setMinimizeToTray(bool value) async {
    if (_disposed) return;
    _prefs = _prefs.copyWith(minimizeToTray: value);
    if (!_prefsController.isClosed) _prefsController.add(_prefs);
    await storage.saveMinimizeToTray(value);
  }

  /// 开关 Windows 桌面悬浮歌词（持久化；开启失败如 DLL 缺失自动回滚开关状态）。
  Future<void> setLyricsEnabled(bool value) async {
    if (_disposed) return;
    _prefs = _prefs.copyWith(lyricsEnabled: value);
    try {
      lyricsController?.setEnabled(value);
    } on Object {
      // 桌面歌词原生调用异常安全忽略。
    }
    if (value && lyricsController != null && !lyricsController!.enabled) {
      _prefs = _prefs.copyWith(lyricsEnabled: false);
    }
    if (!_prefsController.isClosed) _prefsController.add(_prefs);
    _refreshTrayLyricsLabels();
    await storage.saveLyricsEnabled(_prefs.lyricsEnabled);
  }

  /// 设置桌面悬浮歌词锁定鼠标穿透状态（持久化并立即对悬浮窗生效）。
  Future<void> setLyricsLocked(bool value) async {
    if (_disposed) return;
    _prefs = _prefs.copyWith(lyricsLocked: value);
    try {
      lyricsController?.setLocked(value);
    } on Object {
      // 忽略异常。
    }
    if (!_prefsController.isClosed) _prefsController.add(_prefs);
    _refreshTrayLyricsLabels();
    await storage.saveLyricsLocked(value);
  }

  /// 开关 Windows SMTC 系统媒体面板（持久化；关闭时立即恢复全量媒体键热键）。
  Future<void> setSmtcEnabled(bool value) async {
    if (_disposed) return;
    _prefs = _prefs.copyWith(smtcEnabled: value);
    if (!_prefsController.isClosed) _prefsController.add(_prefs);
    try {
      smtcController?.setEnabled(value);
    } on Object {
      // SMTC 开关异常不影响桌面壳与热键运行。
    }
    if (!value && _smtcActive) {
      // 兜底：SmtcController 正常已通过回调重置 _smtcActive；此处防御回调遗漏。
      _smtcActive = false;
      _registerHotkeysByPolicy();
    }
    await storage.saveSmtcEnabled(value);
  }

  void _registerHotkeysByPolicy() {
    if (_disposed || _isQuitting || _resourcesCleaned) return;
    try {
      _registeredHotkeys = hotkeyGateway.register(
        onAction: _handleMediaAction,
        includePhysicalMediaKeys: !_smtcActive,
      );
    } on Object {
      _registeredHotkeys = const <String>[];
    }
    if (!_hotkeysRevisionController.isClosed) {
      _hotkeysRevisionController.add(null);
    }
  }

  /// SMTC 就绪状态变化回调：就绪时热键仅保留 Ctrl+Alt 备用组合；关闭/失败时恢复物理媒体键。
  void _handleSmtcActiveChanged(bool active) {
    if (_disposed || _isQuitting || _resourcesCleaned) return;
    if (_smtcActive == active) return;
    _smtcActive = active;
    _registerHotkeysByPolicy();
  }

  /// 托盘「退出 BiListen」入口：保存窗口位置 → 清理热键与托盘图标 → 请求原生关闭窗口退出进程。
  ///
  /// 不会调用 `exit(0)` 或 kill 进程，确保 SQLite 落盘与 libmpv 资源随 Flutter runner 正常释放。
  Future<void> quitApplication() async {
    if (_isQuitting || _disposed) return;
    _isQuitting = true;
    _boundsDebounce?.cancel();
    _boundsDebounce = null;
    _maximizeStartTimer?.cancel();
    _maximizeStartTimer = null;

    // 带超时保护地尽力保存最后一次窗口状态，避免存储异常卡死退出。
    try {
      await _persistWindowStateNow().timeout(
        const Duration(milliseconds: 800),
        onTimeout: () {},
      );
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }

    _cleanupResourcesBeforeExit();

    final submitted = windowGateway.requestClose();
    if (!submitted) {
      windowGateway.postNativeCloseMessage();
    }

    _quitFallbackTimer?.cancel();
    _quitFallbackTimer = Timer(quitFallbackDelay, () {
      _quitFallbackTimer = null;
      if (_disposed || _windowClosed) return;
      // 极端情况下可取消请求超时未决：补发一次绕过钩子的 WM_CLOSE 让宿主正常退出。
      windowGateway.postNativeCloseMessage();
    });
  }

  /// 退出前清理托盘图标、全局热键与播放状态流订阅（幂等）。
  ///
  /// 注意：这里**不移除窗口事件监听器**，以便 `quitApplication` 触发的
  /// `WindowCloseRequestedEvent` 能由 [_handleWindowEvent] 看到 `_isQuitting == true` 并放行关闭。
  void _cleanupResourcesBeforeExit() {
    if (_resourcesCleaned) return;
    _resourcesCleaned = true;
    _smtcActive = false;
    unawaited(_playbackSub?.cancel());
    _playbackSub = null;
    try {
      smtcController?.dispose();
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
    try {
      lyricsController?.dispose();
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
    try {
      hotkeyGateway.dispose();
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
    try {
      trayGateway.dispose();
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
  }

  /// 释放桌面壳资源（容器销毁 / 测试结束时调用；不会关闭用户主窗口）。
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _smtcActive = false;
    _boundsDebounce?.cancel();
    _boundsDebounce = null;
    _maximizeStartTimer?.cancel();
    _maximizeStartTimer = null;
    _quitFallbackTimer?.cancel();
    _quitFallbackTimer = null;

    unawaited(_playbackSub?.cancel());
    _playbackSub = null;

    try {
      smtcController?.dispose();
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
    try {
      lyricsController?.dispose();
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
    try {
      hotkeyGateway.dispose();
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
    try {
      trayGateway.dispose();
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }
    try {
      windowGateway.removeListener(_handleWindowEvent);
      windowGateway.dispose();
    } on Object {
      // 桌面原生调用异常安全忽略，不影响主流程。
    }

    if (!_prefsController.isClosed) {
      await _prefsController.close();
    }
    if (!_hotkeysRevisionController.isClosed) {
      await _hotkeysRevisionController.close();
    }
  }
}
