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

/// 回环 HttpServer 绑定函数签名（测试可注入延迟返回，模拟 bind 窗口期取消）。
typedef BindLoopbackServer = Future<HttpServer> Function(
  InternetAddress address,
  int port,
);

Future<HttpServer> _defaultBindServer(InternetAddress address, int port) =>
    HttpServer.bind(address, port);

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
  WindowsGeetestService({
    OpenUrlInBrowser? openUrl,
    BindLoopbackServer? bindServer,
  }) : _openUrl = openUrl ?? openUrlWithDefaultBrowser,
       _bindServer = bindServer ?? _defaultBindServer;

  final OpenUrlInBrowser _openUrl;
  final BindLoopbackServer _bindServer;
  _LoopbackGeetestSession? _active;
  bool _disposed = false;

  bool get hasActiveSession => _active != null;

  Future<GeetestBridgeResult> start(
    GeetestChallenge challenge, {
    Duration timeout = const Duration(seconds: 90),
    OpenUrlInBrowser? openUrlOverride,
  }) async {
    if (_disposed) {
      return const GeetestBridgeResult.cancelled();
    }
    cancelActive();
    final session = _LoopbackGeetestSession(
      challenge: challenge,
      openUrl: openUrlOverride ?? _openUrl,
      bindServer: _bindServer,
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
  _LoopbackGeetestSession({
    required this.challenge,
    required this.openUrl,
    required this.bindServer,
  });

  final GeetestChallenge challenge;
  final OpenUrlInBrowser openUrl;
  final BindLoopbackServer bindServer;
  final String sid = generateLoopbackSessionId();

  HttpServer? _server;
  Timer? _timeoutTimer;
  StreamSubscription<HttpRequest>? _requestSub;
  Completer<GeetestBridgeResult>? _completer;
  bool _finished = false;

  Future<GeetestBridgeResult> run({required Duration timeout}) {
    final completer = Completer<GeetestBridgeResult>();
    _completer = completer;
    unawaited(_startServerAndOpen(completer, timeout));
    // 直接返回 completer.future：一旦 cancelActive / 超时触发 _finish，调用方 Future 立即完成，
    // 不必等尚未结束的 bind/openUrl 异步流程走完，杜绝取消后仍挂起。
    return completer.future;
  }

  Future<void> _startServerAndOpen(
    Completer<GeetestBridgeResult> completer,
    Duration timeout,
  ) async {
    try {
      final server = await bindServer(InternetAddress.loopbackIPv4, 0);
      if (_finished) {
        // 关键修复：bind 异步等待期间会话已被取消（快速连点、离开登录页、新会话抢占），
        // 此时 _server 尚未赋值导致 cancel() 关不到它。必须立即关闭刚绑定的端口并退出，
        // 绝不 listen / 起 Timer / 弹浏览器，杜绝孤儿监听端口与死验证标签页。
        try {
          await server.close(force: true);
        } catch (_) {
          // 忽略重复关闭异常。
        }
        return;
      }
      _server = server;
      final port = server.port;
      final url =
          'http://127.0.0.1:$port/?sid=${Uri.encodeQueryComponent(sid)}';

      _requestSub = server.listen(
        (req) => _handleRequest(req, url),
        onError: (_) => _finish(const GeetestBridgeResult.cancelled()),
        cancelOnError: false,
      );

      _timeoutTimer = Timer(timeout, () {
        _finish(const GeetestBridgeResult.cancelled());
      });

      if (_finished) {
        // 防御：若状态在注册监听/定时器同步段已结束（如 onError 回调同步触发），确保资源关闭。
        final t = _timeoutTimer;
        _timeoutTimer = null;
        t?.cancel();
        final sub = _requestSub;
        _requestSub = null;
        if (sub != null) {
          unawaited(sub.cancel().catchError((Object _) {}));
        }
        try {
          await server.close(force: true);
        } catch (_) {
          // 忽略关闭异常。
        }
        return;
      }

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
  }

  void cancel() {
    _finish(const GeetestBridgeResult.cancelled());
  }

  void _finish(GeetestBridgeResult result) {
    if (_finished) return;
    _finished = true;
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
    final sub = _requestSub;
    _requestSub = null;
    if (sub != null) {
      unawaited(sub.cancel().catchError((Object _) {}));
    }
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
            result.isSuccess
                ? '请回到 BiListen 窗口继续登录操作。'
                : '可回到 BiListen 窗口重新发起验证。',
          ),
        );
        try {
          await req.response.close();
        } finally {
          // 即便浏览器提前关闭标签导致 close() 抛异常，也必须把验证结果回传给 App，
          // 防止用户明明已完成/取消验证却在 App 端空等 90 秒超时。
          _finish(result);
        }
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
