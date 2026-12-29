import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:biting/src/core/constants/bili_constants.dart';
import 'package:biting/src/data/bili/web_login_repository.dart';
import 'package:biting/src/features/login/geetest/geetest_bridge.dart';
import 'package:biting/src/features/login/geetest/geetest_html.dart';
import 'package:biting/src/features/login/geetest/windows_loopback_geetest.dart';
import 'package:flutter_test/flutter_test.dart';

/// 不使用系统代理访问本地回环，避免本机代理软件拦截 127.0.0.1 随机端口。
HttpClient directClient() {
  return HttpClient()..findProxy = (uri) => 'DIRECT';
}

Future<(int status, String body)> httpGet(Uri uri) async {
  final client = directClient();
  try {
    final req = await client.getUrl(uri);
    final resp = await req.close();
    final body = await resp.transform(utf8.decoder).join();
    return (resp.statusCode, body);
  } finally {
    client.close(force: true);
  }
}

void main() {
  const challenge = GeetestChallenge(
    token: 'tok_test_1',
    gt: 'ac597a4506fee079629df5d8b66dd4fe',
    challenge: 'challenge_test_0123456789',
  );

  group('极验 HTML 与回传解析', () {
    test('HTML 使用官方 gt.0.4.9.js 且强制 https: true', () {
      final html = buildAndroidGeetestHtml(challenge);
      expect(html, contains(BiliConstants.geetestScriptUrl));
      expect(html, contains('gt.0.4.9.js'));
      expect(html, contains('https: true'));
      expect(html, contains('new_captcha: true'));
      // B 站 gt 下发 fullpage 无感组件，必须 bind + appendTo 才能触发验证与二次弹窗
      expect(html, contains("product: 'bind'"));
      expect(html, contains("captchaObj.appendTo('#gt_mount')"));
      expect(html, isNot(contains("product: 'popup'")));
      expect(html, contains('BiTingGeetest.postMessage'));
      expect(html, contains('geetest_validate'));
      expect(html, contains('geetest_seccode'));

      final loopHtml = buildLoopbackGeetestHtml(challenge, 'sid_abc');
      expect(loopHtml, contains("'/cb?sid='"));
      expect(loopHtml, contains('sid_abc'));
    });

    test(
      'parseGeetestBridgePayload 对 success/cancel/error/坏 JSON 全部归一化不抛出',
      () {
        final ok = parseGeetestBridgePayload(
          jsonEncode({
            'type': 'success',
            'validate': 'v1',
            'seccode': 'v1|jordan',
          }),
        );
        expect(ok.isSuccess, isTrue);
        expect(ok.ticket!.validate, 'v1');
        expect(ok.ticket!.seccode, 'v1|jordan');

        expect(
          parseGeetestBridgePayload('{"type":"cancel"}').status,
          GeetestBridgeStatus.cancelled,
        );
        expect(
          parseGeetestBridgePayload(
            '{"type":"success","validate":"","seccode":""}',
          ).status,
          GeetestBridgeStatus.error,
        );
        expect(
          parseGeetestBridgePayload('not json').status,
          GeetestBridgeStatus.error,
        );
        expect(
          parseGeetestBridgePayload('{"type":"mystery"}').status,
          GeetestBridgeStatus.error,
        );
      },
    );
  });

  group('WindowsGeetestService 真实 127.0.0.1 回环服务', () {
    test('完整闭环：打开页面 → 伪造 sid 被拒 404 → 正确 sid 回调成功 → 端口立即关闭', () async {
      String? openedUrl;
      final service = WindowsGeetestService(
        openUrl: (url) async {
          openedUrl = url;
        },
      );

      final future = service.start(challenge);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(openedUrl, isNotNull);
      final pageUri = Uri.parse(openedUrl!);
      expect(pageUri.host, '127.0.0.1');
      final realSid = pageUri.queryParameters['sid'];
      expect(realSid, isNotNull);

      // 正常页面可访问
      final (pageStatus, pageHtml) = await httpGet(pageUri);
      expect(pageStatus, 200);
      expect(pageHtml, contains('gt.0.4.9.js'));

      // 错误 sid 请求页面与回调均 404，且回调不终止会话
      final wrongPage = pageUri.replace(queryParameters: {'sid': 'forged_sid'});
      expect((await httpGet(wrongPage)).$1, 404);
      final wrongCb = pageUri.replace(
        path: '/cb',
        queryParameters: {
          'sid': 'forged_sid',
          'payload': jsonEncode({
            'type': 'success',
            'validate': 'evil',
            'seccode': 'evil',
          }),
        },
      );
      expect((await httpGet(wrongCb)).$1, 404);

      var doneAlready = false;
      unawaited(future.then((_) => doneAlready = true));
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(doneAlready, isFalse, reason: '伪造 sid 绝不能完成滑块会话');

      // 携带真实 sid 的成功回调
      final goodCb = pageUri.replace(
        path: '/cb',
        queryParameters: {
          'sid': realSid,
          'payload': jsonEncode({
            'type': 'success',
            'validate': 'v_ok',
            'seccode': 'v_ok|jordan',
          }),
        },
      );
      final (cbStatus, _) = await httpGet(goodCb);
      expect(cbStatus, 200);

      final result = await future;
      expect(result.isSuccess, isTrue);
      expect(result.ticket!.validate, 'v_ok');
      expect(service.hasActiveSession, isFalse);

      // 会话结束后端口立即拒绝连接，证明 HttpServer 已关闭无残留监听
      var refused = false;
      try {
        await httpGet(pageUri);
      } on SocketException {
        refused = true;
      }
      expect(refused, isTrue, reason: '会话结束后本地回环端口必须关闭');
      service.dispose();
    });

    test('用户点暂不验证回传 cancel 立即结束并关闭服务', () async {
      String? openedUrl;
      final service = WindowsGeetestService(
        openUrl: (url) async => openedUrl = url,
      );
      final future = service.start(challenge);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      final uri = Uri.parse(openedUrl!);
      final cb = uri.replace(
        path: '/cb',
        queryParameters: {
          'sid': uri.queryParameters['sid'],
          'payload': '{"type":"cancel"}',
        },
      );
      await httpGet(cb);
      final result = await future;
      expect(result.status, GeetestBridgeStatus.cancelled);
      service.dispose();
    });

    test('cancelActive 与超时自动清理端口，不留下 pending Timer', () async {
      String? openedUrl;
      final service = WindowsGeetestService(
        openUrl: (url) async => openedUrl = url,
      );

      // 1. 主动取消
      final f1 = service.start(challenge);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final uri1 = Uri.parse(openedUrl!);
      service.cancelActive();
      expect((await f1).status, GeetestBridgeStatus.cancelled);
      await expectLater(httpGet(uri1), throwsA(isA<SocketException>()));

      // 2. 超时自动取消
      final f2 = service.start(
        challenge,
        timeout: const Duration(milliseconds: 180),
      );
      final result2 = await f2;
      expect(result2.status, GeetestBridgeStatus.cancelled);
      expect(service.hasActiveSession, isFalse);

      service.dispose();
      service.dispose();
    });

    test('连续 start 两次时自动取消旧会话并关闭旧端口；openUrl 抛异常立即报错不挂起', () async {
      final urls = <String>[];
      var throwOnOpen = false;
      final service = WindowsGeetestService(
        openUrl: (url) async {
          urls.add(url);
          if (throwOnOpen) throw StateError('no browser');
        },
      );

      final f1 = service.start(challenge);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final f2 = service.start(challenge);
      final r1 = await f1;
      expect(
        r1.status,
        GeetestBridgeStatus.cancelled,
        reason: '新会话启动时旧会话必须被取消',
      );
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await expectLater(
        httpGet(Uri.parse(urls[0])),
        throwsA(isA<SocketException>()),
      );

      final goodCb = Uri.parse(urls[1]).replace(
        path: '/cb',
        queryParameters: {
          'sid': Uri.parse(urls[1]).queryParameters['sid'],
          'payload': jsonEncode({
            'type': 'success',
            'validate': 'v2',
            'seccode': 'v2|jordan',
          }),
        },
      );
      await httpGet(goodCb);
      expect((await f2).isSuccess, isTrue);

      throwOnOpen = true;
      final r3 = await service.start(challenge);
      expect(r3.status, GeetestBridgeStatus.error);
      expect(service.hasActiveSession, isFalse);

      service.dispose();
    });
  });
}
