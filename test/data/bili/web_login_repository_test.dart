import 'dart:convert';

import 'package:bilisten/src/core/constants/bili_constants.dart';
import 'package:bilisten/src/core/error/bili_exception.dart';
import 'package:bilisten/src/data/bili/login_password_crypto.dart';
import 'package:bilisten/src/data/bili/web_login_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_bili_adapter.dart';

/// 测试专用 RSA-1024 密钥向量（本地随机生成，非任何真实账号凭证）。
const String kTestPublicPem = '''
-----BEGIN PUBLIC KEY-----
MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDeIHRcvY3xR5q4H9l+SMq/NHNe
vquq9HMLDhqgAaje04d0tPVpfk+DYY7lx5iReMdzhBKZKhmQ3lHh9ojqLkd7+fst
WW1TgxWnROare+H52b2PEKTyD7YGevp7la3b8hkQkOKNPbyRTlNUkZCFkRl9Dkux
xJ4NFEcye8yNSMqAkQIDAQAB
-----END PUBLIC KEY-----
''';

final BigInt _testN = BigInt.parse(
  'DE20745CBD8DF1479AB81FD97E48CABF34735EBEABAAF4730B0E1AA001A8DED38774B4F5697E4F83618EE5C7989178C7738412992A1990DE51E1F688EA2E477BF9FB2D596D538315A744E6AB7BE1F9D9BD8F10A4F20FB6067AFA7B95ADDBF2191090E28D3DBC914E535491908591197D0E4BB1C49E0D1447327BCC8D48CA8091',
  radix: 16,
);
final BigInt _testD = BigInt.parse(
  '08AD3BDE638927E3A4278D16F1D7E61391F8EFBA82FA2A9253DC392E06E291D1B178DD98B8863694EB3AA9BF22368C813E01EAB810ECEEBBC077132A45FB88CF3C5339C7666F7DD200EACEA790DF2896B62F10C29CC528F02A871B86F20D716BEB1E34F02EBF29F0E0356283D098D7BCD0292ED8B34866B0B756436812C809',
  radix: 16,
);

BigInt _bytesToBigInt(List<int> bytes) {
  var acc = BigInt.zero;
  for (final b in bytes) {
    acc = (acc << 8) | BigInt.from(b);
  }
  return acc;
}

/// 用私钥指数 d 对密文做 `modPow` 解包 PKCS#1 v1.5 结构，返回解密出的 UTF-8 原文。
/// 若底层误用 OAEP 或非 PKCS1 填充，第 0/1 字节或分隔符断言会直接失败。
String rsaPkcs1DecryptBase64(String base64Cipher) {
  final cipherBytes = base64Decode(base64Cipher);
  expect(cipherBytes.length, 128, reason: 'RSA-1024 密文块长度固定 128 字节');
  final m = _bytesToBigInt(cipherBytes).modPow(_testD, _testN);

  var tmp = m;
  final reversed = <int>[];
  while (tmp > BigInt.zero) {
    reversed.add((tmp & BigInt.from(0xff)).toInt());
    tmp = tmp >> 8;
  }
  final padded = List<int>.filled(128, 0);
  for (var i = 0; i < reversed.length; i++) {
    padded[127 - i] = reversed[i];
  }

  expect(padded[0], 0x00, reason: 'PKCS#1 v1.5 首字节必须为 0x00');
  expect(padded[1], 0x02, reason: 'PKCS#1 v1.5 加密块第二字节必须为 0x02（非 OAEP）');
  var sep = -1;
  for (var i = 2; i < padded.length; i++) {
    if (padded[i] == 0x00) {
      sep = i;
      break;
    }
    expect(padded[i], isNot(0), reason: 'PS 填充段不允许出现零字节');
  }
  expect(sep, greaterThanOrEqualTo(10), reason: 'PS 随机填充至少 8 字节');
  return utf8.decode(padded.sublist(sep + 1));
}

const GeetestChallenge kChallenge = GeetestChallenge(
  token: 'tok_0123456789abcdef',
  gt: 'ac597a4506fee079629df5d8b66dd4fe',
  challenge: 'chal_0123456789abcdef0123456789ab',
);
const GeetestTicket kTicket = GeetestTicket(
  validate: 'val_from_geetest',
  seccode: 'val_from_geetest|jordan',
);

