import 'dart:async';

import '../../../data/bili/web_login_repository.dart';
import 'geetest_bridge.dart';
import 'windows_loopback_geetest.dart';

/// 纯 Dart 会话协调器：管理一次 Windows「软件内嵌极验」会话的内嵌准备、页面加载与异常回退。
///
/// 设计目标（可在 Linux CI 直接单测，不依赖任何原生 WebView 插件）：
/// - 内嵌 WebView2 初始化超时/异常，或内嵌页加载失败时，自动回退系统浏览器回环方案；
/// - 用户主动关闭弹窗 / 超时 / 验证成功 / 极验「暂不验证」均原样返回结果，绝不回退弹浏览器打扰；
/// - `cancel()` 立即取消回环端口监听，且幂等防重入。
class WindowsInlineGeetestSession {
  WindowsInlineGeetestSession({
    required this.service,
    required this.prepareInline,
    required this.loadInInlineWebView,
    required this.fallbackToBrowser,
    this.initTimeout = const Duration(seconds: 12),
  });

  final WindowsGeetestService service;
  final Future<void> Function() prepareInline;
  final Future<void> Function(String url) loadInInlineWebView;
  final Future<GeetestBridgeResult> Function() fallbackToBrowser;
  final Duration initTimeout;

  bool _cancelled = false;
  bool _finished = false;

  /// 会话是否已结束（成功、取消、超时或已回退），供 UI 异步回调判断是否需要继续操作 WebView。
  bool get isSettled => _cancelled || _finished;

  Future<GeetestBridgeResult> run(GeetestChallenge challenge) async {
    try {
      await prepareInline().timeout(initTimeout);
    } catch (_) {
      if (isSettled) {
        return _markDone(const GeetestBridgeResult.cancelled());
      }
      return _runBrowserFallback();
    }

    if (isSettled) {
      return _markDone(const GeetestBridgeResult.cancelled());
    }

    var inlineLoadFailed = false;
    final result = await service.start(
      challenge,
      openUrlOverride: (url) async {
        try {
          await loadInInlineWebView(url).timeout(const Duration(seconds: 15));
        } catch (_) {
          inlineLoadFailed = true;
          rethrow;
        }
      },
    );

    if (isSettled) {
      return _markDone(const GeetestBridgeResult.cancelled());
    }
    if (inlineLoadFailed) {
      return _runBrowserFallback();
    }
    return _markDone(result);
  }

  Future<GeetestBridgeResult> _runBrowserFallback() async {
    // 回退前先关掉内嵌会话可能残留的本地监听端口，杜绝两套服务并存。
    service.cancelActive();
    if (_cancelled) {
      return _markDone(const GeetestBridgeResult.cancelled());
    }
    final result = await fallbackToBrowser();
    return _markDone(result);
  }

  GeetestBridgeResult _markDone(GeetestBridgeResult value) {
    _finished = true;
    return value;
  }

  /// 用户关闭弹窗 / 弹窗销毁时调用：立即终止本地回环监听，绝不触发浏览器回退。
  void cancel() {
    if (isSettled) return;
    _cancelled = true;
    service.cancelActive();
  }
}
