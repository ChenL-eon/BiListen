import 'dart:collection';

import 'package:bilisten/src/data/lyrics/lyric_models.dart';
import 'package:bilisten/src/desktop/desktop_gateways.dart';
import 'package:bilisten/src/desktop/desktop_models.dart';
import 'package:bilisten/src/desktop/desktop_shell_providers.dart';
import 'package:bilisten/src/desktop/desktop_shell_service.dart';
import 'package:bilisten/src/desktop/desktop_shell_storage.dart';
import 'package:bilisten/src/desktop/lyrics/desktop_lyrics_bridge.dart';
import 'package:bilisten/src/desktop/lyrics/desktop_lyrics_controller.dart';
import 'package:bilisten/src/player/playback_providers.dart';
import 'package:bilisten/src/player/playback_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../player/player_ui_test.dart' show FakePlaybackService;

class _MemLyricsBridge implements DesktopLyricsBridge {
  bool showResult = true;
  bool disposed = false;
  int showCount = 0;
  int setLockedCalls = 0;
  int setVisibleFalseCalls = 0;
  bool? lastLockedArg;
  bool? lastVisibleArg;
  final List<String> updates = <String>[];
  final Queue<DesktopLyricsEvent> eventQueue = Queue<DesktopLyricsEvent>();
  DesktopLyricsBounds bounds = const DesktopLyricsBounds(
    x: 300,
    y: 500,
    fontScalePercent: 110,
  );

  @override
  bool show({
    required int ownerHwnd,
    int? x,
    int? y,
    required int fontScalePercent,
  }) {
    showCount++;
    return showResult;
  }

  @override
  void update({
    required String currentLine,
    required String nextLine,
    required bool hasLyric,
  }) {
    updates.add('$hasLyric|$currentLine|$nextLine');
  }

  @override
  void setLocked(bool locked) {
    setLockedCalls++;
    lastLockedArg = locked;
  }

  @override
  void setVisible(bool visible) {
    lastVisibleArg = visible;
    if (!visible) setVisibleFalseCalls++;
  }

  @override
  DesktopLyricsEvent? pollEvent() {
    if (eventQueue.isEmpty) return null;
    return eventQueue.removeFirst();
  }

  @override
  DesktopLyricsBounds? getBounds() => bounds;

  @override
  void dispose() {
    disposed = true;
  }
}

class _MemTrayGateway implements DesktopTrayGateway {
  void Function()? onActivateWindow;
  void Function()? onTogglePlay;
  void Function()? onNext;
  void Function()? onQuit;
  void Function()? onToggleLyrics;
  void Function()? onToggleLyricsLock;
  String lyricsToggleLabel = '';
  String lyricsLockLabel = '';
  bool disposed = false;

  @override
  bool initialize({
    required void Function() onActivateWindow,
    required void Function() onTogglePlay,
    required void Function() onNext,
    required void Function() onQuit,
    void Function()? onToggleLyrics,
    void Function()? onToggleLyricsLock,
  }) {
    this.onActivateWindow = onActivateWindow;
    this.onTogglePlay = onTogglePlay;
    this.onNext = onNext;
    this.onQuit = onQuit;
    this.onToggleLyrics = onToggleLyrics;
    this.onToggleLyricsLock = onToggleLyricsLock;
    return true;
  }

  @override
  void setPlayPauseLabel(String label) {}

  @override
  void setLyricsMenuLabels({
    required String toggleLabel,
    required String lockLabel,
  }) {
    lyricsToggleLabel = toggleLabel;
    lyricsLockLabel = lockLabel;
  }

  @override
  void setTooltip(String tooltip) {}

  @override
  void dispose() {
    disposed = true;
  }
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

class _MemHotkeyGateway implements DesktopHotkeyGateway {
  bool disposed = false;

  @override
  List<String> register({
    required void Function(DesktopMediaAction action) onAction,
    bool includePhysicalMediaKeys = true,
  }) => const <String>['Ctrl+Alt+P'];