void main() {
  group('RSA 密码加密与 form 编码', () {
    test('RSA 使用 PKCS#1 v1.5 加密 hash+password（私钥 modPow 解包铁证）且随机填充不重复', () {
      const hash = 'a1b2c3d4e5f6g7h8';
      const rawPassword = ' MyPass+中文&=1 ';
      final enc1 = encryptBiliLoginPassword(
        password: rawPassword,
        hash: hash,
        publicKeyPem: kTestPublicPem,
      );
      final enc2 = encryptBiliLoginPassword(
        password: rawPassword,
        hash: hash,
        publicKeyPem: kTestPublicPem,
      );
      expect(enc1, isNot(equals(enc2)), reason: 'PKCS1 随机填充使每次密文不同');
      expect(rsaPkcs1DecryptBase64(enc1), '$hash$rawPassword');
    });

    test('明文超过 RSA-1024 PKCS1 上限或公钥非法时抛友好 BiliApiException 且不泄露密码', () {
      final tooLong = 'p' * 120;
      expect(
        () => encryptBiliLoginPassword(
          password: tooLong,
          hash: '0123456789abcdef',
          publicKeyPem: kTestPublicPem,
        ),
        throwsA(
          isA<BiliApiException>().having(
            (e) => e.message.contains(tooLong),
            'leaksPassword',
            isFalse,
          ),
        ),
      );
      expect(
        () => encryptBiliLoginPassword(
          password: 'abc',
          hash: '0123456789abcdef',
          publicKeyPem: 'not a pem',
        ),
        throwsA(isA<BiliApiException>()),
      );
    });

    test('postFormEnvelope 发出原始 form-urlencoded 字符串，桌面 UA + passport Referer + 无 Origin', () async {
      RequestOptions? captured;
      String? capturedBody;
      final adapter = FakeHttpClientAdapter((options) async {
        captured = options;
        capturedBody = options.data as String?;
        return jsonResponse({
          'code': 0,
          'data': {'ok': true},
        });
      });
      final client = buildFakeClient(adapter);
      final env = await client.postFormEnvelope(
        '${BiliConstants.passportBase}/test-form',
        {'a': 'hello world+1=&中文', 'b': 'x/y+z=='},
      );
      expect(env['code'], 0);
      expect(captured!.method, 'POST');
      expect(
        captured!.headers[Headers.contentTypeHeader],
        contains('application/x-www-form-urlencoded'),
      );
      expect(captured!.headers['User-Agent'], BiliConstants.mediaUa);
      expect(captured!.headers['Referer'], BiliConstants.passportLoginUrl);
      expect(captured!.headers['Origin'], isNull);
      expect(
        capturedBody,
        isNot(contains('hello world')),
        reason: '空格须编码为 + 而非原样裸空格',
      );
      final decoded = Uri.splitQueryString(capturedBody!);
      expect(decoded['a'], 'hello world+1=&中文');
      expect(decoded['b'], 'x/y+z==');
    });
  });

  group('WebLoginRepository 密码登录协议与安全', () {
    test(
      'fetchCaptcha 仅接受 geetest，非 geetest 抛 UnsupportedCaptchaException',
      () async {
        var type = 'geetest';
        final adapter = FakeHttpClientAdapter((options) async {
          return jsonResponse({
            'code': 0,
            'data': {
              'type': type,
              'token': 'tok_abc',
              'geetest': {'gt': 'gt_123', 'challenge': 'ch_456'},
            },
          });
        });
        final repo = WebLoginRepository(buildFakeClient(adapter));
        final c = await repo.fetchCaptcha();
        expect(c.token, 'tok_abc');
        expect(c.gt, 'gt_123');
        expect(c.challenge, 'ch_456');
        expect(adapter.requests.last.headers['Origin'], isNull);

        type = 'something_else';
        expect(
          () => repo.fetchCaptcha(),
          throwsA(isA<UnsupportedCaptchaException>()),
        );
      },
    );

    test(
      '密码登录成功：现取公钥、密文解密等于 hash+password、Cookie 入 Jar 且不请求 data.url',
      () async {
        final bodies = <Map<String, String>>[];
        var keyHits = 0;
        final adapter = FakeHttpClientAdapter((options) async {
          final path = options.uri.path;
          if (path == '/x/passport-login/web/key') {
            keyHits++;
            return jsonResponse({
              'code': 0,
              'data': {'hash': 'HASH_16_CHARS', 'key': kTestPublicPem},
            });
          }
          if (path == '/x/passport-login/web/login') {
            bodies.add(Uri.splitQueryString(options.data as String));
            return jsonResponse(
              {
                'code': 0,
                'data': {
                  'status': 0,
                  'url':
                      'https://passport.bilibili.com/crossDomain?SESSDATA=HACK',
                },
              },
              setCookies: [
                'SESSDATA=NEW_REAL_SESS; Domain=.bilibili.com; Path=/',
                'DedeUserID=7788; Domain=.bilibili.com; Path=/',
              ],
            );
          }
          return jsonResponse({'code': 0, 'data': {}});
        });
        final client = buildFakeClient(adapter);
        final repo = WebLoginRepository(client);

        final outcome = await repo.loginWithPassword(
          username: '  user@example.com  ',
          password: '  SpaceAround  ',
          challenge: kChallenge,
          ticket: kTicket,
        );

        expect(outcome.isSuccess, isTrue);
        expect(keyHits, 1);
        expect(client.cookieJar.valueOf('SESSDATA'), 'NEW_REAL_SESS');
        expect(client.cookieJar.valueOf('DedeUserID'), '7788');
        expect(
          adapter.requests.length,
          2,
          reason: '只应请求 web/key 与 web/login，绝不请求 data.url',
        );
        final form = bodies.single;
        expect(form['username'], 'user@example.com');
        expect(form['source'], 'main_web');
        expect(form['keep'], '0');
        expect(form['token'], kChallenge.token);
        expect(form['challenge'], kChallenge.challenge);
        expect(form['validate'], kTicket.validate);
        expect(form['seccode'], kTicket.seccode);
        expect(
          rsaPkcs1DecryptBase64(form['password']!),
          'HASH_16_CHARS  SpaceAround  ',
        );
      },
    );

    test('公钥与 captcha 禁止跨次缓存：连续两次登录各自现取新 hash 与新 captcha', () async {
      var keySeq = 0;
      final usedHashes = <String>[];
      final adapter = FakeHttpClientAdapter((options) async {
        if (options.uri.path == '/x/passport-login/web/key') {
          keySeq++;
          return jsonResponse({
            'code': 0,
            'data': {'hash': 'HASH_ROUND_$keySeq', 'key': kTestPublicPem},
          });
        }
        final form = Uri.splitQueryString(options.data as String);
        final plain = rsaPkcs1DecryptBase64(form['password']!);
        usedHashes.add(plain.substring(0, plain.indexOf('SUFFIX')));
        return jsonResponse(
          {
            'code': 0,
            'data': {'status': 0},
          },
          setCookies: ['SESSDATA=S$keySeq; Domain=.bilibili.com; Path=/'],
        );
      });
      final repo = WebLoginRepository(buildFakeClient(adapter));

      await repo.loginWithPassword(
        username: 'u',
        password: 'SUFFIX1',
        challenge: kChallenge,
        ticket: kTicket,
      );
      await repo.loginWithPassword(
        username: 'u',
        password: 'SUFFIX2',
        challenge: const GeetestChallenge(
          token: 'tok_2',
          gt: 'g',
          challenge: 'c_2',
        ),
        ticket: kTicket,
      );

      expect(keySeq, 2);
      expect(usedHashes, ['HASH_ROUND_1', 'HASH_ROUND_2']);
    });

    test(
      'code=0 但 data.status=2 判风险分支：即使有旧 SESSDATA 也不成功，不请求 URL，非官方链接置空',
      () async {
        var mode = 'officialUrl';
        var hitUrls = <String>[];
        final adapter = FakeHttpClientAdapter((options) async {
          hitUrls.add(options.uri.toString());
          if (options.uri.path == '/x/passport-login/web/key') {
            return jsonResponse({
              'code': 0,
              'data': {'hash': '0123456789abcdef', 'key': kTestPublicPem},
            });
          }
          final url = switch (mode) {
            'evilHost' => 'https://evil.example.com/steal',
            'userInfoTrick' =>
              'https://passport.bilibili.com@evil.example.com/x',
            'javascript' => 'javascript:alert(1)',
            _ => 'https://passport.bilibili.com/h5-app/passport/risk/verify?tmp_token=T_SECRET',
          };
          return jsonResponse({
            'code': 0,
            'data': {
              'status': 2,
              'message': '本次登录环境存在风险, 需使用手机号进行验证或绑定',
              'url': url,
            },
          });
        });
        final client = buildFakeClient(adapter);
        await client.cookieJar.putManual('SESSDATA', 'PRE_EXISTING_COOKIE');
        final repo = WebLoginRepository(client);

        for (final m in [
          'officialUrl',
          'evilHost',
          'userInfoTrick',
          'javascript',
        ]) {
          mode = m;
          final outcome = await repo.loginWithPassword(
            username: 'u@b.com',
            password: 'Secret',
            challenge: kChallenge,
            ticket: kTicket,
          );
          expect(outcome.isSuccess, isFalse, reason: m);
          expect(outcome.type, WebLoginOutcomeType.riskVerification);
          expect(outcome.riskMessage, contains('风险'));
          if (m == 'officialUrl') {
            expect(outcome.safeVerifyUrl, isNotNull);
            expect(
              outcome.safeVerifyUrl,
              startsWith('https://passport.bilibili.com/'),
            );
          } else {
            expect(outcome.safeVerifyUrl, isNull, reason: '非官方域名必须置空 ($m)');
          }
        }
        expect(
          hitUrls.length,
          8,
          reason: '每次只有 key + login 共 2 次请求，绝不自动拉取验证 URL',
        );
        expect(hitUrls.where((u) => u.contains('risk/verify')), isEmpty);
      },
    );

    test('code=0 但未下发 SESSDATA 时不算成功', () async {
      final adapter = FakeHttpClientAdapter((options) async {
        if (options.uri.path.endsWith('/web/key')) {
          return jsonResponse({
            'code': 0,
            'data': {'hash': '0123456789abcdef', 'key': kTestPublicPem},
          });
        }
        return jsonResponse({
          'code': 0,
          'data': {'status': 0},
        });
      });
      final repo = WebLoginRepository(buildFakeClient(adapter));
      expect(
        () => repo.loginWithPassword(
          username: 'a',
          password: 'b',
          challenge: kChallenge,
          ticket: kTicket,
        ),
        throwsA(isA<BiliApiException>()),
      );
    });

    test('空账号或密码本地拦截不发 HTTP；错误码映射不含账号密码敏感信息', () async {
      var hits = 0;
      var errorCode = -629;
      final adapter = FakeHttpClientAdapter((options) async {
        hits++;
        if (options.uri.path.endsWith('/web/key')) {
          return jsonResponse({
            'code': 0,
            'data': {'hash': '0123456789abcdef', 'key': kTestPublicPem},
          });
        }
        return jsonResponse({
          'code': errorCode,
          'message': 'raw msg should not leak inputs',
        });
      });
      final repo = WebLoginRepository(buildFakeClient(adapter));

      expect(
        () => repo.loginWithPassword(
          username: '   ',
          password: 'pwd',
          challenge: kChallenge,
          ticket: kTicket,
        ),
        throwsA(isA<BiliApiException>()),
      );
      expect(hits, 0);

      final cases = <int, String>{
        -629: '账号或密码错误',
        -662: '超时',
        -105: '滑块验证已失效',
        2400: '滑块凭证已失效',
      };
      for (final entry in cases.entries) {
        errorCode = entry.key;
        try {
          await repo.loginWithPassword(
            username: 'secretUser',
            password: 'TopSecretPwd123',
            challenge: kChallenge,
            ticket: kTicket,
          );
          fail('should throw');
        } on BiliApiException catch (e) {
          expect(e.message, contains(entry.value));
          expect(e.message, isNot(contains('secretUser')));
          expect(e.message, isNot(contains('TopSecretPwd123')));
        }
      }
    });
  });

  group('WebLoginRepository 短信与国家码', () {
    test(
      'sendSmsCode 的 cid 传 country.id（1）而非 country_id（86），返回 captcha_key',
      () async {
        Map<String, String>? sentForm;
        final adapter = FakeHttpClientAdapter((options) async {
          sentForm = Uri.splitQueryString(options.data as String);
          return jsonResponse({
            'code': 0,
            'data': {'captcha_key': 'captcha_key_abc'},
          });
        });
        final repo = WebLoginRepository(buildFakeClient(adapter));
        final key = await repo.sendSmsCode(
          country: SmsCountry.chinaMainland,
          phone: '13800138000',
          challenge: kChallenge,
          ticket: kTicket,
        );
        expect(key, 'captcha_key_abc');
        expect(sentForm!['cid'], '1');
        expect(sentForm!['cid'], isNot('86'));
        expect(sentForm!['tel'], '13800138000');
        expect(sentForm!['source'], 'main_web');
        expect(sentForm!['token'], kChallenge.token);
        expect(sentForm!['validate'], kTicket.validate);
        expect(sentForm!.containsKey('password'), isFalse);
      },
    );

    test('loginWithSms 使用 captcha_key 登录且不重复传滑块参数', () async {
      Map<String, String>? form;
      final adapter = FakeHttpClientAdapter((options) async {
        form = Uri.splitQueryString(options.data as String);
        return jsonResponse(
          {
            'code': 0,
            'data': {'is_new': false, 'status': 0},
          },
          setCookies: ['SESSDATA=SMS_SESS; Domain=.bilibili.com; Path=/'],
        );
      });
      final client = buildFakeClient(adapter);
      final repo = WebLoginRepository(client);
      final out = await repo.loginWithSms(
        country: SmsCountry.chinaMainland,
        phone: '13800138000',
        code: '246810',
        captchaKey: 'captcha_key_abc',
      );
      expect(out.isSuccess, isTrue);
      expect(form!['cid'], '1');
      expect(form!['tel'], '13800138000');
      expect(form!['code'], '246810');
      expect(form!['captcha_key'], 'captcha_key_abc');
      expect(form!.containsKey('password'), isFalse);
      expect(form!.containsKey('validate'), isFalse);
    });

    test('短信错误码 1002/1003/1006/1007/86203 映射友好且不泄露手机号与验证码', () async {
      var code = 1006;
      final adapter = FakeHttpClientAdapter((options) async {
        return jsonResponse({'code': code, 'message': 'server msg'});
      });
      final repo = WebLoginRepository(buildFakeClient(adapter));
      const expected = {
        1002: '手机号格式不正确',
        1003: '验证码已发送',
        1006: '短信验证码不正确',
        1007: '短信验证码已过期',
        86203: '次数已达上限',
      };
      for (final e in expected.entries) {
        code = e.key;
        try {
          if (e.key == 1002 || e.key == 1003 || e.key == 86203) {
            await repo.sendSmsCode(
              country: SmsCountry.chinaMainland,
              phone: '13800138000',
              challenge: kChallenge,
              ticket: kTicket,
            );
          } else {
            await repo.loginWithSms(
              country: SmsCountry.chinaMainland,
              phone: '13800138000',
              code: '654321',
              captchaKey: 'ck',
            );
          }
          fail('should throw $code');
        } on BiliApiException catch (err) {
          expect(err.message, contains(e.value));
          expect(err.message, isNot(contains('13800138000')));
          expect(err.message, isNot(contains('654321')));
        }
      }
    });

    test('country/list 合并 common/others 去重，接口异常时降级默认中国大陆 id=1', () async {
      var failMode = false;
      final adapter = FakeHttpClientAdapter((options) async {
        if (failMode) return rawResponse('<html>502</html>', statusCode: 502);
        return jsonResponse({
          'code': 0,
          'data': {
            'common': [
              {'id': 1, 'cname': '中国大陆', 'country_id': '86'},
              {'id': 2, 'cname': '中国香港', 'country_id': '852'},
            ],
            'others': [
              {'id': 1, 'cname': '中国大陆重复项', 'country_id': '86'},
              {'id': 42, 'cname': '测试地区', 'country_id': '999'},
            ],
          },
        });
      });
      final repo = WebLoginRepository(buildFakeClient(adapter));
      final list = await repo.fetchCountries();
      expect(list.first.id, '1');
      expect(list.first.countryId, '86');
      expect(list.length, 3, reason: 'common + others 按 id 去重');
      expect(list.map((e) => e.id), containsAll(['1', '2', '42']));

      failMode = true;
      final fallback = await repo.fetchCountries();
      expect(fallback, [SmsCountry.chinaMainland]);
      expect(fallback.first.id, '1');
    });
  });

  group('登录状态字段缺失防御（9D 回归）', () {
    test(
      'code=0 但 data.status 缺失：即便 CookieJar 预置旧 SESSDATA 也绝不判成功（密码与短信同理）',
      () async {
        final adapter = FakeHttpClientAdapter((options) async {
          if (options.uri.path.endsWith('/web/key')) {
            return jsonResponse({
              'code': 0,
              'data': {'hash': '0123456789abcdef', 'key': kTestPublicPem},
            });
          }
          return jsonResponse({
            'code': 0,
            'data': {'is_new': false, 'url': 'https://passport.bilibili.com/'},
          });
        });
        final client = buildFakeClient(adapter);
        await client.cookieJar.putManual('SESSDATA', 'OLD_RESIDUAL_SESS');
        final repo = WebLoginRepository(client);

        await expectLater(
          () => repo.loginWithPassword(
            username: 'user_a',
            password: 'pwd_b',
            challenge: kChallenge,
            ticket: kTicket,
          ),
          throwsA(isA<BiliApiException>()),
        );
        await expectLater(
          () => repo.loginWithSms(
            country: SmsCountry.chinaMainland,
            phone: '13800138000',
            code: '246810',
            captchaKey: 'captcha_key_x',
          ),
          throwsA(isA<BiliApiException>()),
        );
        expect(
          client.cookieJar.hasSessdata,
          isTrue,
          reason: '仅验证登录结果判定不读取残留旧 Cookie，CookieJar 本身不被篡改',
        );
      },
    );
  });
}
