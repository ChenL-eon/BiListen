import 'dart:async';

// 仅引用其纯 Dart 枚举/回调类型配置 WinWebViewController，绝不实例化 webview_flutter 控制器（防 Windows MissingPluginException）。
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_win_floating/webview_win_floating.dart';
import 'package:webview_win_floating/webview_win_floating_method_channel.dart';
import 'package:webview_win_floating/webview_win_floating_platform_interface.dart';

import '../../../core/theme/tokens.dart';
import '../../../data/bili/web_login_repository.dart';
import 'geetest_bridge.dart';
import 'windows_inline_geetest_session.dart';
import 'windows_loopback_geetest.dart';

/// 弹出 Windows 软件内嵌极验滑块对话框（仅在 `Platform.isWindows && FLUTTER_TEST != 'true'` 分支调用）。
///
/// 体验与安全约束：
/// - 页面通过本地 `127.0.0.1` 回环内存 HTML 加载（Referer 为已实测通过的回环地址），但**不打开外部浏览器**，
///   而是加载进软件内嵌的 WebView2 弹窗；结果仍经 `/cb` + 随机 `sid` 回传；
/// - 内嵌环境准备超时（12s，如精简系统缺 WebView2 Runtime）或内嵌页加载失败时，自动回退系统浏览器方案；
/// - 原生 WebView2 控件渲染在 Flutter 上层，故顶部「关闭滑块」与底部「暂不验证」按钮均放在 WebView 矩形之外，
///   保证全程可点；极验官方滑块/点选浮层在 WebView 内部完整展示；
/// - 成功、取消、超时、关闭弹窗统一在 pop 前先隐藏并销毁原生 WebView，杜绝孤儿窗口。
Future<GeetestBridgeResult> showWindowsGeetestDialog(
  BuildContext context,
  GeetestChallenge challenge,
) async {
  final result = await showDialog<GeetestBridgeResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => WindowsGeetestDialog(challenge: challenge),
  );
  return result ?? const GeetestBridgeResult.cancelled();
}

class WindowsGeetestDialog extends ConsumerStatefulWidget {
  const WindowsGeetestDialog({required this.challenge, super.key});

  final GeetestChallenge challenge;

  @override
  ConsumerState<WindowsGeetestDialog> createState() =>
      _WindowsGeetestDialogState();
}

class _WindowsGeetestDialogState extends ConsumerState<WindowsGeetestDialog> {
  static const Duration _initTimeout = Duration(seconds: 12);

  WinWebViewController? _controller;
  WindowsInlineGeetestSession? _session;
  Timer? _hardTimeoutTimer;
  bool _inlineWidgetReady = false;
  bool _settled = false;
  bool _controllerDisposed = false;

  @override
  void initState() {
    super.initState();
    _hardTimeoutTimer = Timer(const Duration(seconds: 100), () {
      _finishAndPop(const GeetestBridgeResult.cancelled());
    });
    unawaited(_startInlineSession());
  }

  Future<void> _startInlineSession() async {
    final service = ref.read(windowsGeetestServiceProvider);
    // 先创建 controller（其内部立即发起底层 WebView2 异步创建），稍后在 _prepareInline 就绪后再挂载 widget 视图。
    final controller = WinWebViewController();
    _controller = controller;

    late final WindowsInlineGeetestSession session;
    session = WindowsInlineGeetestSession(
      service: service,
      initTimeout: _initTimeout,
      prepareInline: () async {
        // 1. 开启 JS 并等底层 WebView2 就绪；关闭左下 URL 状态栏、禁缩放与默认右键菜单，保持验证界面干净。
        await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
        await controller.setStatusBar(false);
        await controller.enableZoom(false);
        await controller.setDefaultContextMenu(WinContextMenuMode.none);
        await controller.setVisibility(true);
        if (!mounted || session.isSettled) return;
        // 2. 挂载 WinWebViewWidget，让其把原生 WebView 子窗口对齐到弹窗中央矩形。
        setState(() => _inlineWidgetReady = true);
      },
      loadInInlineWebView: (url) async {
        // 给 widget 布局与原生 bounds 同步留出数帧时间，避免页面加载瞬间铺满整个主窗口。
        await Future<void>.delayed(const Duration(milliseconds: 80));
        if (!mounted || session.isSettled) {
          throw StateError('Inline geetest dialog already closed');
        }
        await controller.loadRequest(Uri.parse(url));
      },
      fallbackToBrowser: () async {
        // 内嵌不可用时回退系统浏览器回环（页面由同一 service 管理，先关内嵌再开浏览器，端口复用互不冲突）。
        await _hideAndDisposeController();
        return service.start(widget.challenge);
      },
    );
    _session = session;

    final result = await session.run(widget.challenge);
    await _hideAndDisposeController();
    _finishAndPop(result);
  }

