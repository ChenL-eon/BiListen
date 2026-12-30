import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../player/playback_providers.dart';
import 'desktop_shell_service.dart';
import 'desktop_shell_storage.dart';
import 'desktop_startup.dart';
import 'lyrics/desktop_lyrics_controller.dart';
import 'lyrics/desktop_lyrics_bridge.dart';
import 'lyrics/native_desktop_lyrics_bridge.dart';
import 'native_desktop_gateways.dart';
import 'smtc/native_smtc_bridge.dart';
import 'smtc/smtc_bridge.dart';
import 'smtc/smtc_controller.dart';
import 'smtc/smtc_cover_cache.dart';

final desktopShellStorageProvider = Provider<DesktopShellStorage>((ref) {
  return DesktopShellStorage();
});

/// 桌面壳服务实例（仅 Windows 真实运行且非测试环境非空）。
///
/// Android 与测试宿主进程（包括 Windows 本机跑 `flutter test`，此时 `Platform.isWindows`
/// 同样为 true）一律返回 null，绝不实例化原生网关或加载桌面原生库。
final desktopShellServiceProvider = Provider<DesktopShellService?>((ref) {
  if (!Platform.isWindows || Platform.environment['FLUTTER_TEST'] == 'true') {
    return null;
  }

  final windowGateway = NativeDesktopWindowGateway.tryCreate();
  if (windowGateway == null) return null;

  final playback = ref.watch(playbackServiceProvider);
  // 阶段 9B：SMTC 仅在非测试 Windows 桌面壳实例化；DLL 缺失/加载失败用 Noop 桥安全回退。
  final SmtcBridge smtcBridge =
      NativeSmtcBridge.tryOpen() ?? const NoopSmtcBridge();
  final smtcController = SmtcController(
    playback: playback,
    bridge: smtcBridge,
    hwndProvider: () => windowGateway.nativeHwndOrNull,
    coverFileLoader: (url) => SmtcCoverCache.instance.load(url),
  );

  final lyricsBridge =
      NativeDesktopLyricsBridge.tryOpen() ?? const NoopDesktopLyricsBridge();
  final lyricsController = DesktopLyricsController(
    playback: playback,
    bridge: lyricsBridge,
    hwndProvider: () => windowGateway.nativeHwndOrNull,
  );

  final service = DesktopShellService(
    windowGateway: windowGateway,
    trayGateway: NativeDesktopTrayGateway(),
    hotkeyGateway: NativeDesktopHotkeyGateway(),
    playback: playback,
    storage: ref.watch(desktopShellStorageProvider),
    smtcController: smtcController,
    lyricsController: lyricsController,
  );
  ref.onDispose(() {
    lyricsController.dispose();
    smtcController.dispose();
    unawaited(service.dispose());
  });
  return service;
});

/// 应用根组件 watch 一次的保活入口：保证 App 一启动桌面壳就开始工作，
/// 无需等用户进入设置页；实例的释放由 [desktopShellServiceProvider] 的 `onDispose` 负责。
final desktopShellKeepAliveProvider = Provider<void>((ref) {
  final service = ref.watch(desktopShellServiceProvider);
  if (service == null) return;
  final startMaximized = DesktopStartupHandoff.consumeStartMaximized();
  unawaited(service.start(startMaximized: startMaximized));
});

/// 桌面行为开关状态控制器（用于设置页开关 UI 与持久化，修改后立即对运行中的桌面壳生效）。
final desktopBehaviorPrefsProvider =
    NotifierProvider<DesktopBehaviorPrefsController, DesktopShellPrefs>(
      DesktopBehaviorPrefsController.new,
    );

class DesktopBehaviorPrefsController extends Notifier<DesktopShellPrefs> {
  StreamSubscription<DesktopShellPrefs>? _sub;

  @override
  DesktopShellPrefs build() {
    final service = ref.watch(desktopShellServiceProvider);
    final storage = ref.watch(desktopShellStorageProvider);

    if (service != null) {
      _sub = service.prefsStream.listen((p) {
        state = p;
      });
      ref.onDispose(() {
        unawaited(_sub?.cancel());
      });
      return service.prefs;
    }

    // 非桌面运行或测试宿主：从存储异步加载真实持久化值。
    var disposed = false;
    ref.onDispose(() => disposed = true);
    unawaited(
      storage.load().then((loaded) {
        if (!disposed) state = loaded;
      }),
    );
    return const DesktopShellPrefs();
  }

  Future<void> setCloseToTray(bool value) async {
    final service = ref.read(desktopShellServiceProvider);
    state = state.copyWith(closeToTray: value);
    if (service != null) {
      await service.setCloseToTray(value);
    } else {
      await ref.read(desktopShellStorageProvider).saveCloseToTray(value);
    }
  }

  Future<void> setMinimizeToTray(bool value) async {
    final service = ref.read(desktopShellServiceProvider);
    state = state.copyWith(minimizeToTray: value);
    if (service != null) {
      await service.setMinimizeToTray(value);
    } else {
      await ref.read(desktopShellStorageProvider).saveMinimizeToTray(value);
    }
  }

  Future<void> setSmtcEnabled(bool value) async {
    final service = ref.read(desktopShellServiceProvider);
    state = state.copyWith(smtcEnabled: value);
    if (service != null) {
      await service.setSmtcEnabled(value);
    } else {
      await ref.read(desktopShellStorageProvider).saveSmtcEnabled(value);
    }
  }

  Future<void> setLyricsEnabled(bool value) async {
    final service = ref.read(desktopShellServiceProvider);
    if (service != null) {
      await service.setLyricsEnabled(value);
      // 若原生窗口创建失败被 service 回滚为 false，UI 状态与 service.prefs 保持一致。
      state = service.prefs;
    } else {
      state = state.copyWith(lyricsEnabled: value);
      await ref.read(desktopShellStorageProvider).saveLyricsEnabled(value);
    }
  }

  Future<void> setLyricsLocked(bool value) async {
    final service = ref.read(desktopShellServiceProvider);
    state = state.copyWith(lyricsLocked: value);
    if (service != null) {
      await service.setLyricsLocked(value);
    } else {
      await ref.read(desktopShellStorageProvider).saveLyricsLocked(value);
    }
  }
}

/// 已生效的全局热键可读描述列表（仅桌面壳运行时非空，随 SMTC 接管/释放热键自动刷新）。
final desktopHotkeysDescriptionProvider = Provider<List<String>>((ref) {
  final service = ref.watch(desktopShellServiceProvider);
  ref.watch(desktopShellKeepAliveProvider);
  if (service == null) return const <String>[];
  final sub = service.hotkeysRevisionStream.listen((_) {
    if (ref.mounted) ref.invalidateSelf();
  });
  ref.onDispose(() {
    unawaited(sub.cancel());
  });
  return service.registeredHotkeys;
});
