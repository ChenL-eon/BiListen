import 'dart:convert';
import 'dart:io';

import 'package:bilisten/src/app/bilisten_app.dart';
import 'package:bilisten/src/data/bili/bili_client.dart';
import 'package:bilisten/src/data/bili/bili_providers.dart';
import 'package:bilisten/src/data/bili/cookie/cookie_store.dart';
import 'package:bilisten/src/data/bili/web_login_repository.dart';
import 'package:bilisten/src/features/login/geetest/geetest_bridge.dart';
import 'package:bilisten/src/features/login/qr_login_page.dart';
import 'package:bilisten/src/features/login/geetest_launcher.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_bili_adapter.dart';

/// 测试专用 RSA-1024 公钥（仅 UI 链路表单加密使用，不解私钥）。
const String _uiPublicPem = '''
-----BEGIN PUBLIC KEY-----
MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDeIHRcvY3xR5q4H9l+SMq/NHNe
vquq9HMLDhqgAaje04d0tPVpfk+DYY7lx5iReMdzhBKZKhmQ3lHh9ojqLkd7+fst
WW1TgxWnROare+H52b2PEKTyD7YGevp7la3b8hkQkOKNPbyRTlNUkZCFkRl9Dkux
xJ4NFEcye8yNSMqAkQIDAQAB
-----END PUBLIC KEY-----
''';

