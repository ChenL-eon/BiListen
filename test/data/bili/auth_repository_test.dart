import 'dart:convert';
import 'dart:io';

import 'package:bilisten/src/core/error/bili_exception.dart';
import 'package:bilisten/src/data/bili/auth_repository.dart';
import 'package:bilisten/src/data/bili/cookie/cookie_store.dart';
import 'package:bilisten/src/data/bili/models/bili_models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_bili_adapter.dart';

void main() {
  group('AuthRepository 设备指纹铁律', () {
    test('首次无 buvid3 才预热首页拿真实 buvid3，b_3 绝不冒充 buvid3，二次调用不刷首页', () async {
      var homeHits = 0;
      var spiHits = 0;
      final adapter = FakeHttpClientAdapter((options) async {
        if (options.uri.host == 'www.bilibili.com') {
          homeHits++;
          return rawResponse(
            '<html>bilibili</html>',
            setCookies: [
              'buvid3=REAL_HOME_B3; Domain=.bilibili.com; Path=/',
              'b_nut=NUT_1; Domain=.bilibili.com; Path=/',
            ],
          );
        }
        if (options.uri.path.contains('/finger/spi')) {
          spiHits++;
          return jsonResponse({
            'code': 0,
            'data': {'b_3': 'SPI_B3_MUST_NOT_USE', 'b_4': 'SPI_REAL_B4'},
          });
        }
        return jsonResponse({'code': 0, 'data': {}});
      });
      final client = buildFakeClient(adapter);
      final repo = AuthRepository(client);

      await Future.wait([repo.ensureBuvid(), repo.ensureBuvid()]);
      expect(homeHits, 1, reason: '并发预热首页也只调用一次');
      expect(client.cookieJar.valueOf('buvid3'), 'REAL_HOME_B3');
      expect(client.cookieJar.valueOf('buvid3'), isNot('SPI_B3_MUST_NOT_USE'));
      expect(client.cookieJar.valueOf('buvid4'), 'SPI_REAL_B4');
      expect(spiHits, 1);

      // 已有 buvid3，再次调用绝不刷首页（否则 SESSDATA 会被覆盖失效）
      await repo.ensureBuvid();
      expect(homeHits, 1);
    });

    test('已有 buvid3 仅缺 buvid4 时只调 spi 不刷首页', () async {
      var homeHits = 0;
      final adapter = FakeHttpClientAdapter((options) async {
        if (options.uri.host == 'www.bilibili.com') {
          homeHits++;
        }
        if (options.uri.path.contains('/finger/spi')) {
          return jsonResponse({
            'code': 0,
            'data': {'b_3': 'X', 'b_4': 'NEW_B4'},
          });
        }
        return jsonResponse({'code': 0, 'data': {}});
      });
      final client = buildFakeClient(adapter);
      await client.cookieJar.putManual('buvid3', 'EXISTING_B3');
      final repo = AuthRepository(client);

      await repo.ensureBuvid();
      expect(homeHits, 0);
      expect(client.cookieJar.valueOf('buvid3'), 'EXISTING_B3');
      expect(client.cookieJar.valueOf('buvid4'), 'NEW_B4');
    });
  });

  group('登录态与扫码登录', () {
    test('generateQr 解析 fixture，getProfile 未登录返回 null / 已登录解析昵称头像', () async {
      final qrFixture = jsonDecode(
        File('test/fixtures/qr_generate.json').readAsStringSync(),
      );
      final navFixture = jsonDecode(
        File('test/fixtures/nav.json').readAsStringSync(),
      );
      var loggedIn = false;
      final adapter = FakeHttpClientAdapter((options) async {
        if (options.uri.path.contains('qrcode/generate')) {
          return jsonResponse(qrFixture);
        }
        if (options.uri.path.contains('/nav')) {
          if (loggedIn) {
            return jsonResponse({
              'code': 0,
              'data': {
                'isLogin': true,
                'mid': 123456,
                'uname': '听歌的人',
                'face': '//i0.hdslb.com/bfs/face/a.jpg',
                'wbi_img': navFixture['data']['wbi_img'],
              },
            });
          }
          return jsonResponse(navFixture);
        }
        return jsonResponse({'code': 0, 'data': {}});
      });
      final client = buildFakeClient(adapter);
      final repo = AuthRepository(client);

      final qr = await repo.generateQr();
      expect(qr.qrcodeKey, 'd2d1b03199b7321a58712327f6ca4293');
      expect(qr.url, contains('qrcode_key='));

      expect(await repo.getProfile(), isNull);
      loggedIn = true;
      final p = await repo.getProfile();
      expect(p, isNotNull);
      expect(p!.uname, '听歌的人');
      expect(p.faceUrl, 'https://i0.hdslb.com/bfs/face/a.jpg');
    });

    test('QrLoginSession 完整流程：86101 -> 86090 -> 0，从 Set-Cookie 收 SESSDATA，绝不请求 data.url，严格串行', () async {
      var pollCount = 0;
      var activePolls = 0;
      var maxConcurrentPolls = 0;
      var urlRequests = 0;
      final statusLog = <QrPollStatus>[];

      final adapter = FakeHttpClientAdapter((options) async {
        if (options.uri.toString().contains('should-not-be-requested')) {
          urlRequests++;
          return rawResponse('<html>ignore</html>');
        }
        if (options.uri.path.contains('qrcode/poll')) {
          pollCount++;
          activePolls++;
          if (activePolls > maxConcurrentPolls) {
            maxConcurrentPolls = activePolls;
          }
          await Future<void>.delayed(const Duration(milliseconds: 15));
          activePolls--;

          if (pollCount == 1) {
            return jsonResponse({
              'code': 0,
              'data': {'code': 86101, 'message': '未扫码'},
            });
          } else if (pollCount == 2) {
            return jsonResponse({
              'code': 0,
              'data': {'code': 86090, 'message': '已扫码'},
            });
          } else {
            return jsonResponse(
              {
                'code': 0,
                'data': {
                  'code': 0,
                  'message': '登录成功',
                  'url':
                      'https://passport.bilibili.com/should-not-be-requested',
                },
              },
              setCookies: [
                'SESSDATA=NEW_SESS_COOKIE; Domain=.bilibili.com; Path=/; Expires=Sun, 06 Nov 2044 08:49:37 GMT',
                'bili_jct=NEW_CSRF; Domain=.bilibili.com; Path=/',
                'DedeUserID=8888; Domain=.bilibili.com; Path=/',
              ],
            );
          }
        }
        // buvid / spi 兜底
        if (options.uri.host == 'www.bilibili.com') {
          return rawResponse(
            '<html/>',
            setCookies: ['buvid3=B3_OK; Domain=.bilibili.com; Path=/'],
          );
        }
        return jsonResponse({
          'code': 0,
          'data': {'b_4': 'B4_OK'},
        });
      });

      final client = buildFakeClient(adapter);
      final repo = AuthRepository(client);
      final session = QrLoginSession(
        () => repo.pollQrOnce('qr_key_test'),
        (st, remaining) => statusLog.add(st),
        interval: const Duration(milliseconds: 30),
        maxWait: const Duration(seconds: 5),
      );

      final outcome = await session.run();
      expect(outcome, QrSessionOutcome.success);
      expect(pollCount, 3);
      expect(maxConcurrentPolls, 1, reason: '轮询必须严格串行，不能出现并发 poll 请求');
      expect(
        urlRequests,
        0,
        reason: '登录成功 Cookie 来自 Set-Cookie，禁止再请求 data.url',
      );
      expect(statusLog, contains(QrPollStatus.waiting));
      expect(statusLog, contains(QrPollStatus.scanning));
      expect(statusLog.last, QrPollStatus.success);

      expect(client.cookieJar.valueOf('SESSDATA'), 'NEW_SESS_COOKIE');
      expect(client.cookieJar.valueOf('bili_jct'), 'NEW_CSRF');
      expect(client.cookieJar.valueOf('DedeUserID'), '8888');
      expect(client.cookieJar.valueOf('buvid3'), 'B3_OK');
    });

    test('二维码 86038 过期时停止轮询', () async {
      var count = 0;
      final adapter = FakeHttpClientAdapter((options) async {
        count++;
        return jsonResponse({
          'code': 0,
          'data': {'code': 86038, 'message': '二维码已失效'},
        });
      });
      final client = buildFakeClient(adapter);
      final repo = AuthRepository(client);
      final session = QrLoginSession(
        () => repo.pollQrOnce('expired_key'),
        (_, _) {},
        interval: const Duration(milliseconds: 10),
        maxWait: const Duration(seconds: 5),
      );

      final outcome = await session.run();
      expect(outcome, QrSessionOutcome.expired);
      expect(count, 1);
    });

    test('超时自动停止（maxWait 到期）', () async {
      final adapter = FakeHttpClientAdapter((options) async {
        return jsonResponse({
          'code': 0,
          'data': {'code': 86101},
        });
      });
      final client = buildFakeClient(adapter);
      final repo = AuthRepository(client);
      final session = QrLoginSession(
        () => repo.pollQrOnce('key'),
        (_, _) {},
        interval: const Duration(milliseconds: 20),
        maxWait: const Duration(milliseconds: 65),
      );

      final outcome = await session.run();
      expect(outcome, QrSessionOutcome.expired);
    });

    test('cancel() 立即取消等待 Timer，不等到满 10 秒间隔才返回', () async {
      var pollCalls = 0;
      final session = QrLoginSession(
        () async {
          pollCalls++;
          return const QrPollResult(QrPollStatus.waiting);
        },
        (_, _) {},
        interval: const Duration(seconds: 10),
        maxWait: const Duration(seconds: 180),
      );

      final runFuture = session.run();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(pollCalls, 1);

      final swCancel = Stopwatch()..start();
      session.cancel();
      // 若 Timer 未被取消，这里会因等满 10s 间隔而触发 2s timeout 抛 TimeoutException。
      final outcome = await runFuture.timeout(const Duration(seconds: 2));
      swCancel.stop();

      expect(outcome, QrSessionOutcome.cancelled);
      expect(swCancel.elapsedMilliseconds, lessThan(1500));
      expect(pollCalls, 1);
    });

    test('logout 清空内存与持久化 Cookie', () async {
      final store = InMemoryCookieStore();
      final client = buildFakeClient(
        FakeHttpClientAdapter(
          (options) async => jsonResponse({'code': 0, 'data': {}}),
        ),
        store: store,
      );
      await client.cookieJar.storeFromHeaders('bilibili.com', [
        'SESSDATA=S; Domain=.bilibili.com; Path=/',
      ]);
      await client.cookieJar.flush();
      expect(store.data, isNotNull);

      await AuthRepository(client).logout();
      expect(client.cookieJar.hasSessdata, isFalse);
      expect(store.data, isNull);
    });

    test('HTTP 412 非 JSON 响应映射为 -412 异常而非解析崩溃', () async {
      final client = buildFakeClient(
        FakeHttpClientAdapter(
          (options) async => rawResponse('<html>412</html>', statusCode: 412),
        ),
      );
      expect(
        () => AuthRepository(client).generateQr(),
        throwsA(isA<BiliApiException>().having((e) => e.code, 'code', -412)),
      );
    });
  });
}
