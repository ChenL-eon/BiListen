import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/bili/web_login_repository.dart';
import 'geetest/android_geetest_dialog.dart';
import 'geetest/geetest_bridge.dart';
import 'geetest/windows_loopback_geetest.dart';

/// 测试注入极验滑块结果用的 override 类型（生产默认为 `null`）。
typedef GeetestLaunchOverride = Future<GeetestBridgeResult> Function(
  BuildContext context,
  WidgetRef ref,
  GeetestChallenge challenge,
);

final geetestTestOverrideProvider = Provider<GeetestLaunchOverride?>(
  (ref) => null,
);

/// 在系统浏览器中打开官方验证链接的函数注入点（测试可替换为内存记录器）。
final loginExternalUrlOpenerProvider = Provider<OpenUrlInBrowser>(
  (ref) => openUrlWithDefaultBrowser,
);

/// 按当前平台分发极验滑块：
/// - Android（非 flutter test）：弹内嵌 WebView 对话框；
/// - Windows：本地 `127.0.0.1` 回环临时页 + 系统默认浏览器（由 `windowsGeetestServiceProvider` 统一追踪，退出即清理）；
/// - 其它平台（如 Linux 桌面）：明确返回不支持，引导扫码登录。
Future<GeetestBridgeResult> launchGeetest(
  BuildContext context,
  WidgetRef ref,
  GeetestChallenge challenge,
) async {
  final overrideFn = ref.read(geetestTestOverrideProvider);
  if (overrideFn != null) {
    return overrideFn(context, ref, challenge);
  }
  if (Platform.isAndroid && Platform.environment['FLUTTER_TEST'] != 'true') {
    if (!context.mounted) return const GeetestBridgeResult.cancelled();
    return showAndroidGeetestDialog(context, challenge);
  }
  if (Platform.isWindows) {
    return ref.read(windowsGeetestServiceProvider).start(challenge);
  }
  return const GeetestBridgeResult.error('当前平台请使用扫码登录完成验证');
}
