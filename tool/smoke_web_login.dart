// 二期 9D：登录参数接口线上只读冒烟脚本。
// 用法：在项目根目录执行 `dart run tool/smoke_web_login.dart`
// 安全边界：
// - 只调用 3 个无副作用 GET：captcha、web/key、country/list；
// - 绝不调用 web/login 与 web/sms/send（不提交账号密码、不发真实短信）；
// - 验证 RSA PKCS1 密文结构、passport 无 Origin、CookieJar 不被写入 SESSDATA。

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:bilisten/src/core/constants/bili_constants.dart';
import 'package:bilisten/src/data/bili/bili_client.dart';
import 'package:bilisten/src/data/bili/login_password_crypto.dart';
import 'package:bilisten/src/data/bili/web_login_repository.dart';

Future<void> main() async {
  var failed = 0;
  void check(bool ok, String label, [String detail = '']) {
    stdout.writeln(
      '${ok ? '[PASS]' : '[FAIL]'} $label${detail.isEmpty ? '' : ' | $detail'}',
    );
    if (!ok) failed++;
  }

  var originSentToPassport = false;
  final client = BiliClient();
  client.dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        final host = options.uri.host.toLowerCase();
        if (host == 'passport.bilibili.com') {
          final hasOrigin = options.headers.keys.any(
            (k) => k.toLowerCase() == 'origin',
          );
          if (hasOrigin) originSentToPassport = true;
        }
        handler.next(options);
      },
    ),
  );
  final repo = WebLoginRepository(client);

  try {
    // 1. captcha 现取（只读）
    final cap1 = await repo.fetchCaptcha();
    check(
      cap1.token.isNotEmpty && cap1.gt.isNotEmpty && cap1.challenge.isNotEmpty,
      '线上 captcha 返回 geetest token/gt/challenge',
      'gt=${cap1.gt} tokenLen=${cap1.token.length}',
    );

    // 2. 连续第二次 captcha 必须刷新 challenge（现取纪律）
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final cap2 = await repo.fetchCaptcha();
    check(
      cap2.challenge != cap1.challenge && cap2.token != cap1.token,
      '两次 captcha 返回不同一次性参数（禁止缓存）',
    );

    // 3. country/list（只读，含中国大陆 id=1 / country_id=86 去重置顶）
    final countries = await repo.fetchCountries();
    final cn = countries.where((c) => c.countryId == '86').toList();
    check(
      cn.isNotEmpty &&
          cn.first.id == '1' &&
          countries.first.countryId == '86' &&
          countries.length > 50,
      'country/list 冠字码合并去重且中国大陆置顶（id=1）',
      'total=${countries.length}',
    );

    // 4. web/key + 生产 RSA PKCS1#1.5 加密函数自检（只读 GET + 本地运算）
    final keyEnvelope = await client.getEnvelope(
      '${BiliConstants.passportBase}/x/passport-login/web/key',
      headers: const {
        'User-Agent': BiliConstants.mediaUa,
        'Referer': BiliConstants.passportLoginUrl,
      },
    );
    final keyData = (keyEnvelope['data'] as Map).cast<String, dynamic>();
    final hash = keyData['hash'] as String;
    final pem = keyData['key'] as String;
    final enc1 = encryptBiliLoginPassword(
      password: 'ProbeOnly!123',
      hash: hash,
      publicKeyPem: pem,
    );
    final enc2 = encryptBiliLoginPassword(
      password: 'ProbeOnly!123',
      hash: hash,
      publicKeyPem: pem,
    );
    check(
      hash.length == 16 &&
          base64Decode(enc1).length == 128 &&
          base64Decode(enc2).length == 128 &&
          enc1 != enc2,
      'web/key RSA PKCS1#1.5 密文 128B（RSA-1024）且随机填充不重复',
      'hashLen=${hash.length}',
    );

    // 5. 全程零登录副作用：CookieJar 不应有 SESSDATA
    await client.cookieJar.ready;
    check(
      client.cookieJar.hasSessdata == false,
      '只读冒烟后 CookieJar 不含 SESSDATA（未发生登录）',
    );
    check(!originSentToPassport, '所有 passport 请求均未携带 Origin');

    if (failed == 0) {
      stdout.writeln('WEB_LOGIN_SMOKE_ALL_PASSED');
    } else {
      stdout.writeln('WEB_LOGIN_SMOKE_FAILED count=$failed');
      exitCode = 1;
    }
  } finally {
    client.dio.close();
  }
}
