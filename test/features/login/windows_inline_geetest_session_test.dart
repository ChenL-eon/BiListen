import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bilisten/src/data/bili/web_login_repository.dart';
import 'package:bilisten/src/features/login/geetest/geetest_bridge.dart';
import 'package:bilisten/src/features/login/geetest/windows_inline_geetest_session.dart';
import 'package:bilisten/src/features/login/geetest/windows_loopback_geetest.dart';
import 'package:flutter_test/flutter_test.dart';

const _challenge = GeetestChallenge(
  token: 'tok_test_12345678901234567890',
  gt: 'gt_test_id',
  challenge: 'challenge_test_32_chars_string!',
);

/// 直连本地回环，绕开系统代理，防止代理软件拦截 127.0.0.1 随机端口。
HttpClient _directClient() => HttpClient()..findProxy = (_) => 'DIRECT';

Future<String> _httpGetString(Uri uri) async {
  final client = _directClient();
  try {
    final req = await client.getUrl(uri);
    req.headers.set('Connection', 'close');
    final resp = await req.close();
    expect(resp.statusCode, HttpStatus.ok);
    return await resp.transform(utf8.decoder).join();
  } finally {
    client.close(force: true);
  }
}

/// 解析回环页面 URL 中的 sid 并模拟极验页面 /cb 回传。
Future<void> _simulateLoopbackCallback(
  String pageUrl, {
  required Map<String, Object?> payload,
}) async {
  final pageUri = Uri.parse(pageUrl);
  final sid = pageUri.queryParameters['sid']!;
  final cbUri = pageUri.replace(
    path: '/cb',
    queryParameters: <String, String>{
      'sid': sid,
      'payload': jsonEncode(payload),
    },
  );
  final body = await _httpGetString(cbUri);
  expect(body, isNotEmpty);
}

