import 'dart:io';

import 'package:bilisten/src/desktop/desktop_gateways.dart';
import 'package:bilisten/src/desktop/desktop_models.dart';
import 'package:bilisten/src/desktop/desktop_shell_service.dart';
import 'package:bilisten/src/desktop/desktop_shell_storage.dart';
import 'package:bilisten/src/desktop/desktop_startup.dart';
import 'package:bilisten/src/desktop/smtc/smtc_bridge.dart';
import 'package:bilisten/src/desktop/smtc/smtc_controller.dart';
import 'package:bilisten/src/features/settings/settings_page.dart';
import 'package:bilisten/src/player/playback_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemHotkeyGateway implements DesktopHotkeyGateway {
  int registerCalls = 0;
  int disposeCalls = 0;
  bool disposed = false;
  final List<bool> includePhysicalHistory = <bool>[];

  @override
  List<String> register({
    required void Function(DesktopMediaAction action) onAction,
    bool includePhysicalMediaKeys = true,
  }) {
    registerCalls++;
    includePhysicalHistory.add(includePhysicalMediaKeys);
    return includePhysicalMediaKeys
        ? const ['媒体键 播放/暂停', 'Ctrl+Alt+P']
        : const ['Ctrl+Alt+P'];
  }

  @override
  void dispose() {
    disposed = true;
    disposeCalls++;
  }
}

class _MemTrayGateway implements DesktopTrayGateway {
  @override
  bool initialize({
    required void Function() onActivateWindow,
    required void Function() onTogglePlay,
    required void Function() onNext,
    required void Function() onQuit,
    void Function()? onToggleLyrics,
    void Function()? onToggleLyricsLock,
  }) => true;

  @override
  void setPlayPauseLabel(String label) {}

  @override
  void setLyricsMenuLabels({
    required String toggleLabel,
    required String lockLabel,
  }) {}

  @override
  void setTooltip(String tooltip) {}

  @override
  void dispose() {}
}

class _MemWindowGateway implements DesktopWindowGateway {
  bool closed = false;

  @override
  bool get isVisible => true;

  @override
  bool get isMinimized => false;

  @override
  bool get isMaximized => false;

  @override
  WindowBoundsData get bounds =>
      const WindowBoundsData(x: 100, y: 100, width: 1280, height: 800);

  @override
  void setBounds(WindowBoundsData bounds) {}

  @override
  void setMinimumSize(double width, double height) {}

  @override
  void show() {}

  @override
  void hide() {}

  @override
  void focus() {}

  @override
  void maximize() {}

  @override
  void minimize() {}

  @override
  void restore() {}

  @override
  void showAndFocus() {}

  @override
  bool requestClose() {
    closed = true;
    return true;
  }

  @override
  void postNativeCloseMessage() {
    closed = true;
  }

  @override
  void addListener(DesktopWindowEventListener listener) {}

  @override
  void removeListener(DesktopWindowEventListener listener) {}

  @override
  void dispose() {}
}

class _MemSmtcBridge implements SmtcBridge {
  int startCalls = 0;
  int stopCalls = 0;
  final List<SmtcEvent> events = <SmtcEvent>[];

  @override
  bool start(int hwnd) {
    startCalls++;
    return true;
  }

  @override
  void setEnabled(bool enabled) {}

  @override
  void setMetadata({
    required String title,
    required String artist,
    String? coverUrl,
    String? coverPath,
    required int durationMs,
    required bool canNext,
    required bool canPrevious,
  }) {}

  @override
  void setPlayback({
    required int statusCode,
    required int positionMs,
    required int durationMs,
  }) {}

  @override
  List<SmtcEvent> pollEvents() {
    final copy = List<SmtcEvent>.of(events);
    events.clear();
    return copy;
  }

  @override
  void stop() => stopCalls++;
}

class _MemPlayback implements PlaybackService {
  final Stream<PlaybackState> _stream = const Stream<PlaybackState>.empty();

  @override
  Stream<PlaybackState> get stateStream => _stream;

  @override
  PlaybackState get currentState =>
      const PlaybackState(status: PlaybackStatus.paused);

  @override
  Future<void> playTrack(
    TrackRef track, {
    List<TrackRef>? queue,
    AudioQuality? quality,
    Duration initialPosition = Duration.zero,
  }) async {}

  @override
  Future<void> playPause() async {}

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> next() async {}

  @override
  Future<void> previous() async {}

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
  Future<void> dispose() async {}
}

