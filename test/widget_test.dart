import 'dart:convert';
import 'dart:io';

import 'package:bilisten/src/app/bilisten_app.dart';
import 'package:bilisten/src/data/bili/bili_client.dart';
import 'package:bilisten/src/data/bili/bili_providers.dart';
import 'package:bilisten/src/data/bili/cookie/cookie_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_bili_adapter.dart';

void main() {
  Map<String, dynamic> loadJson(String path) => Map<String, dynamic>.from(
    jsonDecode(File(path).readAsStringSync()) as Map,
  );

  Widget buildTestApp(FakeHttpClientAdapter adapter, {CookieStore? store}) {
    return ProviderScope(
      overrides: [
        cookieStoreProvider.overrideWithValue(store ?? InMemoryCookieStore()),
        biliClientProvider.overrideWith((ref) {
          final client = BiliClient(cookieJar: ref.watch(cookieJarProvider));
          client.dio.httpClientAdapter = adapter;
          return client;
        }),
      ],
      child: const BiListenApp(),
    );
  }

  testWidgets('启动进入游客模式，搜索视频显示清洗后的标题并点开分 P 选集详情', (tester) async {
    final searchFixture = loadJson('test/fixtures/search.json');
    (searchFixture['data']['result'] as List).first['title'] =
        '<em class="keyword">安和桥</em> 纯享版';
    final viewFixture = loadJson('test/fixtures/view.json');

    final adapter = FakeHttpClientAdapter((options) async {
      final path = options.uri.path;
      if (options.uri.host == 'www.bilibili.com') {
        return rawResponse(
          '<html/>',
          setCookies: ['buvid3=TEST_B3; Domain=.bilibili.com; Path=/'],
        );
      }
      if (path.contains('/finger/spi')) {
        return jsonResponse({
          'code': 0,
          'data': {'b_4': 'TEST_B4'},
        });
      }
      if (path.contains('/nav')) {
        return jsonResponse(loadJson('test/fixtures/nav.json'));
      }
      if (path.contains('/wbi/search/type')) {
        return jsonResponse(searchFixture);
      }
      if (path.contains('/wbi/view')) {
        return jsonResponse(viewFixture);
      }
      return jsonResponse({'code': 0, 'data': {}});
    });

    await tester.pumpWidget(buildTestApp(adapter));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('当前：游客模式'), findsOneWidget);
    expect(find.text('扫码登录'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '安和桥');
    await tester.tap(find.widgetWithText(FilledButton, '搜索'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('安和桥 纯享版'), findsOneWidget);
    expect(find.textContaining('<em'), findsNothing);

    // 点开搜索结果 -> 显示详情 bottom sheet 与分 P 列表
    await tester.tap(find.text('安和桥 纯享版'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('分 P'), findsOneWidget);
    expect(find.text('1. 001. 安和桥 - 宋冬野'), findsOneWidget);
  });

  testWidgets('搜索风控 -1001 与正常空结果在 UI 上区分展示', (tester) async {
    var mode = 'risk';
    final adapter = FakeHttpClientAdapter((options) async {
      if (options.uri.host == 'www.bilibili.com') {
        return rawResponse(
          '<html/>',
          setCookies: ['buvid3=B3; Domain=.bilibili.com; Path=/'],
        );
      }
      if (options.uri.path.contains('/nav')) {
        return jsonResponse(loadJson('test/fixtures/nav.json'));
      }
      if (options.uri.path.contains('/wbi/search/type')) {
        if (mode == 'risk') {
          return jsonResponse({
            'code': 0,
            'data': {'v_voucher': 'blocked'},
          });
        }
        return jsonResponse({
          'code': 0,
          'data': {'result': [], 'numPages': 0, 'page': 1},
        });
      }
      return jsonResponse({'code': 0, 'data': {}});
    });

    await tester.pumpWidget(buildTestApp(adapter));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    await tester.enterText(find.byType(TextField), '风控词');
    await tester.tap(find.widgetWithText(FilledButton, '搜索'));
    // 风控重试有 600ms 延迟，推进虚拟时钟完成重试
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('搜索被风控，请稍后再试'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);

    mode = 'empty';
    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('没有找到相关视频稿件'), findsOneWidget);
  });

  testWidgets('扫码页生成二维码、展示等待/已扫码状态，关闭页面后立即取消轮询不留孤儿 Timer', (tester) async {
    var pollHits = 0;
    var pollBehavior = 86101;
    final adapter = FakeHttpClientAdapter((options) async {
      final path = options.uri.path;
      if (options.uri.host == 'www.bilibili.com') {
        return rawResponse(
          '<html/>',
          setCookies: ['buvid3=B3; Domain=.bilibili.com; Path=/'],
        );
      }
      if (path.contains('/finger/spi')) {
        return jsonResponse({
          'code': 0,
          'data': {'b_4': 'B4'},
        });
      }
      if (path.contains('/nav')) {
        final nav = loadJson('test/fixtures/nav.json');
        if (pollBehavior == -99) {
          return jsonResponse({
            'code': 0,
            'data': {
              'isLogin': true,
              'mid': 42,
              'uname': '扫码登录用户',
              'face': '',
              'wbi_img': nav['data']['wbi_img'],
            },
          });
        }
        return jsonResponse(nav);
      }
      if (path.contains('qrcode/generate')) {
        return jsonResponse(loadJson('test/fixtures/qr_generate.json'));
      }
      if (path.contains('qrcode/poll')) {
        pollHits++;
        return jsonResponse({
          'code': 0,
          'data': {'code': pollBehavior, 'message': ''},
        });
      }
      return jsonResponse({'code': 0, 'data': {}});
    });

    await tester.pumpWidget(buildTestApp(adapter));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    // 进入扫码登录页
    await tester.tap(find.text('扫码登录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('扫码登录'), findsWidgets);
    expect(find.text('等待扫码'), findsOneWidget);
    expect(pollHits, 1);

    // 改为「已扫码待确认」并推进 2s 轮询间隔
    pollBehavior = 86090;
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('已扫码，请在手机上确认'), findsOneWidget);
    expect(pollHits, 2);

    // 点「取消」关闭扫码页
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('当前：游客模式'), findsOneWidget);
    final hitsAtClose = pollHits;
    // 推进 10 秒，若存在孤儿 Timer 会继续发起 poll
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();
    expect(pollHits, hitsAtClose, reason: '退出扫码页后绝不能再发起任何后台轮询');
  });

  testWidgets('完整扫码登录成功 -> 首页显示昵称头像与退出按钮 -> 本地登出回游客', (tester) async {
    var shouldSucceed = false;
    var hasSessionCookie = false;
    final adapter = FakeHttpClientAdapter((options) async {
      final path = options.uri.path;
      if (options.uri.host == 'www.bilibili.com') {
        return rawResponse(
          '<html/>',
          setCookies: ['buvid3=B3; Domain=.bilibili.com; Path=/'],
        );
      }
      if (path.contains('/finger/spi')) {
        return jsonResponse({
          'code': 0,
          'data': {'b_4': 'B4'},
        });
      }
      if (path.contains('/nav')) {
        final nav = loadJson('test/fixtures/nav.json');
        if (shouldSucceed && hasSessionCookie) {
          return jsonResponse({
            'code': 0,
            'data': {
              'isLogin': true,
              'mid': 10001,
              'uname': '网易云外的听歌人',
              'face': '',
              'wbi_img': nav['data']['wbi_img'],
            },
          });
        }
        return jsonResponse(nav);
      }
      if (path.contains('qrcode/generate')) {
        return jsonResponse(loadJson('test/fixtures/qr_generate.json'));
      }
      if (path.contains('qrcode/poll')) {
        if (shouldSucceed) {
          return jsonResponse(
            {
              'code': 0,
              'data': {'code': 0, 'message': '登录成功'},
            },
            setCookies: [
              'SESSDATA=E2E_SESS_DATA; Domain=.bilibili.com; Path=/; Expires=Sun, 06 Nov 2044 08:49:37 GMT',
            ],
          );
        }
        return jsonResponse({
          'code': 0,
          'data': {'code': 86101},
        });
      }
      return jsonResponse({'code': 0, 'data': {}});
    });

    // 持久化验证：使用真实 CookieJar 逻辑 + InMemoryCookieStore 模拟重启
    final store = InMemoryCookieStore();
    await tester.pumpWidget(buildTestApp(adapter, store: store));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.text('扫码登录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('等待扫码'), findsOneWidget);

    shouldSucceed = true;
    hasSessionCookie = true;
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('网易云外的听歌人'), findsOneWidget);
    expect(find.textContaining('已登录'), findsOneWidget);
    expect(find.text('退出登录'), findsOneWidget);

    // 退出登录后回到游客
    await tester.tap(find.text('退出登录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('当前：游客模式'), findsOneWidget);
  });
}