  void _closeManually() {
    if (!mounted || _settled) return;
    _session?.cancel();
    unawaited(_hideAndDisposeController());
    _finishAndPop(const GeetestBridgeResult.cancelled());
  }

  void _finishAndPop(GeetestBridgeResult result) {
    if (!mounted || _settled) return;
    _settled = true;
    _hardTimeoutTimer?.cancel();
    _hardTimeoutTimer = null;
    _session?.cancel();
    Navigator.of(context).pop(result);
  }

  /// 销毁底层 WebView2：
  /// 正常路径走 controller.dispose()；若底层初始化异常导致其内部 await _initFuture 抛错而跳过释放，
  /// 按 MethodChannel 注册表反查 webviewId 强制调用平台 dispose，保证不残留孤儿原生窗口。
  Future<void> _hideAndDisposeController() async {
    if (_controllerDisposed) return;
    _controllerDisposed = true;
    final controller = _controller;
    if (controller == null) return;
    try {
      await controller.setVisibility(false).timeout(const Duration(seconds: 2));
    } catch (_) {
      // 忽略初始化未完成时的隐藏异常。
    }
    try {
      await controller.dispose().timeout(const Duration(seconds: 4));
      return;
    } catch (_) {
      // 落入下方按 webviewId 强制兜底清理。
    }
    final platform = WebviewWinFloatingPlatform.instance;
    if (platform is MethodChannelWebviewWinFloating) {
      final ids = platform.webviewMap.entries
          .where((e) => identical(e.value.target, controller))
          .map((e) => e.key)
          .toList(growable: false);
      for (final id in ids) {
        platform.unregisterWebView(id);
        try {
          await platform.dispose(id).timeout(const Duration(seconds: 3));
        } catch (_) {
          // 尽力清理，绝不让清理异常冒泡打断弹窗关闭。
        }
      }
    }
  }

  @override
  void dispose() {
    _hardTimeoutTimer?.cancel();
    _hardTimeoutTimer = null;
    // 弹窗被外部路由销毁兜底：立即关闭回环端口并异步销毁原生 WebView（不在 dispose 中再访问 ref）。
    _session?.cancel();
    unawaited(_hideAndDisposeController());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppTokens.cardWhite,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
      ),
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppTokens.spaceMd,
        vertical: AppTokens.spaceXl,
      ),
      child: SizedBox(
        width: 480,
        height: 560,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.spaceMd,
                AppTokens.spaceSm,
                AppTokens.spaceSm,
                0,
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      '安全滑块验证',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTokens.textPrimary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _closeManually,
                    child: const Text('关闭滑块'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.spaceSm,
                ),
                // 原生 WebView2 区域固定居中；加载就绪前不挂 WebView 视图，避免原生窗口盖住 Flutter Loading。
                child: _inlineWidgetReady && _controller != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                        child: ColoredBox(
                          color: AppTokens.surfaceSoft,
                          child: WinWebViewWidget(controller: _controller!),
                        ),
                      )
                    : const ColoredBox(
                        color: AppTokens.surfaceMuted,
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                ),
                              ),
                              SizedBox(height: AppTokens.spaceMd),
                              Text(
                                '正在加载内嵌安全验证…',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: AppTokens.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.spaceMd,
                vertical: AppTokens.spaceXs,
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      '验证过程在软件内完成，完成后自动继续登录',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTokens.textSecondary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _closeManually,
                    child: const Text('暂不验证'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
