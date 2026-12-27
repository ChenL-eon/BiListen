import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/app_info.dart';
import '../core/theme/tokens.dart';
import '../desktop/desktop_shell_providers.dart';
import '../player/playback_providers.dart';
import '../features/library/history_recorder.dart';
import 'stage2_home_page.dart';

/// 应用根组件。
class BiTingApp extends ConsumerWidget {
  const BiTingApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 预热 Android 通知栏/锁屏媒体会话（非 Android 直接立即完成；测试中可 override）。
    ref.watch(audioHandlerInitProvider);
    ref.watch(historyRecorderProvider);
    // 保活 Windows 桌面壳（非 Windows / 测试环境下为纯内存空操作，不触碰原生库）。
    ref.watch(desktopShellKeepAliveProvider);
    return MaterialApp(
      title: AppInfo.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTokens.lightTheme(),
      home: const Stage2HomePage(),
    );
  }
}
