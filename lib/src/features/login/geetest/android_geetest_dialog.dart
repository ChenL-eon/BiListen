import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/theme/tokens.dart';
import '../../../data/bili/web_login_repository.dart';
import 'geetest_bridge.dart';
import 'geetest_html.dart';

/// Android 内嵌 WebView 极验滑块对话框（仅在 `Platform.isAndroid && FLUTTER_TEST != 'true'` 时调用）。
///
/// 安全与资源约束：
/// - `WebViewController()` 只在 `initState` 内创建，绝不在顶层/字段初始化或 Windows 上实例化；
/// - JS channel 名为 `BiListenGeetest`（Android 原生 Java 类暴露 `postMessage(String)`）；
/// - `loadHtmlString(html, baseUrl: 'https://passport.bilibili.com/login')` 使页面运行于 https 上下文；
/// - 对话框 `barrierDismissible: false`，必须点「关闭滑块」或「暂不验证」明确退出，结果通过 `pop` 返回；
/// - `_settled` 标志保证多次回调只 pop 一次。
Future<GeetestBridgeResult> showAndroidGeetestDialog(
  BuildContext context,
  GeetestChallenge challenge,
) async {
  final result = await showDialog<GeetestBridgeResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AndroidGeetestDialog(challenge: challenge),
  );
  return result ?? const GeetestBridgeResult.cancelled();
}

class AndroidGeetestDialog extends StatefulWidget {
  const AndroidGeetestDialog({required this.challenge, super.key});

  final GeetestChallenge challenge;

  @override
  State<AndroidGeetestDialog> createState() => _AndroidGeetestDialogState();
}

class _AndroidGeetestDialogState extends State<AndroidGeetestDialog> {
  late final WebViewController _controller;
  bool _pageLoaded = false;
  bool _settled = false;

  @override
  void initState() {
    super.initState();
    final controller = WebViewController();
    _controller = controller;
    unawaited(_setup(controller));
  }

  Future<void> _setup(WebViewController controller) async {
    await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    await controller.setNavigationDelegate(
      NavigationDelegate(
        onPageFinished: (_) {
          if (mounted) setState(() => _pageLoaded = true);
        },
        onWebResourceError: (_) {
          // 子资源（如统计像素）错误不一定阻塞滑块，onPageFinished 仍可能正常触发，这里仅兜底标记。
        },
      ),
    );
    await controller.addJavaScriptChannel(
      'BiListenGeetest',
      onMessageReceived: (JavaScriptMessage message) {
        _onBridgeMessage(message.message);
      },
    );
    await controller.loadHtmlString(
      buildAndroidGeetestHtml(widget.challenge),
      baseUrl: 'https://passport.bilibili.com/login',
    );
  }

  void _onBridgeMessage(String raw) {
    if (!mounted || _settled) return;
    final result = parseGeetestBridgePayload(raw);
    _settled = true;
    Navigator.of(context).pop(result);
  }

  void _closeManually() {
    if (!mounted || _settled) return;
    _settled = true;
    Navigator.of(context).pop(const GeetestBridgeResult.cancelled());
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
        width: 380,
        height: 460,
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
              child: Stack(
                children: [
                  WebViewWidget(controller: _controller),
                  if (!_pageLoaded)
                    const Center(child: CircularProgressIndicator()),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
