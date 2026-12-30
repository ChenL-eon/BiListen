import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/bili/web_login_repository.dart';
import 'geetest/android_geetest_dialog.dart';
import 'geetest/geetest_bridge.dart';
import 'geetest/windows_geetest_dialog.dart';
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
/// - Windows（非 flutter test）：优先弹软件内嵌 WebView2 对话框（内嵌不可用时自动回退本地回环 + 系统浏览器）；
/// - 其它平台（如 Linux 桌面或 flutter test 非 override）：Windows 测试环境保留回环服务调用（回环 `openUrl` 已被测试接管时安全）；
/// - Linux/macOS 桌面：明确返回不支持，引导扫码登录。
Future<GeetestBridgeResult> launchGeetest(
  BuildContext context,
  WidgetRef ref,
  GeetestChallenge challenge,
) async {
  final overrideFn = ref.read(geetestTestOverrideProvider);
  if (overrideFn != null) {
    return overrideFn(context, ref, challenge);
  }
  final isTest = Platform.environment['FLUTTER_TEST'] == 'true';
  if (Platform.isAndroid && !isTest) {
    if (!context.mounted) return const GeetestBridgeResult.cancelled();
    return showAndroidGeetestDialog(context, challenge);
  }
  if (Platform.isWindows) {
    // Windows 生产环境走软件内嵌弹窗（内部失败自动回退系统浏览器）；
    // FLUTTER_TEST=true 时不实例化原生 WebView 插件，直接走回环服务（测试已注入 openUrl/override，不会真开浏览器）。
    if (!isTest) {
      if (!context.mounted) return const GeetestBridgeResult.cancelled();
      return showWindowsGeetestDialog(context, challenge);
    }
    return ref.read(windowsGeetestServiceProvider).start(challenge);
  }
  return const GeetestBridgeResult.error('当前平台请使用扫码登录完成验证');
}