  @override
  void dispose() {
    disposed = true;
  }
}

const List<LyricLine> _demoLines = <LyricLine>[
  LyricLine(timeMs: 2000, text: '前奏结束第一句'),
  LyricLine(timeMs: 6000, text: '第二句歌词'),
  LyricLine(timeMs: 10000, text: '第三句歌词'),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DesktopLyricsController 纯 Dart 桌面歌词控制器', () {
    test('默认关闭不推词；开启后按进度推送当前行与前奏提示并对重复文本去重', () async {
      final playback = FakePlaybackService();
      final bridge = _MemLyricsBridge();
      final controller = DesktopLyricsController(
        playback: playback,
        bridge: bridge,
        hwndProvider: () => 12345,
        pollInterval: const Duration(milliseconds: 50),
      );
      addTearDown(() async {
        controller.dispose();
        await playback.dispose();
      });

      controller.initialize(initialEnabled: false, initialLocked: false);
      controller.setLyricLines(_demoLines);
      expect(bridge.updates, isEmpty);

      controller.setEnabled(true);
      expect(controller.enabled, isTrue);
      expect(bridge.showCount, 1);
      // 已有歌词数据时前奏提示用主行正文样式（hasLyric=true）显示，副行预告首句歌词。
      expect(bridge.updates.last, 'true|♪ 前奏中 · 即将开始|前奏结束第一句');

      await playback.playTrack(
        const TrackRef(bvid: 'BVlyr', cid: 1, title: '测试曲', durationSec: 60),
      );
      await playback.seekTo(const Duration(milliseconds: 3000));
      await Future<void>.delayed(Duration.zero);
      expect(bridge.updates.last, 'true|前奏结束第一句|第二句歌词');
      final countAfterFirstLine = bridge.updates.length;

      // 同一行内进度推进（3s -> 3.5s）不重复推原生文本。
      await playback.seekTo(const Duration(milliseconds: 3500));
      await Future<void>.delayed(Duration.zero);
      expect(bridge.updates.length, countAfterFirstLine);

      await playback.seekTo(const Duration(milliseconds: 7000));
      await Future<void>.delayed(Duration.zero);
      expect(bridge.updates.last, 'true|第二句歌词|第三句歌词');

      controller.setEnabled(false);
      expect(bridge.setVisibleFalseCalls, 1);
      expect(controller.enabled, isFalse);
    });

    test('原生窗口 show 失败回滚 enabled=false 且不建 Timer', () async {
      final playback = FakePlaybackService();
      final bridge = _MemLyricsBridge()..showResult = false;
      final controller = DesktopLyricsController(
        playback: playback,
        bridge: bridge,
        hwndProvider: () => 0,
      );
      addTearDown(() async {
        controller.dispose();
        await playback.dispose();
      });
      controller.initialize(initialEnabled: false, initialLocked: false);
      controller.setEnabled(true);
      expect(controller.enabled, isFalse);
      expect(bridge.showCount, 1);
    });

    test('原生按钮事件 code 1 关闭、code 2 锁定、code 3 位置缩放回调', () {
      final playback = FakePlaybackService();
      final bridge = _MemLyricsBridge();
      bool? toggledEnabled;
      bool? toggledLocked;
      (int?, int?, int)? placement;

      final controller = DesktopLyricsController(
        playback: playback,
        bridge: bridge,
        hwndProvider: () => 1,
        onNativeToggleRequested: (enabled, locked) {
          toggledEnabled = enabled;
          toggledLocked = locked;
        },
        onPlacementChanged: (x, y, scale) {
          placement = (x, y, scale);
        },
      );
      addTearDown(() {
        controller.dispose();
        playback.dispose();
      });

      controller.initialize(initialEnabled: false, initialLocked: false);
      controller.setEnabled(true);

      bridge.eventQueue.add(const DesktopLyricsEvent(2, 1));
      controller.pollNativeEvents();
      expect(controller.locked, isTrue);
      expect(toggledEnabled, isTrue);
      expect(toggledLocked, isTrue);

      bridge.eventQueue.add(const DesktopLyricsEvent(3, 1));
      controller.pollNativeEvents();
      expect(placement, (300, 500, 110));

      bridge.eventQueue.add(const DesktopLyricsEvent(1, 1));
      controller.pollNativeEvents();
      expect(controller.enabled, isFalse);
      expect(toggledEnabled, isFalse);
    });

    test('dispose 销毁原生窗口并保存最后位置缩放', () {
      final playback = FakePlaybackService();
      final bridge = _MemLyricsBridge();
      (int?, int?, int)? savedPlacement;
      final controller = DesktopLyricsController(
        playback: playback,
        bridge: bridge,
        hwndProvider: () => 1,
        onPlacementChanged: (x, y, scale) {
          savedPlacement = (x, y, scale);
        },
      );
      controller.initialize(initialEnabled: false, initialLocked: false);
      controller.setEnabled(true);
      controller.dispose();
      expect(bridge.disposed, isTrue);
      expect(savedPlacement, (300, 500, 110));
      playback.dispose();
    });
  });

  group('DesktopShellService 桌面歌词集成与持久化', () {
    test('托盘开关、穿透锁定解锁与原生事件同步持久化与开关回滚', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final playback = FakePlaybackService();
      final bridge = _MemLyricsBridge();
      final lyricsController = DesktopLyricsController(
        playback: playback,
        bridge: bridge,
        hwndProvider: () => 999,
      );
      final tray = _MemTrayGateway();
      final storage = DesktopShellStorage();
      final service = DesktopShellService(
        windowGateway: _MemWindowGateway(),
        trayGateway: tray,
        hotkeyGateway: _MemHotkeyGateway(),
        playback: playback,
        storage: storage,
        lyricsController: lyricsController,
        quitFallbackDelay: const Duration(milliseconds: 50),
      );

      await service.start();
      expect(service.prefs.lyricsEnabled, isFalse);
      expect(tray.lyricsToggleLabel, '开启桌面歌词');
      expect(tray.lyricsLockLabel, '锁定桌面歌词');

      // 托盘点击开启桌面歌词。
      await service.setLyricsEnabled(true);
      expect(service.prefs.lyricsEnabled, isTrue);
      expect(tray.lyricsToggleLabel, '关闭桌面歌词');
      expect(bridge.showCount, 1);

      // 托盘点击「锁定桌面歌词」（开启状态切锁定）。
      await service.toggleLyricsLockFromTray();
      expect(service.prefs.lyricsLocked, isTrue);
      expect(lyricsController.locked, isTrue);
      expect(tray.lyricsLockLabel, '解锁桌面歌词（鼠标穿透中）');

      // 托盘点击「解锁桌面歌词」。
      await service.toggleLyricsLockFromTray();
      expect(service.prefs.lyricsLocked, isFalse);

      // 模拟用户在悬浮窗点原生「锁」按钮：poll 回调链同步 prefs 与托盘文案。
      bridge.eventQueue.add(const DesktopLyricsEvent(2, 1));
      lyricsController.pollNativeEvents();
      await Future<void>.delayed(Duration.zero);
      expect(service.prefs.lyricsLocked, isTrue);
      expect(tray.lyricsLockLabel, '解锁桌面歌词（鼠标穿透中）');

      // 模拟用户在悬浮窗点原生「关闭」按钮：prefs 关闭且写回持久化。
      bridge.eventQueue.add(const DesktopLyricsEvent(1, 1));
      lyricsController.pollNativeEvents();
      await Future<void>.delayed(Duration.zero);
      expect(service.prefs.lyricsEnabled, isFalse);
      expect(tray.lyricsToggleLabel, '开启桌面歌词');

      // 模拟 DLL 缺失（show 返回 false）：外部调 setLyricsEnabled(true) 自动回滚开关为 false。
      bridge.showResult = false;
      await service.setLyricsEnabled(true);
      expect(service.prefs.lyricsEnabled, isFalse);

      await service.dispose();
      await playback.dispose();
      expect(bridge.disposed, isTrue);
    });

    test('DesktopShellStorage 持久化读写往返一致', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final s1 = DesktopShellStorage();
      await s1.saveLyricsEnabled(true);
      await s1.saveLyricsLocked(true);
      await s1.saveLyricsPlacement(456, 234, 130);

      final s2 = DesktopShellStorage();
      final loaded = await s2.load();
      expect(loaded.lyricsEnabled, isTrue);
      expect(loaded.lyricsLocked, isTrue);
      expect(s2.lyricsX, 456);
      expect(s2.lyricsY, 234);
      expect(s2.lyricsFontScale, 130);
    });
  });

  testWidgets('Windows 设置页提供桌面悬浮歌词与穿透锁定开关并可切换', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // 直接验证 DesktopBehaviorPrefsController 在 service 为 null 时的存储分支
    // （设置页完整 pump 见 desktop_settings_card_test，此处补歌词开关持久化断言）。
    final container = ProviderContainer(
      overrides: [
        // 测试环境 desktopShellServiceProvider 本来就是 null。
      ],
    );
    addTearDown(container.dispose);

    await container
        .read(desktopBehaviorPrefsProvider.notifier)
        .setLyricsEnabled(true);
    await container
        .read(desktopBehaviorPrefsProvider.notifier)
        .setLyricsLocked(true);
    expect(container.read(desktopBehaviorPrefsProvider).lyricsEnabled, isTrue);
    expect(container.read(desktopBehaviorPrefsProvider).lyricsLocked, isTrue);

    final freshStorage = DesktopShellStorage();
    final loaded = await freshStorage.load();
    expect(loaded.lyricsEnabled, isTrue);
    expect(loaded.lyricsLocked, isTrue);
  });
}