Map<String, dynamic> _loadJson(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

Future<void> pumpFrames(WidgetTester tester, [int count = 8]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _FakeEnv {
  String? loggedInName;
  int passwordBehavior = 0; // 0=success, 1=-629, 2=status=2 risk
  int smsSendErrorCode = 0;
  int smsLoginErrorCode = 0;
  GeetestBridgeResult geetestResult = const GeetestBridgeResult.success(
    GeetestTicket(validate: 'ui_validate', seccode: 'ui_validate|jordan'),
  );

  int captchaHits = 0;
  int keyHits = 0;
  int countryHits = 0;
  int pwdLoginHits = 0;
  int smsSendHits = 0;
  int smsLoginHits = 0;

  final List<Map<String, String>> pwdForms = [];
  final List<Map<String, String>> smsSendForms = [];
  final List<Map<String, String>> smsLoginForms = [];
  final List<String> openedUrls = [];
}

void main() {
  Future<_FakeEnv> buildEnv(WidgetTester tester) async {
    final env = _FakeEnv();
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
        final nav = _loadJson('test/fixtures/nav.json');
        final cookie = options.headers['Cookie']?.toString() ?? '';
        final hasSession =
            cookie.contains('SESSDATA=PWD_SESS') ||
            cookie.contains('SESSDATA=SMS_SESS');
        if (hasSession && env.loggedInName != null) {
          return jsonResponse({
            'code': 0,
            'data': {
              'isLogin': true,
              'mid': 9527,
              'uname': env.loggedInName,
              'face': '',
              'wbi_img': nav['data']['wbi_img'],
            },
          });
        }
        return jsonResponse(nav);
      }
      if (path.contains('qrcode/generate')) {
        return jsonResponse(_loadJson('test/fixtures/qr_generate.json'));
      }
      if (path.contains('qrcode/poll')) {
        return jsonResponse({
          'code': 0,
          'data': {'code': 86101, 'message': ''},
        });
      }
      if (path == '/x/passport-login/captcha') {
        env.captchaHits++;
        return jsonResponse({
          'code': 0,
          'data': {
            'token': 'token_${env.captchaHits}',
            'type': 'geetest',
            'geetest': {
              'gt': 'ac597a4506fee079629df5d8b66dd4fe',
              'challenge': 'challenge_${env.captchaHits}',
            },
          },
        });
      }
      if (path == '/web/generic/country/list') {
        env.countryHits++;
        return jsonResponse({
          'code': 0,
          'data': {
            'common': [
              {'id': 1, 'cname': '中国大陆', 'country_id': '86'},
              {'id': 2, 'cname': '中国香港', 'country_id': '852'},
            ],
            'others': <Map<String, dynamic>>[],
          },
        });
      }
      if (path == '/x/passport-login/web/key') {
        env.keyHits++;
        return jsonResponse({
          'code': 0,
          'data': {'hash': 'HASH_${env.keyHits}_1234567', 'key': _uiPublicPem},
        });
      }
      if (path == '/x/passport-login/web/login') {
        env.pwdLoginHits++;
        env.pwdForms.add(Uri.splitQueryString(options.data as String));
        expect(
          options.headers['Origin'],
          isNull,
          reason: 'passport 严禁带 Origin',
        );
        if (env.passwordBehavior == 1) {
          return jsonResponse({'code': -629, 'message': '账号或密码错误'});
        }
        if (env.passwordBehavior == 2) {
          return jsonResponse({
            'code': 0,
            'data': {
              'status': 2,
              'message': '本次登录环境存在风险, 需使用手机号进行验证或绑定',
              'url': 'https://passport.bilibili.com/h5-app/passport/risk/verify?tmp_token=UI_TOK',
            },
          });
        }
        return jsonResponse(
          {
            'code': 0,
            'data': {'status': 0},
          },
          setCookies: ['SESSDATA=PWD_SESS; Domain=.bilibili.com; Path=/'],
        );
      }
      if (path == '/x/passport-login/web/sms/send') {
        env.smsSendHits++;
        env.smsSendForms.add(Uri.splitQueryString(options.data as String));
        expect(options.headers['Origin'], isNull);
        if (env.smsSendErrorCode != 0) {
          return jsonResponse({'code': env.smsSendErrorCode, 'message': 'err'});
        }
        return jsonResponse({
          'code': 0,
          'data': {'captcha_key': 'ck_${env.smsSendHits}'},
        });
      }
      if (path == '/x/passport-login/web/login/sms') {
        env.smsLoginHits++;
        env.smsLoginForms.add(Uri.splitQueryString(options.data as String));
        expect(options.headers['Origin'], isNull);
        if (env.smsLoginErrorCode != 0) {
          return jsonResponse({
            'code': env.smsLoginErrorCode,
            'message': 'err',
          });
        }
        return jsonResponse(
          {
            'code': 0,
            'data': {'status': 0, 'is_new': false},
          },
          setCookies: ['SESSDATA=SMS_SESS; Domain=.bilibili.com; Path=/'],
        );
      }
      return jsonResponse({'code': 0, 'data': {}});
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cookieStoreProvider.overrideWithValue(InMemoryCookieStore()),
          biliClientProvider.overrideWith((ref) {
            final client = BiliClient(cookieJar: ref.watch(cookieJarProvider));
            client.dio.httpClientAdapter = adapter;
            return client;
          }),
          geetestTestOverrideProvider.overrideWithValue((
            context,
            ref,
            ch,
          ) async {
            return env.geetestResult;
          }),
          loginExternalUrlOpenerProvider.overrideWithValue((url) async {
            env.openedUrls.add(url);
          }),
        ],
        child: const BiListenApp(),
      ),
    );
    await pumpFrames(tester);
    return env;
  }

  Future<void> openLoginPage(WidgetTester tester) async {
    await tester.tap(find.text('扫码登录'));
    await tester.pump();
    await pumpFrames(tester, 6);
    expect(find.byType(QrLoginPage), findsOneWidget);
  }

  Future<void> tapSegment(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pump();
    await pumpFrames(tester, 5);
  }

  testWidgets('扫码默认主入口，密码/短信懒挂载；全页任何 Tab 都只有唯一 TextButton「取消」', (tester) async {
    final env = await buildEnv(tester);
    await openLoginPage(tester);

    expect(find.text('等待扫码'), findsOneWidget);
    expect(find.byKey(const ValueKey('password_secret_field')), findsNothing);
    expect(find.byKey(const ValueKey('sms_phone_field')), findsNothing);
    expect(env.countryHits, 0, reason: '默认扫码页不应提前拉取冠字码');
    expect(find.widgetWithText(TextButton, '取消'), findsOneWidget);

    await tapSegment(tester, '账号密码');
    expect(find.byKey(const ValueKey('password_secret_field')), findsOneWidget);
    expect(find.widgetWithText(TextButton, '取消'), findsOneWidget);

    await tapSegment(tester, '短信验证码');
    expect(find.byKey(const ValueKey('sms_phone_field')), findsOneWidget);
    expect(find.widgetWithText(TextButton, '取消'), findsOneWidget);

    await tapSegment(tester, '扫码登录');
    expect(find.text('等待扫码'), findsOneWidget);
    expect(find.widgetWithText(TextButton, '取消'), findsOneWidget);
  });

  testWidgets('账号密码登录：错误提示与密码框清空 → 滑块取消不发请求 → 重试成功登录回首页', (tester) async {
    final env = await buildEnv(tester);
    await openLoginPage(tester);
    await tapSegment(tester, '账号密码');

    // 1. 密码错误 (-629)
    env.passwordBehavior = 1;
    await tester.enterText(
      find.byKey(const ValueKey('password_username_field')),
      'user@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('password_secret_field')),
      'WrongSecret!123',
    );
    await tester.tap(find.byKey(const ValueKey('password_submit_button')));
    await pumpFrames(tester, 10);

    expect(find.text('账号或密码错误，请核对后重试'), findsOneWidget);
    final pwdFieldAfterError = tester.widget<TextField>(
      find.byKey(const ValueKey('password_secret_field')),
    );
    expect(
      pwdFieldAfterError.controller!.text,
      isEmpty,
      reason: '提交后密码必须从输入框清空',
    );
    expect(find.byType(QrLoginPage), findsOneWidget);
    expect(env.pwdLoginHits, 1);
    expect(env.pwdForms[0]['token'], 'token_1');

    // 2. 用户取消滑块：不发密码登录请求，captcha 不复用旧 token
    env.geetestResult = const GeetestBridgeResult.cancelled();
    await tester.enterText(
      find.byKey(const ValueKey('password_secret_field')),
      'AnotherPass',
    );
    await tester.tap(find.byKey(const ValueKey('password_submit_button')));
    await pumpFrames(tester, 10);
    expect(env.pwdLoginHits, 1, reason: '取消滑块时绝不能提交密码登录');
    expect(env.captchaHits, 2, reason: '每次点击登录必须现取新 captcha');

    // 3. 第三次成功：web/key 每次现取、拿到 Set-Cookie 后刷新昵称并 pop 回首页
    env.passwordBehavior = 0;
    env.loggedInName = '密码登录用户';
    env.geetestResult = const GeetestBridgeResult.success(
      GeetestTicket(validate: 'v3', seccode: 'v3|jordan'),
    );
    await tester.enterText(
      find.byKey(const ValueKey('password_secret_field')),
      'RightPass!456',
    );
    await tester.tap(find.byKey(const ValueKey('password_submit_button')));
    await pumpFrames(tester, 14);

    expect(env.keyHits, 2, reason: '每次真正提交密码时现取公钥（滑块取消未消耗 key）');
    expect(env.pwdLoginHits, 2);
    expect(
      env.pwdForms[1]['token'],
      'token_3',
      reason: '提交必须携带本次新 captcha 的 token',
    );
    expect(find.byType(QrLoginPage), findsNothing, reason: '登录成功应自动 pop 登录页');
    expect(find.text('密码登录用户'), findsWidgets);
  });

  testWidgets('密码登录 status=2 风险分支：留在登录页，绝不自动打开 URL，用户点击才打开且可一键回扫码', (
    tester,
  ) async {
    final env = await buildEnv(tester);
    await openLoginPage(tester);
    await tapSegment(tester, '账号密码');

    env.passwordBehavior = 2;
    await tester.enterText(
      find.byKey(const ValueKey('password_username_field')),
      'risk@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('password_secret_field')),
      'RiskPass',
    );
    await tester.tap(find.byKey(const ValueKey('password_submit_button')));
    await pumpFrames(tester, 10);

    expect(
      find.byKey(const ValueKey('login_risk_notice_card')),
      findsOneWidget,
    );
    expect(find.textContaining('本次登录环境存在风险'), findsOneWidget);
    expect(
      find.byType(QrLoginPage),
      findsOneWidget,
      reason: '风险二次验证绝不能当作登录成功 pop',
    );
    expect(env.openedUrls, isEmpty, reason: '绝不能在未点击时自动打开 data.url');

    final openBtn = find.text('打开官方验证页');
    if (openBtn.evaluate().isNotEmpty) {
      await tester.ensureVisible(openBtn);
      await tester.pump();
      await tester.tap(openBtn);
      await pumpFrames(tester, 4);
      expect(env.openedUrls, [
        'https://passport.bilibili.com/h5-app/passport/risk/verify?tmp_token=UI_TOK',
      ]);
    }

    final backToQr = find.widgetWithText(FilledButton, '改用扫码登录');
    await tester.ensureVisible(backToQr);
    await tester.pump();
    await tester.tap(backToQr);
    await pumpFrames(tester, 4);
    expect(find.byKey(const ValueKey('login_risk_notice_card')), findsNothing);
    expect(find.text('等待扫码'), findsOneWidget);
  });

  testWidgets('短信登录：发送成功 60s 倒计时 → 错误码 1006 提示 → 重试成功且不重复滑块', (tester) async {
    final env = await buildEnv(tester);
    await openLoginPage(tester);
    await tapSegment(tester, '短信验证码');
    expect(env.countryHits, 1);

    await tester.enterText(
      find.byKey(const ValueKey('sms_phone_field')),
      '13800138000',
    );
    await tester.tap(find.byKey(const ValueKey('sms_send_code_button')));
    await pumpFrames(tester, 4);

    expect(env.smsSendHits, 1);
    expect(env.smsSendForms.single['cid'], '1');
    expect(env.smsSendForms.single['tel'], '13800138000');
    expect(find.text('60s 后重发'), findsOneWidget);
    expect(find.text('验证码已发送，请在 5 分钟内填写完成登录'), findsOneWidget);

    // 推进 1 秒，验证倒计时按秒递减
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('59s 后重发'), findsOneWidget);

    // 倒计时未结束按钮禁用，不能重复发送
    final sendBtnWidget = tester.widget<FilledButton>(
      find.byKey(const ValueKey('sms_send_code_button')),
    );
    expect(sendBtnWidget.onPressed, isNull);

    // 错误验证码 1006
    env.smsLoginErrorCode = 1006;
    await tester.enterText(
      find.byKey(const ValueKey('sms_code_field')),
      '111111',
    );
    await tester.tap(find.byKey(const ValueKey('sms_submit_button')));
    await pumpFrames(tester, 8);
    expect(find.text('短信验证码不正确，请核对后重试'), findsOneWidget);
    expect(env.captchaHits, 1, reason: '短信验证码登录步骤不需要重复极验滑块');

    // 正确验证码登录成功
    env.smsLoginErrorCode = 0;
    env.loggedInName = '短信登录用户';
    await tester.enterText(
      find.byKey(const ValueKey('sms_code_field')),
      '246810',
    );
    await tester.tap(find.byKey(const ValueKey('sms_submit_button')));
    await pumpFrames(tester, 16);

    expect(env.smsLoginHits, 2);
    expect(env.smsLoginForms[1]['code'], '246810');
    expect(env.smsLoginForms[1]['captcha_key'], 'ck_1');
    expect(env.smsLoginForms[1]['cid'], '1');
    expect(env.captchaHits, 1);
    expect(find.byType(QrLoginPage), findsNothing);
    expect(find.text('短信登录用户'), findsWidgets);
  });

  testWidgets('手机号变更后旧 captcha_key 不可复用；倒计时未结束时退出登录页无孤儿 Timer', (tester) async {
    final env = await buildEnv(tester);
    await openLoginPage(tester);
    await tapSegment(tester, '短信验证码');

    await tester.enterText(
      find.byKey(const ValueKey('sms_phone_field')),
      '13800138000',
    );
    await tester.tap(find.byKey(const ValueKey('sms_send_code_button')));
    await pumpFrames(tester, 10);
    expect(env.smsSendHits, 1);

    // 改手机号后用旧 captcha_key 提交 → 本地拦截不发请求
    await tester.enterText(
      find.byKey(const ValueKey('sms_phone_field')),
      '13900139000',
    );
    await tester.enterText(
      find.byKey(const ValueKey('sms_code_field')),
      '123456',
    );
    await tester.tap(find.byKey(const ValueKey('sms_submit_button')));
    await pumpFrames(tester, 6);
    expect(env.smsLoginHits, 0);
    expect(find.text('手机号或国家/地区已变更，请重新获取短信验证码'), findsOneWidget);

    // 倒计时还剩 50 秒时直接取消关闭页面，之后推进 120s 绝不能再发请求或触发 pending Timer
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(QrLoginPage), findsNothing);
    await tester.pump(const Duration(seconds: 120));
    expect(env.smsSendHits, 1);
    expect(env.smsLoginHits, 0);
  });
}