void main() {
  group('Windows 软件内嵌极验会话协调器（纯 Dart）', () {
    test('内嵌加载回环页并回传成功：返回 success、关闭端口、绝不回退浏览器', () async {
      final service = WindowsGeetestService(openUrl: (_) async {});
      var fallbackCalls = 0;
      String? loadedUrl;

      final session = WindowsInlineGeetestSession(
        service: service,
        prepareInline: () async {},
        loadInInlineWebView: (url) async {
          loadedUrl = url;
          // 真实拉取回环 HTML 验证页面可达且包含官方脚本
          final html = await _httpGetString(Uri.parse(url));
          expect(html, contains('gt.0.4.9.js'));
          await _simulateLoopbackCallback(
            url,
            payload: const {
              'type': 'success',
              'validate': 'v_inner_ok',
              'seccode': 'v_inner_ok|jordan',
            },
          );
        },
        fallbackToBrowser: () async {
          fallbackCalls++;
          return const GeetestBridgeResult.cancelled();
        },
      );

      final result = await session
          .run(_challenge)
          .timeout(const Duration(seconds: 5));
      expect(result.isSuccess, isTrue);
      expect(result.ticket?.validate, 'v_inner_ok');
      expect(loadedUrl, startsWith('http://127.0.0.1:'));
      expect(fallbackCalls, 0);
      expect(service.hasActiveSession, isFalse);
    });

    test('内嵌初始化抛异常（缺 WebView2 Runtime）自动回退系统浏览器回环', () async {
      final service = WindowsGeetestService(openUrl: (_) async {});
      var fallbackCalls = 0;
      var inlineLoadCalls = 0;

      final session = WindowsInlineGeetestSession(
        service: service,
        prepareInline: () => throw StateError('WebView2 runtime missing'),
        loadInInlineWebView: (_) async {
          inlineLoadCalls++;
        },
        fallbackToBrowser: () async {
          fallbackCalls++;
          return const GeetestBridgeResult.success(
            GeetestTicket(validate: 'v_browser', seccode: 'v_browser|jordan'),
          );
        },
      );

      final result = await session
          .run(_challenge)
          .timeout(const Duration(seconds: 5));
      expect(result.isSuccess, isTrue);
      expect(result.ticket?.validate, 'v_browser');
      expect(fallbackCalls, 1);
      expect(inlineLoadCalls, 0);
      expect(service.hasActiveSession, isFalse);
    });

    test('内嵌初始化超时自动回退浏览器，且不留活跃回环端口', () async {
      final service = WindowsGeetestService(openUrl: (_) async {});
      var fallbackCalls = 0;
      var inlineLoadCalls = 0;

      final session = WindowsInlineGeetestSession(
        service: service,
        initTimeout: const Duration(milliseconds: 60),
        prepareInline: () => Future<void>.delayed(const Duration(seconds: 3)),
        loadInInlineWebView: (_) async {
          inlineLoadCalls++;
        },
        fallbackToBrowser: () async {
          fallbackCalls++;
          return const GeetestBridgeResult.cancelled();
        },
      );

      final result = await session
          .run(_challenge)
          .timeout(const Duration(seconds: 2));
      expect(result.status, GeetestBridgeStatus.cancelled);
      expect(fallbackCalls, 1);
      expect(inlineLoadCalls, 0);
      expect(service.hasActiveSession, isFalse);
    });

    test('内嵌页 loadRequest 失败立即关闭内嵌端口并回退浏览器，验证后端口确实释放', () async {
      final service = WindowsGeetestService(
        openUrl: (_) async => throw StateError('should not use default opener'),
      );
      var fallbackCalls = 0;
      String? failedInlineUrl;

      final session = WindowsInlineGeetestSession(
        service: service,
        prepareInline: () async {},
        loadInInlineWebView: (url) async {
          failedInlineUrl = url;
          throw StateError('Inline navigation failed');
        },
        fallbackToBrowser: () async {
          fallbackCalls++;
          // 在回退回调里验证内嵌会话的端口已关闭不可连接（给优雅 close 留 50ms 释放监听 fd）
          if (failedInlineUrl != null) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            final uri = Uri.parse(failedInlineUrl!);
            var refused = false;
            try {
              final client = _directClient();
              try {
                final req = await client.getUrl(uri);
                final resp = await req.close();
                await resp.drain<void>();
              } finally {
                client.close(force: true);
              }
            } on SocketException {
              refused = true;
            } catch (_) {
              refused = true;
            }
            expect(refused, isTrue, reason: '回退浏览器前内嵌会话端口必须已释放');
          }
          return const GeetestBridgeResult.success(
            GeetestTicket(validate: 'v_fb2', seccode: 'v_fb2|jordan'),
          );
        },
      );

      final result = await session
          .run(_challenge)
          .timeout(const Duration(seconds: 5));
      expect(result.isSuccess, isTrue);
      expect(result.ticket?.validate, 'v_fb2');
      expect(fallbackCalls, 1);
      expect(service.hasActiveSession, isFalse);
    });

    test('用户点关闭弹窗 cancel：立即结束 Future 并关端口，绝不回退浏览器', () async {
      final service = WindowsGeetestService(openUrl: (_) async {});
      var fallbackCalls = 0;
      final loadedCompleter = Completer<void>();

      final session = WindowsInlineGeetestSession(
        service: service,
        prepareInline: () async {},
        loadInInlineWebView: (url) async {
          loadedCompleter.complete();
          // 用户不操作滑块，一直挂着，直到外部取消
          await Completer<void>().future;
        },
        fallbackToBrowser: () async {
          fallbackCalls++;
          return const GeetestBridgeResult.cancelled();
        },
      );

      final runFuture = session.run(_challenge);
      await loadedCompleter.future.timeout(const Duration(seconds: 3));
      session.cancel();

      final result = await runFuture.timeout(const Duration(milliseconds: 800));
      expect(result.status, GeetestBridgeStatus.cancelled);
      expect(fallbackCalls, 0);
      expect(service.hasActiveSession, isFalse);
    });

    test('极验页面点「暂不验证」回传 cancel：原样返回取消、关闭端口、不弹浏览器', () async {
      final service = WindowsGeetestService(openUrl: (_) async {});
      var fallbackCalls = 0;

      final session = WindowsInlineGeetestSession(
        service: service,
        prepareInline: () async {},
        loadInInlineWebView: (url) async {
          await _simulateLoopbackCallback(
            url,
            payload: const {'type': 'cancel'},
          );
        },
        fallbackToBrowser: () async {
          fallbackCalls++;
          return const GeetestBridgeResult.cancelled();
        },
      );

      final result = await session
          .run(_challenge)
          .timeout(const Duration(seconds: 5));
      expect(result.status, GeetestBridgeStatus.cancelled);
      expect(fallbackCalls, 0);
      expect(service.hasActiveSession, isFalse);
    });

    test('prepareInline 尚未完成时用户取消：Future 立即完成，迟到准备完成也不加载页面/不弹浏览器', () async {
      final service = WindowsGeetestService(openUrl: (_) async {});
      var fallbackCalls = 0;
      var inlineLoadCalls = 0;

      final session = WindowsInlineGeetestSession(
        service: service,
        prepareInline: () =>
            Future<void>.delayed(const Duration(milliseconds: 300)),
        loadInInlineWebView: (_) async {
          inlineLoadCalls++;
        },
        fallbackToBrowser: () async {
          fallbackCalls++;
          return const GeetestBridgeResult.cancelled();
        },
      );

      final runFuture = session.run(_challenge);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      session.cancel();

      final result = await runFuture.timeout(const Duration(milliseconds: 500));
      expect(result.status, GeetestBridgeStatus.cancelled);
      await Future<void>.delayed(const Duration(milliseconds: 350));
      expect(inlineLoadCalls, 0);
      expect(fallbackCalls, 0);
      expect(service.hasActiveSession, isFalse);
    });

    test('会话完成后重复 cancel 幂等，不误伤随后复用同一 service 的新会话', () async {
      final service = WindowsGeetestService(openUrl: (_) async {});

      final first = WindowsInlineGeetestSession(
        service: service,
        prepareInline: () async {},
        loadInInlineWebView: (url) async {
          await _simulateLoopbackCallback(
            url,
            payload: const {
              'type': 'success',
              'validate': 'v_first',
              'seccode': 'v_first|jordan',
            },
          );
        },
        fallbackToBrowser: () async => const GeetestBridgeResult.cancelled(),
      );
      final r1 = await first
          .run(_challenge)
          .timeout(const Duration(seconds: 5));
      expect(r1.isSuccess, isTrue);

      first.cancel();
      first.cancel();
      expect(first.isSettled, isTrue);

      // 用同一个 service 开启第二次内嵌会话，验证第一次的 cancel 不会误杀它
      final second = WindowsInlineGeetestSession(
        service: service,
        prepareInline: () async {},
        loadInInlineWebView: (url) async {
          await _simulateLoopbackCallback(
            url,
            payload: const {
              'type': 'success',
              'validate': 'v_second',
              'seccode': 'v_second|jordan',
            },
          );
        },
        fallbackToBrowser: () async => const GeetestBridgeResult.cancelled(),
      );
      final r2 = await second
          .run(_challenge)
          .timeout(const Duration(seconds: 5));
      expect(r2.isSuccess, isTrue);
      expect(r2.ticket?.validate, 'v_second');
      expect(service.hasActiveSession, isFalse);
    });
  });
}
