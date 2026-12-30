import 'dart:async';
import 'dart:io';

import 'package:bilisten/src/desktop/desktop_gateways.dart';
import 'package:bilisten/src/desktop/desktop_models.dart';
import 'package:bilisten/src/desktop/desktop_shell_providers.dart';
import 'package:bilisten/src/desktop/desktop_shell_service.dart';
import 'package:bilisten/src/desktop/desktop_shell_storage.dart';
import 'package:bilisten/src/desktop/desktop_startup.dart';
import 'package:bilisten/src/desktop/smtc/native_smtc_bridge.dart';
import 'package:bilisten/src/desktop/smtc/smtc_controller.dart';
import 'package:bilisten/src/player/playback_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeWindowGateway implements DesktopWindowGateway {
  bool visible = true;
  bool minimized = false;
  bool maximized = false;
  WindowBoundsData boundsValue = const WindowBoundsData(
    x: 120,
    y: 80,
    width: 1200,
    height: 760,
  );

  int showAndFocusCount = 0;
  int hideCount = 0;
  int maximizeCount = 0;
  int requestCloseCount = 0;
  int postNativeCloseCount = 0;
  bool requestCloseResult = true;
  (double, double)? minimumSizeSet;

  final List<DesktopWindowEventListener> _listeners = [];

  @override
  bool get isVisible => visible;

  @override
  bool get isMinimized => minimized;

  @override
  bool get isMaximized => maximized;

  @override
  WindowBoundsData get bounds => boundsValue;

  @override
  void setBounds(WindowBoundsData bounds) {
    boundsValue = bounds;
  }

  @override
  void setMinimumSize(double width, double height) {
    minimumSizeSet = (width, height);
  }

  @override
  void show() => visible = true;

  @override
  void hide() {
    visible = false;
    hideCount++;
  }

  @override
  void focus() {}

  @override
  void maximize() {
    maximized = true;
    maximizeCount++;
  }

  @override
  void minimize() => minimized = true;

  @override
  void restore() {
    minimized = false;
    maximized = false;
  }

  @override
  void showAndFocus() {
    visible = true;
    minimized = false;
    showAndFocusCount++;
  }

  @override
  bool requestClose() {
    requestCloseCount++;
    return requestCloseResult;
  }

  @override
  void postNativeCloseMessage() {
    postNativeCloseCount++;
  }

  @override
  void addListener(DesktopWindowEventListener listener) {
    _listeners.add(listener);
  }

  @override
  void removeListener(DesktopWindowEventListener listener) {
    _listeners.remove(listener);
  }

  @override
  void dispose() {
    _listeners.clear();
  }

  int get listenerCount => _listeners.length;

  void emit(DesktopWindowEvent event) {
    for (final l in List<DesktopWindowEventListener>.of(_listeners)) {
      l(event);
    }
  }
}

class _FakeTrayGateway implements DesktopTrayGateway {
  bool initialized = false;
  bool disposed = false;
  String playPauseLabel = '';
  String tooltip = '';
  final List<String> labelHistory = <String>[];

  void Function()? onActivateWindow;
  void Function()? onTogglePlay;
  void Function()? onNext;
  void Function()? onQuit;
  void Function()? onToggleLyrics;
  void Function()? onToggleLyricsLock;
  String lyricsToggleLabel = '';
  String lyricsLockLabel = '';

  @override
  bool initialize({
    required void Function() onActivateWindow,
    required void Function() onTogglePlay,
    required void Function() onNext,
    required void Function() onQuit,
    void Function()? onToggleLyrics,
    void Function()? onToggleLyricsLock,
  }) {
    this.onToggleLyrics = onToggleLyrics;
    this.onToggleLyricsLock = onToggleLyricsLock;
    initialized = true;
    this.onActivateWindow = onActivateWindow;
    this.onTogglePlay = onTogglePlay;
    this.onNext = onNext;
    this.onQuit = onQuit;
    return true;
  }

  @override
  void setPlayPauseLabel(String label) {
    playPauseLabel = label;
    labelHistory.add(label);
  }

  @override
  void setLyricsMenuLabels({
    required String toggleLabel,
    required String lockLabel,
  }) {
    lyricsToggleLabel = toggleLabel;
    lyricsLockLabel = lockLabel;
  }

  @override
  void setTooltip(String tooltip) {
    this.tooltip = tooltip;
  }

