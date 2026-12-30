import 'dart:convert';
import 'dart:io';

import 'package:bilisten/src/data/bili/models/bili_models.dart';
import 'package:bilisten/src/data/bili/wbi/wbi_key_store.dart';
import 'package:bilisten/src/data/bili/wbi/wbi_signer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_bili_adapter.dart';

void main() {
  const imgKey = '7cd084941338484aae1ad9425b84077c';
  const subKey = '4932caff0ff746eab6f01bf08b70ac45';
  const navFixturePath = 'test/fixtures/nav.json';

  group('WbiSigner 测试向量（API.md 0.6）', () {
    test('mixinKey 混排计算正确', () {
      expect(
        WbiSigner.mixinKey(imgKey, subKey),
        'ea1db124af3c7062474693fa704f4ff8',
      );
    });

    test('V0 最简', () {
      final out = WbiSigner.sign(
        {'mid': '2'},
        imgKey: imgKey,
        subKey: subKey,
        wts: 1766736000,
      );
      expect(out.baseQuery, 'mid=2&wts=1766736000');
      expect(out.wRid, 'a4b9c659abd413b4aa29789aaa7b404a');
    });

    test('V1 null 丢弃与排序', () {
      final out = WbiSigner.sign(
        {
          'bvid': 'BV1xx411c7mD',
          'cid': '12345678',
          'fnval': '16',
          'platform': 'pc',
          'null_param': null,
        },
        imgKey: imgKey,
        subKey: subKey,
        wts: 1766736000,
      );
      expect(
        out.baseQuery,
        'bvid=BV1xx411c7mD&cid=12345678&fnval=16&platform=pc&wts=1766736000',
      );
      expect(out.wRid, '4670ddb3614b13ab2feff9634cc746a5');
    });

    test('V2 特殊字符剔除、~ 编码为 %7E、中文大写编码', () {
      final out = WbiSigner.sign(
        {'keyword': "a!b'c(d)*~ 中文 &+/", 'search_type': 'video', 'page': '1'},
        imgKey: imgKey,
        subKey: subKey,
        wts: 1766736000,
      );
      expect(
        out.baseQuery,
        'keyword=abcd%7E%20%E4%B8%AD%E6%96%87%20%26%2B%2F&page=1&search_type=video&wts=1766736000',
      );
      expect(out.wRid, '93364901245fea63b9dca2a3cbe6981c');
      expect(out.fullQuery, '${out.baseQuery}&w_rid=${out.wRid}');
    });
  });

  group('WBI 拦截器与 WbiKeyStore（假 HTTP Adapter）', () {
    test('WBI 拦截器只对 api.bilibili.com/wbi/ 签名，发出的 query 无二次编码', () async {
      final adapter = FakeHttpClientAdapter((options) async {
        return jsonResponse({
          'code': 0,
          'data': {'ok': true},
        });
      });
      final client = buildFakeClient(adapter);
      client.wbiKeyStore.seed(const WbiKeys(imgKey, subKey));

      await client.getApiData(
        'https://api.bilibili.com/x/web-interface/wbi/search/type',
        query: {
          'keyword': "a!b'c(d)*~ 中文 &+/",
          'search_type': 'video',
          'page': '1',
        },
      );

      final req = adapter.requests.last;
      expect(req.uri.host, 'api.bilibili.com');
      // 验证发出的原始 query 字符串无二次编码（无 %25），~ 编码为 %7E，空格为 %20
      expect(req.uri.query.contains('%25'), isFalse);
      expect(req.uri.query.contains('+'), isFalse);

      expect(req.uri.queryParameters['keyword'], 'abcd~ 中文 &+/');
      expect(req.uri.queryParameters['search_type'], 'video');
      expect(req.uri.queryParameters['w_rid'], isNotNull);
      expect(req.headers['Origin'], 'https://www.bilibili.com');
      // 强校验：用「最终实际发出的 query 参数」重算 MD5，必须与发出的 w_rid 完全一致（无参数丢失或二次编码损坏）
      final sentParams = Map<String, String>.from(req.uri.queryParameters)
        ..remove('w_rid');
      final sortedKeys = sentParams.keys.toList()..sort();
      final rebuiltBase = sortedKeys
          .map(
            (k) => '${WbiSigner.encode(k)}=${WbiSigner.encode(sentParams[k]!)}',
          )
          .join('&');
      final expectedRid = WbiSigner.md5Hex(
        '$rebuiltBase${WbiSigner.mixinKey(imgKey, subKey)}',
      );
      expect(req.uri.queryParameters['w_rid'], expectedRid);

      // 非 /wbi/ 接口不签名
      await client.getApiData('https://api.bilibili.com/x/frontend/finger/spi');
      final spiReq = adapter.requests.last;
      expect(spiReq.uri.queryParameters.containsKey('w_rid'), isFalse);

      // passport 接口不签名且禁止带 Origin
      await client.getApiData(
        'https://passport.bilibili.com/x/passport-login/web/qrcode/generate',
      );
      final qrReq = adapter.requests.last;
      expect(qrReq.uri.queryParameters.containsKey('w_rid'), isFalse);
      expect(qrReq.headers.containsKey('Origin'), isFalse);
    });

    test('已带 w_rid 的请求不重复签名', () async {
      final adapter = FakeHttpClientAdapter(
        (options) async => jsonResponse({'code': 0, 'data': {}}),
      );
      final client = buildFakeClient(adapter);
      client.wbiKeyStore.seed(const WbiKeys(imgKey, subKey));

      await client.getApiData(
        'https://api.bilibili.com/x/web-interface/wbi/view?bvid=BV1xx&w_rid=fixed_rid',
      );
      final req = adapter.requests.last;
      expect(req.uri.queryParameters['w_rid'], 'fixed_rid');
      expect(req.uri.queryParameters['bvid'], 'BV1xx');
    });

    test('nav 未登录 code=-101 仍能提取 WBI key，且 12h 内缓存、并发只拉一次', () async {
      final navJson = jsonDecode(File(navFixturePath).readAsStringSync());
      var navCount = 0;
      final adapter = FakeHttpClientAdapter((options) async {
        if (options.uri.path.contains('/nav')) {
          navCount++;
          return jsonResponse(navJson);
        }
        return jsonResponse({'code': 0, 'data': {}});
      });
      final client = buildFakeClient(adapter, seedWbiKeys: false);

      // 并发触发 5 个需要 WBI 签名的请求 -> 共享同一次 nav
      await Future.wait([
        for (var i = 0; i < 5; i++)
          client.getApiData(
            'https://api.bilibili.com/x/web-interface/wbi/view',
            query: {'bvid': 'BV$i'},
          ),
      ]);
      expect(navCount, 1, reason: '并发请求应共享同一次 nav 拉取');
      expect(adapter.requests.first.uri.path, contains('/nav'));

      final keys = await client.wbiKeyStore.getKeys();
      expect(keys.imgKey, imgKey);
      expect(keys.subKey, subKey);
    });

    test('业务返回 -403 自动刷新 WBI key 并重试 1 次，最多 2 次业务请求', () async {
      final navJson = jsonDecode(File(navFixturePath).readAsStringSync());
      var navCount = 0;
      var bizCount = 0;
      final adapter = FakeHttpClientAdapter((options) async {
        if (options.uri.path.contains('/nav')) {
          navCount++;
          return jsonResponse(navJson);
        }
        bizCount++;
        if (bizCount == 1) {
          return jsonResponse({'code': -403, 'message': 'forbidden'});
        }
        return jsonResponse({
          'code': 0,
          'data': {'bvid': 'BV1'},
        });
      });
      final client = buildFakeClient(adapter, seedWbiKeys: false);

      final ok = await client.getApiData(
        'https://api.bilibili.com/x/web-interface/wbi/view',
        query: {'bvid': 'BV1'},
      );
      expect(ok['bvid'], 'BV1');
      expect(bizCount, 2);
      expect(navCount, 2, reason: '第一次失败后 invalidate 重新拉取了 nav');

      // 持续 -403 场景：最多重试一次后抛出
      bizCount = 0;
      final alwaysFail = FakeHttpClientAdapter((options) async {
        if (options.uri.path.contains('/nav')) {
          return jsonResponse(navJson);
        }
        bizCount++;
        return jsonResponse({'code': -403, 'message': 'still forbidden'});
      });
      final client2 = buildFakeClient(alwaysFail);
      await expectLater(
        client2.getApiData(
          'https://api.bilibili.com/x/web-interface/wbi/view',
          query: {'bvid': 'BV1'},
        ),
        throwsA(isA<dynamic>().having((e) => '$e', 'err', contains('-403'))),
      );
      expect(bizCount, 2);
    });

    test('WbiKeyStore TTL 过期后重新拉取', () async {
      var now = DateTime(2026, 12, 27, 12, 0, 0);
      var calls = 0;
      final store = WbiKeyStore(() async {
        calls++;
        return WbiKeys('k$calls', 's$calls');
      }, clock: () => now);

      final a = await store.getKeys();
      final b = await store.getKeys();
      expect(a.imgKey, b.imgKey);
      expect(calls, 1);

      now = now.add(const Duration(hours: 13));
      final c = await store.getKeys();
      expect(calls, 2);
      expect(c.imgKey, 'k2');
    });
  });
}
