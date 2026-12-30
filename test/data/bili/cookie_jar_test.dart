import 'package:bilisten/src/data/bili/cookie/cookie_jar.dart';
import 'package:bilisten/src/data/bili/cookie/cookie_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CookieJar', () {
    test('无 Expires 的会话 Cookie 绝不被当过期删除，且持久化恢复后仍在', () async {
      final store = InMemoryCookieStore();
      final jar = CookieJar(persistence: store);
      await jar.storeFromHeaders('passport.bilibili.com', [
        'SESSDATA=SESSION_VALUE; Path=/; Domain=.bilibili.com; HttpOnly',
        'bili_jct=CSRF_VAL; Path=/; Domain=.bilibili.com',
      ]);
      await jar.flush();

      expect(jar.hasSessdata, isTrue);
      expect(
        await jar.headerFor(
          Uri.parse('https://api.bilibili.com/x/web-interface/nav'),
        ),
        contains('SESSDATA=SESSION_VALUE'),
      );
      expect(store.data, isNotNull);

      // 模拟重启后新建 CookieJar 恢复
      final jar2 = CookieJar(persistence: store);
      await jar2.ready;
      expect(jar2.hasSessdata, isTrue);
      expect(jar2.valueOf('bili_jct'), 'CSRF_VAL');
    });

    test('解析带逗号的 Expires 与 Max-Age，过期 Cookie 被剔除', () async {
      var now = DateTime.utc(2026, 12, 27);
      final jar = CookieJar(clock: () => now);
      await jar.storeFromHeaders('www.bilibili.com', [
        'buvid3=B3; Domain=.bilibili.com; Path=/; Expires=Sun, 06 Nov 2044 08:49:37 GMT',
        'expired_old=gone; Domain=.bilibili.com; Path=/; Expires=Sun, 06 Nov 2000 08:49:37 GMT',
        'short_lived=temp; Domain=.bilibili.com; Path=/; Max-Age=60',
      ]);

      expect(jar.valueOf('buvid3'), 'B3');
      expect(jar.valueOf('expired_old'), isNull);
      expect(jar.valueOf('short_lived'), 'temp');

      // 推进 2 分钟，short_lived 过期被清理
      now = now.add(const Duration(minutes: 2));
      final header = await jar.headerFor(
        Uri.parse('https://api.bilibili.com/'),
      );
      expect(header, isNot(contains('short_lived')));
      expect(header, contains('buvid3=B3'));
    });

    test(
      'domain / hostOnly / secure 匹配规则正确（含防 evilbilibili.com 后缀伪造）',
      () async {
        final jar = CookieJar();
        // hostOnly：无 Domain 属性，只能发给精确主机
        await jar.storeFromHeaders('passport.bilibili.com', [
          'host_cookie=1; Path=/; Secure',
        ]);
        // domain cookie：Domain=.bilibili.com，允许子域
        await jar.storeFromHeaders('www.bilibili.com', [
          'domain_cookie=2; Domain=.bilibili.com; Path=/',
        ]);
        // 非 secure cookie
        await jar.storeFromHeaders('api.bilibili.com', [
          'plain_cookie=3; Domain=bilibili.com; Path=/',
        ]);

        final apiHttps = await jar.headerFor(
          Uri.parse('https://api.bilibili.com/x'),
        );
        expect(apiHttps, contains('domain_cookie=2'));
        expect(apiHttps, contains('plain_cookie=3'));
        expect(apiHttps, isNot(contains('host_cookie')));

        final passportHttps = await jar.headerFor(
          Uri.parse('https://passport.bilibili.com/'),
        );
        expect(passportHttps, contains('host_cookie=1'));
        expect(passportHttps, contains('domain_cookie=2'));

        final evil = await jar.headerFor(
          Uri.parse('https://evilbilibili.com/'),
        );
        expect(evil, isNull, reason: '不能把 cookie 发给 evilbilibili.com 这类伪造后缀域名');

        final apiHttp = await jar.headerFor(
          Uri.parse('http://api.bilibili.com/x'),
        );
        expect(apiHttp, isNot(contains('host_cookie')));
        expect(apiHttp, contains('domain_cookie=2'));
      },
    );

    test('skipBuvid3 只临时跳过 buvid3，其他 Cookie 照常携带', () async {
      final jar = CookieJar();
      await jar.storeFromHeaders('www.bilibili.com', [
        'buvid3=B3; Domain=.bilibili.com; Path=/',
        'b_nut=NUT; Domain=.bilibili.com; Path=/',
      ]);
      jar.skipBuvid3 = true;
      final h1 = await jar.headerFor(Uri.parse('https://api.bilibili.com/'));
      expect(h1, isNot(contains('buvid3=')));
      expect(h1, contains('b_nut=NUT'));
      expect(jar.valueOf('buvid3'), 'B3', reason: '内存里仍保留 buvid3，不删除');

      jar.skipBuvid3 = false;
      final h2 = await jar.headerFor(Uri.parse('https://api.bilibili.com/'));
      expect(h2, contains('buvid3=B3'));
    });

    test('putManual 写入带 1 年有效期并持久化，clear 后内存与存储均清空', () async {
      final store = InMemoryCookieStore();
      final jar = CookieJar(persistence: store);
      await jar.putManual('buvid4', 'B4_VAL');
      await jar.flush();

      final jar2 = CookieJar(persistence: store);
      await jar2.ready;
      expect(jar2.valueOf('buvid4'), 'B4_VAL');

      await jar2.clear();
      expect(jar2.valueOf('buvid4'), isNull);
      expect(store.data, isNull);
    });
  });
}