  @override
  void dispose() {
    disposed = true;
  }
}

class _FakeHotkeyGateway implements DesktopHotkeyGateway {
  bool disposed = false;
  int registerCalls = 0;
  bool lastIncludePhysicalMediaKeys = true;
  final List<bool> includePhysicalMediaKeysHistory = <bool>[];
  void Function(DesktopMediaAction action)? onAction;

  @override
  List<String> register({
    required void Function(DesktopMediaAction action) onAction,
    bool includePhysicalMediaKeys = true,
  }) {
    registerCalls++;
    lastIncludePhysicalMediaKeys = includePhysicalMediaKeys;
    includePhysicalMediaKeysHistory.add(includePhysicalMediaKeys);
    this.onAction = onAction;
    return includePhysicalMediaKeys
        ? const <String>['媒体键 播放/暂停', 'Ctrl+Alt+P']
        : const <String>['Ctrl+Alt+P'];
  }

  @override
  void dispose() {
    disposed = true;
  }
}

class _FakePlaybackService implements PlaybackService {
  final StreamController<PlaybackState> _controller =
      StreamController<PlaybackState>.broadcast(sync: true);
  PlaybackState _state = const PlaybackState(status: PlaybackStatus.paused);

  int playPauseCalls = 0;
  int nextCalls = 0;
  int previousCalls = 0;

  void setStatus(PlaybackStatus status) {
    _state = _state.copyWith(status: status);
    _controller.add(_state);
  }

  @override
  Stream<PlaybackState> get stateStream => _controller.stream;

  @override
  PlaybackState get currentState => _state;

  @override
  Future<void> playTrack(
    TrackRef track, {
    List<TrackRef>? queue,
    AudioQuality? quality,
    Duration initialPosition = Duration.zero,
  }) async {}

  @override
  Future<void> playPause() async => playPauseCalls++;

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> next() async => nextCalls++;

  @override
  Future<void> previous() async => previousCalls++;

  @override
  Future<void> seekTo(Duration position) async {}

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> setQuality(AudioQuality quality) async {}

  @override
  Future<void> setLoopMode(LoopMode mode) async {}

  @override
  Future<void> playFromQueue(int index) async {}

  @override
  Future<void> appendToQueue(List<TrackRef> tracks) async {}

  @override
  Future<void> playNextInQueue(TrackRef track) async {}

  @override
  Future<void> removeQueueItem(int index) async {}

  @override
  Future<void> moveQueueItem(int oldIndex, int newIndex) async {}

  @override
  Future<void> clearQueue({bool keepCurrent = true}) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}

DesktopWindowCloseDecision _closeDecision({
  bool cancelable = true,
  bool Function()? onCancelled,
}) {
  return DesktopWindowCloseDecision(
    isCancelable: cancelable,
    onCancel: () => onCancelled?.call(),
  );
}

