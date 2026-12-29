import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/bili/web_login_repository.dart';
import 'geetest_bridge.dart';
import 'geetest_html.dart';

/// 在系统默认浏览器中打开 URL 的可注入函数签名（测试可替换为记录调用而不真实弹窗）。
typedef OpenUrlInBrowser = Future<void> Function(String url);

/// 生成随机 URL-safe 会话防伪 ID。
String generateLoopbackSessionId() {
  final rnd = Random.secure();
  final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
  return base64UrlEncode(bytes).replaceAll('=', '');
}

/// Windows 本地回环极验滑块运行器（API.md 11.6）：
/// - 绑定 `127.0.0.1` 随机端口 `HttpServer`，HTML 由内存直接返回，**不落临时文件**；
/// - 每次运行生成随机 `sid`，只有携带正确 `sid` 的 `/cb` 请求才被接受（防本机恶意网页跨站伪造回调）；
/// - 90 秒总超时自动关闭；`cancelActive()` 立即关闭 `HttpServer`、取消超时 Timer 并归还 cancelled 结果；
/// - 成功后 `server.close()` 优雅关闭（等当前响应写完），**绝不 kill 浏览器进程**；
/// - 同一时刻只保留一个活跃会话，`start` 新会话前先取消旧会话。
class WindowsGeetestService {
  WindowsGeetestService({OpenUrlInBrowser? openUrl})
    : _openUrl = openUrl ?? openUrlWithDefaultBrowser;

  final OpenUrlInBrowser _openUrl;
  _LoopbackGeetestSession? _active;
  bool _disposed = false;

  bool get hasActiveSession => _active != null;

  Future<GeetestBridgeResult> start(
    GeetestChallenge challenge, {
    Duration timeout = const Duration(seconds: 90),
  }) async {
    if (_disposed) {
      return const GeetestBridgeResult.cancelled();
    }
    cancelActive();
    final session = _LoopbackGeetestSession(
      challenge: challenge,
      openUrl: _openUrl,
    );
    _active = session;
    try {
      return await session.run(timeout: timeout);
    } finally {
      if (identical(_active, session)) {
        _active = null;
      }
    }
  }

  void cancelActive() {
    final session = _active;
    _active = null;
    session?.cancel();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    cancelActive();
  }
}

class _LoopbackGeetestSession {
  _LoopbackGeetestSession({required this.challenge, required this.openUrl});

  final GeetestChallenge challenge;
  final OpenUrlInBrowser openUrl;
  final String sid = generateLoopbackSessionId();

  HttpServer? _server;
  Timer? _timeoutTimer;
  Completer<GeetestBridgeResult>? _completer;
  bool _finished = false;

  Future<GeetestBridgeResult> run({required Duration timeout}) async {
    final completer = Completer<GeetestBridgeResult>();
    _completer = completer;

    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      _server = server;
      final port = server.port;
      final url =
          'http://127.0.0.1:$port/?sid=${Uri.encodeQueryComponent(sid)}';

      // 监听请求流；单订阅即可，close() 后订阅自动结束。
      server.listen(
        (req) => _handleRequest(req, url),
        onError: (_) => _finish(const GeetestBridgeResult.cancelled()),
        cancelOnError: false,
      );

      _timeoutTimer = Timer(timeout, () {
        _finish(const GeetestBridgeResult.cancelled());
      });

      try {
        await openUrl(url);
      } catch (_) {
        // 浏览器拉起失败不挂起 90s，立即报错让 UI 提示回退扫码。
        _finish(
          const GeetestBridgeResult.error(
            '无法调起系统默认浏览器进行滑块验证，请检查默认浏览器设置或改用扫码登录',
          ),
        );
      }
    } catch (_) {
      _finish(const GeetestBridgeResult.error('无法启动本地安全验证服务，请检查系统防火墙或改用扫码登录'));
    }

    return completer.future;
  }

  void cancel() {
    _finish(const GeetestBridgeResult.cancelled());
  }

  void _finish(GeetestBridgeResult result) {
    if (_finished) return;
    _finished = true;
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
    final server = _server;
    _server = null;
    if (server != null) {
      // 默认 force=false：等待已接收请求响应写出后优雅关闭监听。
      unawaited(server.close());
    }
    final c = _completer;
    if (c != null && !c.isCompleted) {
      c.complete(result);
    }
  }

  Future<void> _handleRequest(HttpRequest req, String pageUrl) async {
    try {
      final path = req.uri.path;
      final reqSid = req.uri.queryParameters['sid'];
      final isValidSid = reqSid != null && reqSid == sid;

      if (path == '/' && isValidSid) {
        final html = buildLoopbackGeetestHtml(challenge, sid);
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType.html;
        req.response.headers.set('Cache-Control', 'no-store');
        req.response.headers.set('X-Content-Type-Options', 'nosniff');
        req.response.write(html);
        await req.response.close();
        return;
      }

      if (path == '/cb' && isValidSid) {
        final payload = req.uri.queryParameters['payload'] ?? '';
        final result = parseGeetestBridgePayload(payload);
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType.html;
        req.response.headers.set('Cache-Control', 'no-store');
        req.response.write(
          buildLoopbackPlainResultHtml(
            result.isSuccess ? '验证已完成' : '验证已结束',
            result.isSuccess ? '请回到 BiTing 窗口继续登录操作。' : '可回到 BiTing 窗口重新发起验证。',
          ),
        );
        await req.response.close();
        _finish(result);
        return;
      }

      // 非本会话请求一律 404，不泄露页面与回调入口。
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    } catch (_) {
      try {
        await req.response.close();
      } catch (_) {
        // 忽略已断开的 socket 二次关闭异常。
      }
    }
  }
}

/// 通过系统默认浏览器打开 URL（不新增 `url_launcher` 依赖）。
///
/// 使用 `rundll32 url.dll,FileProtocolHandler` 数组参数传值，不经过 cmd 字符串拼接，
/// 避免 URL 中的 `&` 等字符被 shell 解释为额外命令。
Future<void> openUrlWithDefaultBrowser(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
    throw ArgumentError('Unsupported URL scheme');
  }
  if (Platform.isWindows) {
    final result = await Process.run('rundll32', [
      'url.dll,FileProtocolHandler',
      url,
    ]);
    if (result.exitCode != 0) {
      throw StateError('Failed to open system browser');
    }
    return;
  }
  throw UnsupportedError(
    'System browser launch only supported on Windows here',
  );
}

/// Windows 回环滑块服务 Provider：App/ProviderContainer 销毁时自动取消并关闭活跃端口监听。
final windowsGeetestServiceProvider = Provider<WindowsGeetestService>((ref) {
  final service = WindowsGeetestService();
  ref.onDispose(service.dispose);
  return service;
});