void main() {
  test('DesktopShellStorage 的 smtcEnabled 默认 true 并支持持久化记忆', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final s1 = DesktopShellStorage();
    final loaded = await s1.load();
    expect(loaded.smtcEnabled, isTrue);

    await s1.saveSmtcEnabled(false);
    final s2 = DesktopShellStorage();
    final loaded2 = await s2.load();
    expect(loaded2.smtcEnabled, isFalse);
    expect(
      (await SharedPreferences.getInstance()).getBool(
        'biting.desktop.smtc_enabled',
      ),
      isFalse,
    );
  });

  testWidgets('DesktopShellService 与 SMTC 互斥：就绪才停物理媒体键，关闭/退出立即恢复', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    DesktopStartupHandoff.resetForTest();

    final win = _MemWindowGateway();
    final hotkeys = _MemHotkeyGateway();
    final bridge = _MemSmtcBridge();
    final playback = _MemPlayback();
    final smtc = SmtcController(
      playback: playback,
      bridge: bridge,
      hwndProvider: () => 424242,
      pollInterval: const Duration(seconds: 30),
      initTimeout: const Duration(seconds: 30),
    );
    final service = DesktopShellService(
      windowGateway: win,
      trayGateway: _MemTrayGateway(),
      hotkeyGateway: hotkeys,
      playback: playback,
      storage: DesktopShellStorage(),
      smtcController: smtc,
    );

    await service.start();
    expect(service.registeredHotkeys, isNotEmpty);
    expect(
      hotkeys.includePhysicalHistory.last,
      isTrue,
      reason: 'SMTC 未确认前就保持物理媒体键热键',
    );

    // 原生 SMTC 初始化成功 → 热键切换为仅 Ctrl+Alt 组合键。
    bridge.events.add(const SmtcEvent(SmtcEventType.initResult, value: 0));
    smtc.pollOnce();
    expect(service.isSmtcActive, isTrue);
    expect(hotkeys.includePhysicalHistory.last, isFalse);
    expect(service.registeredHotkeys, ['Ctrl+Alt+P']);

    // 通过设置入口关闭 SMTC → 恢复全量热键并持久化。
    await service.setSmtcEnabled(false);
    expect(service.isSmtcActive, isFalse);
    expect(bridge.stopCalls, 1);
    expect(hotkeys.includePhysicalHistory.last, isTrue);
    expect(service.prefs.smtcEnabled, isFalse);

    // 重新开启 → 等 initResult 后再接管。
    await service.setSmtcEnabled(true);
    expect(service.isSmtcActive, isFalse);
    bridge.events.add(const SmtcEvent(SmtcEventType.initResult, value: 0));
    smtc.pollOnce();
    expect(service.isSmtcActive, isTrue);
    expect(hotkeys.includePhysicalHistory.last, isFalse);

    // 退出前清理：SMTC 线程必须 stop，且绝不在 hotkeyGateway.dispose() 之后再次注册热键。
    final registerBeforeQuit = hotkeys.registerCalls;
    await service.quitApplication();
    expect(bridge.stopCalls, greaterThanOrEqualTo(2));
    expect(hotkeys.disposed, isTrue);
    expect(hotkeys.registerCalls, registerBeforeQuit);
    expect(win.closed, isTrue);

    // 重复 dispose 幂等。
    await service.dispose();
    expect(hotkeys.registerCalls, registerBeforeQuit);
  });

  test('DesktopShellService.dispose 也释放 SMTC 工作线程且不触发重注册', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final hotkeys = _MemHotkeyGateway();
    final bridge = _MemSmtcBridge();
    final smtc = SmtcController(
      playback: _MemPlayback(),
      bridge: bridge,
      hwndProvider: () => 12345,
      initTimeout: const Duration(seconds: 30),
    );
    final service = DesktopShellService(
      windowGateway: _MemWindowGateway(),
      trayGateway: _MemTrayGateway(),
      hotkeyGateway: hotkeys,
      playback: _MemPlayback(),
      smtcController: smtc,
    );
    await service.start();
    bridge.events.add(const SmtcEvent(SmtcEventType.initResult, value: 0));
    smtc.pollOnce();
    expect(service.isSmtcActive, isTrue);

    final regCount = hotkeys.registerCalls;
    await service.dispose();
    expect(bridge.stopCalls, 1);
    expect(hotkeys.disposed, isTrue);
    expect(hotkeys.registerCalls, regCount);
  });

  testWidgets('设置页展示 Windows SMTC 开关并可点击持久化（非 Windows 隐藏桌面卡）', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: SettingsPage())),
    );
    await tester.pump(const Duration(milliseconds: 100));

    if (!Platform.isWindows) {
      expect(find.byKey(const Key('settings_smtc_switch')), findsNothing);
      return;
    }

    await tester.dragUntilVisible(
      find.byKey(const Key('settings_smtc_switch')),
      find.byType(ListView),
      const Offset(0, -300),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final switchFinder = find.descendant(
      of: find.byKey(const Key('settings_smtc_switch')),
      matching: find.byType(Switch),
    );
    expect(switchFinder, findsOneWidget);
    expect(tester.widget<Switch>(switchFinder).value, isTrue);

    await tester.tap(find.byKey(const Key('settings_smtc_switch')));
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.widget<Switch>(switchFinder).value, isFalse);
    expect((await DesktopShellStorage().load()).smtcEnabled, isFalse);
  });
}