void main() {
  group('resolveWindowStartupPlacement 窗口启动恢复保护', () {
    const primary = WindowBoundsData(x: 0, y: 0, width: 1920, height: 1040);

    test('首次启动无记忆时不强制改位置且不最大化', () {
      final p = resolveWindowStartupPlacement(
        savedBounds: null,
        savedIsMaximized: false,
        primaryWorkArea: primary,
        isOnAnyMonitor: true,
      );
      expect(p.usedSavedBounds, isFalse);
      expect(p.fellBackToCenter, isFalse);
      expect(p.shouldMaximize, isFalse);
    });

    test('合法记忆坐标保留且最大化状态透传', () {
      const saved = WindowBoundsData(x: 300, y: 150, width: 1366, height: 800);
      final p = resolveWindowStartupPlacement(
        savedBounds: saved,
        savedIsMaximized: true,
        primaryWorkArea: primary,
        isOnAnyMonitor: true,
      );
      expect(p.usedSavedBounds, isTrue);
      expect(p.bounds, saved);
      expect(p.shouldMaximize, isTrue);
    });

    test('尺寸小于最小约束或损坏时回落主屏居中并取消最大化', () {
      final p = resolveWindowStartupPlacement(
        savedBounds: const WindowBoundsData(
          x: 10,
          y: 10,
          width: 200,
          height: 80,
        ),
        savedIsMaximized: true,
        primaryWorkArea: primary,
        isOnAnyMonitor: true,
      );
      expect(p.fellBackToCenter, isTrue);
      expect(p.shouldMaximize, isFalse);
      expect(p.bounds.width, greaterThanOrEqualTo(kDesktopMinWindowWidth));
      expect(p.bounds.x, closeTo((1920 - p.bounds.width) / 2, 0.01));
    });

    test('最小化幽灵坐标 (-32000, -32000) 被识别为非法并回落居中', () {
      final p = resolveWindowStartupPlacement(
        savedBounds: const WindowBoundsData(
          x: -32000,
          y: -32000,
          width: 1280,
          height: 800,
        ),
        savedIsMaximized: true,
        primaryWorkArea: primary,
        isOnAnyMonitor: true,
      );
      expect(p.fellBackToCenter, isTrue);
      expect(p.shouldMaximize, isFalse);
      expect(p.bounds.x, greaterThanOrEqualTo(0));
    });

    test('外接屏拔掉后记忆坐标不在任何显示器上：回落主屏居中且不最大化', () {
      final p = resolveWindowStartupPlacement(
        savedBounds: const WindowBoundsData(
          x: 2600,
          y: 100,
          width: 1280,
          height: 800,
        ),
        savedIsMaximized: true,
        primaryWorkArea: primary,
        isOnAnyMonitor: false,
      );
      expect(p.fellBackToCenter, isTrue);
      expect(p.shouldMaximize, isFalse);
      expect(p.bounds.x, lessThan(1920));
    });

    test('原外接大屏宽度超出当前主屏时收敛宽度不溢出屏幕', () {
      final p = resolveWindowStartupPlacement(
        savedBounds: const WindowBoundsData(
          x: 100,
          y: 100,
          width: 3800,
          height: 2000,
        ),
        savedIsMaximized: false,
        primaryWorkArea: primary,
        isOnAnyMonitor: true,
      );
      expect(p.bounds.width, lessThanOrEqualTo(1920));
      expect(p.bounds.height, lessThanOrEqualTo(1040));
    });
  });

  group('DesktopShellStorage 持久化', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    test('默认开关：点 X 进托盘开启、最小化进托盘关闭', () async {
      final prefs = await DesktopShellStorage().load();
      expect(prefs.closeToTray, isTrue);
      expect(prefs.minimizeToTray, isFalse);
      expect(prefs.isMaximized, isFalse);
      expect(prefs.windowBounds, isNull);
    });

    test('开关与窗口位置 round-trip 读写一致', () async {
      final s1 = DesktopShellStorage();
      await s1.saveCloseToTray(false);
      await s1.saveMinimizeToTray(true);
      await s1.saveWindowPlacement(
        bounds: const WindowBoundsData(x: 50, y: 60, width: 1100, height: 700),
        isMaximized: true,
      );

      final p = await DesktopShellStorage().load();
      expect(p.closeToTray, isFalse);
      expect(p.minimizeToTray, isTrue);
      expect(p.isMaximized, isTrue);
      expect(
        p.windowBounds,
        const WindowBoundsData(x: 50, y: 60, width: 1100, height: 700),
      );
    });

    test('损坏 JSON 安全回退为 null 不抛异常', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        DesktopShellStorage.keyWindowBounds: '{broken json!!!',
      });
      final p = await DesktopShellStorage().load();
      expect(p.windowBounds, isNull);
    });

    test('bounds 为 null 时不覆盖已保存的正常尺寸', () async {
      final s = DesktopShellStorage();
      const b = WindowBoundsData(x: 100, y: 100, width: 1200, height: 800);
      await s.saveWindowPlacement(bounds: b, isMaximized: false);
      await s.saveWindowPlacement(bounds: null, isMaximized: true);
      final loaded = await s.load();
      expect(loaded.windowBounds, b);
      expect(loaded.isMaximized, isTrue);
    });
  });

  group('DesktopShellService 桌面行为与生命周期', () {
    late _FakeWindowGateway win;
    late _FakeTrayGateway tray;
    late _FakeHotkeyGateway hotkeys;
    late _FakePlaybackService playback;

    DesktopShellService makeService() {
      return DesktopShellService(
        windowGateway: win,
        trayGateway: tray,
        hotkeyGateway: hotkeys,
        playback: playback,
        storage: DesktopShellStorage(),
        debounceDuration: const Duration(milliseconds: 300),
        quitFallbackDelay: const Duration(seconds: 2),
      );
    }

    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      win = _FakeWindowGateway();
      tray = _FakeTrayGateway();
      hotkeys = _FakeHotkeyGateway();
      playback = _FakePlaybackService();
      DesktopStartupHandoff.resetForTest();
    });

    testWidgets('启动即挂载监听、初始化托盘、注册热键且 start 幂等', (tester) async {
      final service = makeService();
      await service.start();

      expect(win.listenerCount, 1);
      expect(tray.initialized, isTrue);
      expect(tray.tooltip, 'BiListen');
      expect(tray.playPauseLabel, '播放');
      expect(hotkeys.registerCalls, 1);

      await service.start();
      expect(win.listenerCount, 1);
      expect(hotkeys.registerCalls, 1);
      expect(service.registeredHotkeys, isNotEmpty);

      await service.dispose();
      await tester.pump();
    });

    testWidgets('startMaximized 延迟执行 maximize；dispose 取消尚未执行的最大化', (
      tester,
    ) async {
      final s1 = makeService();
      final f1 = s1.start(startMaximized: true);
      await tester.pump();
      await f1;
      expect(win.maximizeCount, 0);
      await tester.pump(const Duration(milliseconds: 250));
      expect(win.maximizeCount, 1);
      await serviceDispose(s1);

      final win2 = _FakeWindowGateway();
      win = win2;
      final s2 = makeService();
      final f2 = s2.start(startMaximized: true);
      await tester.pump();
      await f2;
      await s2.dispose();
      await tester.pump(const Duration(milliseconds: 250));
      expect(win2.maximizeCount, 0);
    });

    testWidgets('播放状态驱动托盘文案；热键与托盘回调正确分发且切走状态后仍正常', (tester) async {
      playback.setStatus(PlaybackStatus.playing);
      final service = makeService();
      await service.start();

      expect(tray.playPauseLabel, '暂停');
      final labelsBefore = tray.labelHistory.length;
      playback.setStatus(PlaybackStatus.playing);
      expect(tray.labelHistory.length, labelsBefore);

      playback.setStatus(PlaybackStatus.paused);
      expect(tray.playPauseLabel, '播放');

      hotkeys.onAction!(DesktopMediaAction.togglePlay);
      hotkeys.onAction!(DesktopMediaAction.next);
      hotkeys.onAction!(DesktopMediaAction.previous);
      expect(playback.playPauseCalls, 1);
      expect(playback.nextCalls, 1);
      expect(playback.previousCalls, 1);

      tray.onTogglePlay!();
      tray.onNext!();
      expect(playback.playPauseCalls, 2);
      expect(playback.nextCalls, 2);

      win.visible = false;
      tray.onActivateWindow!();
      expect(win.visible, isTrue);
      expect(win.showAndFocusCount, 1);

      await service.dispose();
      await tester.pump();
    });

    testWidgets('默认点 X 同步拦截关闭并隐藏到托盘，不同步触发 requestClose', (tester) async {
      final service = makeService();
      await service.start();

      var cancelled = false;
      final decision = _closeDecision(onCancelled: () => cancelled = true);
      win.emit(DesktopWindowCloseRequestedEvent(decision));

      // 必须在同步回调栈内立即 cancel（未跑 microtask 前就已经 cancel）。
      expect(decision.isCancelled, isTrue);
      expect(cancelled, isTrue);
      expect(win.visible, isFalse);
      expect(win.hideCount, 1);
      expect(win.requestCloseCount, 0);

      await tester.pump();
      await service.dispose();
      await tester.pump();
    });

    testWidgets('点 X 进托盘后通过托盘回调恢复主窗口', (tester) async {
      final service = makeService();
      await service.start();

      win.emit(DesktopWindowCloseRequestedEvent(_closeDecision()));
      expect(win.visible, isFalse);

      tray.onActivateWindow!();
      expect(win.visible, isTrue);
      expect(win.showAndFocusCount, 1);

      await service.dispose();
      await tester.pump();
    });

    testWidgets('最小化开关默认普通最小化；开启后缩进托盘且绝不采 -32000 幽灵坐标', (tester) async {
      final service = makeService();
      await service.start();

      win.minimized = true;
      win.boundsValue = const WindowBoundsData(
        x: -32000,
        y: -32000,
        width: 160,
        height: 28,
      );
      win.emit(const DesktopWindowMinimizedEvent());
      expect(win.hideCount, 0);

      await service.setMinimizeToTray(true);
      expect(service.prefs.minimizeToTray, isTrue);

      win.emit(const DesktopWindowMinimizedEvent());
      expect(win.hideCount, 1);

      await tester.pump(const Duration(milliseconds: 400));
      final saved = await DesktopShellStorage().load();
      expect(saved.windowBounds, isNull);

      await service.dispose();
      await tester.pump();
    });

    testWidgets('几何变化去抖合并写盘；最大化不污染还原 bounds，还原后保持正常尺寸', (tester) async {
      final service = makeService();
      await service.start();

      const normal = WindowBoundsData(x: 200, y: 120, width: 1280, height: 820);
      win.boundsValue = normal;
      for (var i = 0; i < 6; i++) {
        win.emit(const DesktopWindowGeometryChangedEvent());
        await tester.pump(const Duration(milliseconds: 50));
      }

      win.maximized = true;
      win.boundsValue = const WindowBoundsData(
        x: 0,
        y: 0,
        width: 1920,
        height: 1040,
      );
      win.emit(const DesktopWindowMaximizedEvent());
      await tester.pump(const Duration(milliseconds: 350));

      var saved = await DesktopShellStorage().load();
      expect(saved.isMaximized, isTrue);
      expect(saved.windowBounds, normal);

      win.maximized = false;
      win.boundsValue = normal;
      win.emit(const DesktopWindowRestoredEvent());
      await tester.pump(const Duration(milliseconds: 350));

      saved = await DesktopShellStorage().load();
      expect(saved.isMaximized, isFalse);
      expect(saved.windowBounds, normal);

      await service.dispose();
      await tester.pump();
    });

    testWidgets('修改 closeToTray=false 后点 X 不再拦截，并主动清理托盘与热键', (tester) async {
      final service = makeService();
      await service.start();

      await service.setCloseToTray(false);
      final decision = _closeDecision();
      win.emit(DesktopWindowCloseRequestedEvent(decision));
      expect(decision.isCancelled, isFalse);
      expect(win.visible, isTrue);
      expect(tray.disposed, isTrue);
      expect(hotkeys.disposed, isTrue);

      final saved = await DesktopShellStorage().load();
      expect(saved.closeToTray, isFalse);

      await service.dispose();
      await tester.pump();
    });

    testWidgets('不可取消关闭（关机/外部 WM_CLOSE）自动清理托盘与热键防幽灵图标', (tester) async {
      final service = makeService();
      await service.start();

      final decision = _closeDecision(cancelable: false);
      win.emit(DesktopWindowCloseRequestedEvent(decision));
      expect(decision.isCancelled, isFalse);
      expect(tray.disposed, isTrue);
      expect(hotkeys.disposed, isTrue);

      await service.dispose();
      await tester.pump();
    });

    testWidgets('托盘退出：清理资源、放行随后的关闭事件、走 requestClose 且幂等', (tester) async {
      final service = makeService();
      await service.start();

      tray.onQuit!();
      await tester.pump();

      expect(service.isQuitting, isTrue);
      expect(tray.disposed, isTrue);
      expect(hotkeys.disposed, isTrue);
      expect(win.requestCloseCount, 1);
      expect(win.postNativeCloseCount, 0);

      final closingEvent = _closeDecision();
      win.emit(DesktopWindowCloseRequestedEvent(closingEvent));
      expect(closingEvent.isCancelled, isFalse);

      await service.quitApplication();
      expect(win.requestCloseCount, 1);

      win.emit(const DesktopWindowClosedEvent());
      await tester.pump(const Duration(seconds: 5));
      expect(win.postNativeCloseCount, 0);

      await service.dispose();
      await tester.pump();
    });

    testWidgets(
      'requestClose 返回 false 立即 WM_CLOSE；返回 true 但超时未关也 WM_CLOSE 兜底',
      (tester) async {
        win.requestCloseResult = false;
        final s1 = makeService();
        await s1.start();
        await s1.quitApplication();
        expect(win.postNativeCloseCount, 1);
        await s1.dispose();
        await tester.pump();

        win = _FakeWindowGateway();
        final s2 = makeService();
        await s2.start();
        await s2.quitApplication();
        expect(win.postNativeCloseCount, 0);
        await tester.pump(const Duration(seconds: 2, milliseconds: 100));
        expect(win.postNativeCloseCount, 1);
        await s2.dispose();
        await tester.pump();
      },
    );

    testWidgets('dispose 幂等并移除窗口监听器，释放后不再响应事件', (tester) async {
      final service = makeService();
      await service.start();
      expect(win.listenerCount, 1);

      await service.dispose();
      expect(win.listenerCount, 0);
      expect(tray.disposed, isTrue);
      expect(hotkeys.disposed, isTrue);

      await service.dispose();
      await tester.pump();
    });
  });

  group('DesktopShell Riverpod 装配与隔离', () {
    test('FLUTTER_TEST 下 desktopShellServiceProvider 为 null，绝不触碰原生网关', () {
      expect(Platform.environment['FLUTTER_TEST'], 'true');
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(desktopShellServiceProvider), isNull);
      container.read(desktopShellKeepAliveProvider);
    });

    test('设置页 controller 在无原生壳环境下正确持久化开关并更新状态', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final initial = container.read(desktopBehaviorPrefsProvider);
      expect(initial.closeToTray, isTrue);
      expect(initial.minimizeToTray, isFalse);

      await container
          .read(desktopBehaviorPrefsProvider.notifier)
          .setMinimizeToTray(true);
      await container
          .read(desktopBehaviorPrefsProvider.notifier)
          .setCloseToTray(false);

      expect(
        container.read(desktopBehaviorPrefsProvider).minimizeToTray,
        isTrue,
      );
      expect(container.read(desktopBehaviorPrefsProvider).closeToTray, isFalse);

      final stored = await DesktopShellStorage().load();
      expect(stored.minimizeToTray, isTrue);
      expect(stored.closeToTray, isFalse);
    });

    test('DesktopStartupHandoff 单次消费防重复最大化', () {
      DesktopStartupHandoff.resetForTest();
      DesktopStartupHandoff.record(true);
      expect(DesktopStartupHandoff.consumeStartMaximized(), isTrue);
      expect(DesktopStartupHandoff.consumeStartMaximized(), isFalse);
    });
  });

  group('SMTC 热键描述 provider 自动刷新回归', () {
    test(
      'SMTC 接管与释放物理媒体键时，desktopHotkeysDescriptionProvider 实时重读已注册热键',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        DesktopStartupHandoff.resetForTest();
        final playback = _FakePlaybackService();
        final smtcBridge = NativeSmtcBridge.forTesting(
          onStart: (_) => 1,
          onSetEnabled: (_) => 1,
          onStop: () {},
          onPollEvents: () => const [],
        );
        final smtc = SmtcController(
          playback: playback,
          bridge: smtcBridge,
          hwndProvider: () => 1234,
        );
        final service = DesktopShellService(
          windowGateway: _FakeWindowGateway(),
          trayGateway: _FakeTrayGateway(),
          hotkeyGateway: _FakeHotkeyGateway(),
          playback: playback,
          storage: DesktopShellStorage(),
          smtcController: smtc,
        );
        final container = ProviderContainer(
          overrides: [desktopShellServiceProvider.overrideWithValue(service)],
        );
        addTearDown(() async {
          container.dispose();
          await service.dispose();
        });

        await service.start();

        final initial = container.read(desktopHotkeysDescriptionProvider);
        expect(initial, contains('媒体键 播放/暂停'));

        // SMTC 初始化就绪接管物理媒体键 → 热键收缩为仅保留 Ctrl+Alt 备用键，说明文案同步刷新
        smtc.onSmtcActiveChanged?.call(true);
        final afterSmtcOn = container.read(desktopHotkeysDescriptionProvider);
        expect(afterSmtcOn, isNot(contains('媒体键 播放/暂停')));
        expect(afterSmtcOn, contains('Ctrl+Alt+P'));

        // SMTC 关闭 → 恢复物理媒体键热键，说明文案同步恢复
        smtc.onSmtcActiveChanged?.call(false);
        final afterSmtcOff = container.read(desktopHotkeysDescriptionProvider);
        expect(afterSmtcOff, contains('媒体键 播放/暂停'));
      },
    );
  });
}

Future<void> serviceDispose(DesktopShellService s) => s.dispose();
