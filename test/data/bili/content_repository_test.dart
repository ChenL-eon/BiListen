import 'dart:convert';
import 'dart:io';

import 'package:bilisten/src/core/error/bili_exception.dart';
import 'package:bilisten/src/data/bili/content_repository.dart';
import 'package:bilisten/src/data/bili/models/bili_models.dart';
import 'package:bilisten/src/player/playback_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_bili_adapter.dart';

void main() {
  Map<String, dynamic> searchFixture() => Map<String, dynamic>.from(
    jsonDecode(File('test/fixtures/search.json').readAsStringSync()) as Map,
  );

  Map<String, dynamic> viewFixture() => Map<String, dynamic>.from(
    jsonDecode(File('test/fixtures/view.json').readAsStringSync()) as Map,
  );

  Map<String, dynamic> playurlFixture() => Map<String, dynamic>.from(
    jsonDecode(File('test/fixtures/playurl.json').readAsStringSync()) as Map,
  );

  group('视频搜索协议', () {
    test('解析真实 fixture：时长 440:34=26434、封面补 https、剥离 em 标签、请求 search_type=video 且不传 page_size', () async {
      final fixture = searchFixture();
      // 给第一条标题加高亮标签测试剥离逻辑
      (fixture['data']['result'] as List).first['title'] =
          '<em class="keyword">音乐</em>合集';
      final adapter = FakeHttpClientAdapter(
        (options) async => jsonResponse(fixture),
      );
      final repo = ContentRepository(buildFakeClient(adapter));

      final page = await repo.searchVideos('音乐');
      expect(page.items, isNotEmpty);
      final first = page.items.first;
      expect(first.bvid, 'BV1o6k4YUEeX');
      expect(first.title, '音乐合集');
      expect(first.durationSec, 26434);
      expect(first.coverUrl, startsWith('https://i0.hdslb.com/'));
      expect(first.playCount, 4269255);

      final req = adapter.requests.single;
      expect(req.uri.queryParameters['search_type'], 'video');
      expect(req.uri.queryParameters.containsKey('page_size'), isFalse);
      expect(req.uri.queryParameters['w_rid'], isNotNull);
      expect(page.hasMore, isTrue);
    });

    test('协议层不做 10 分钟过滤（铁律 12）', () async {
      final adapter = FakeHttpClientAdapter((options) async {
        return jsonResponse({
          'code': 0,
          'data': {
            'numPages': 1,
            'page': 1,
            'result': [
              {'bvid': 'BVshort', 'title': '短歌 30 秒', 'duration': '00:30'},
            ],
          },
        });
      });
      final repo = ContentRepository(buildFakeClient(adapter));
      final page = await repo.searchVideos('短歌');
      expect(page.items.length, 1);
      expect(page.items.first.bvid, 'BVshort');
      expect(page.items.first.durationSec, 30);
      expect(page.hasMore, isFalse);
    });

    test(
      'v_voucher 风控包：延迟并临时去掉 buvid3 重试一次后成功，finally 恢复 skipBuvid3',
      () async {
        final fixture = searchFixture();
        var call = 0;
        final sentCookies = <String?>[];
        final adapter = FakeHttpClientAdapter((options) async {
          call++;
          sentCookies.add(options.headers['Cookie']?.toString());
          if (call == 1) {
            return jsonResponse({
              'code': 0,
              'data': {'v_voucher': 'risk_voucher_abc'},
            });
          }
          return jsonResponse(fixture);
        });
        final client = buildFakeClient(adapter);
        await client.cookieJar.storeFromHeaders('www.bilibili.com', [
          'buvid3=MY_BUVUID3; Domain=.bilibili.com; Path=/',
          'b_nut=MY_NUT; Domain=.bilibili.com; Path=/',
        ]);
        final repo = ContentRepository(client, riskRetryDelay: Duration.zero);

        final page = await repo.searchVideos('周杰伦');
        expect(call, 2);
        expect(page.items, isNotEmpty);
        expect(sentCookies[0], contains('buvid3=MY_BUVUID3'));
        expect(sentCookies[1], isNot(contains('buvid3=')));
        expect(sentCookies[1], contains('b_nut=MY_NUT'));
        expect(
          client.cookieJar.skipBuvid3,
          isFalse,
          reason: '重试结束后必须恢复 CookieJar 状态',
        );
      },
    );

    test('v_voucher 连续两次都命中：只重试一次并抛 -1001，禁止死循环重试', () async {
      var call = 0;
      final adapter = FakeHttpClientAdapter((options) async {
        call++;
        return jsonResponse({
          'code': 0,
          'data': {'v_voucher': 'still_blocked'},
        });
      });
      final repo = ContentRepository(
        buildFakeClient(adapter),
        riskRetryDelay: Duration.zero,
      );

      await expectLater(
        repo.searchVideos('测试'),
        throwsA(isA<BiliApiException>().having((e) => e.code, 'code', -1001)),
      );
      expect(call, 2);
    });

    test('正常空结果（无 v_voucher）不触发重试，返回空列表', () async {
      var call = 0;
      final adapter = FakeHttpClientAdapter((options) async {
        call++;
        return jsonResponse({
          'code': 0,
          'data': {'result': [], 'numPages': 0, 'page': 1},
        });
      });
      final repo = ContentRepository(buildFakeClient(adapter));
      final page = await repo.searchVideos('完全不存在的词xyz');
      expect(call, 1);
      expect(page.items, isEmpty);
      expect(page.hasMore, isFalse);
    });
  });

  group('详情、选集与缓存', () {
    test('view fixture 解析：选集、第一集 cid、付费标记、封面 http 转 https', () async {
      final adapter = FakeHttpClientAdapter(
        (options) async => jsonResponse(viewFixture()),
      );
      final repo = ContentRepository(buildFakeClient(adapter));

      final detail = await repo.videoDetail('BV1o6k4YUEeX');
      expect(detail.bvid, 'BV1o6k4YUEeX');
      expect(detail.durationSec, 26434);
      expect(detail.coverUrl, startsWith('https://'));
      expect(detail.pages, isNotEmpty);
      expect(detail.episodes.length, detail.pages.length);
      expect(detail.episodes.first.cid, 27451787552);
      expect(detail.episodes.first.title, '001. 安和桥 - 宋冬野');
      expect(detail.firstCid, 27451787552);
      expect(detail.isSeason, isFalse);
      expect(detail.isPay, isFalse);
    });

    test('同一 bvid 详情内存缓存 + 并发 in-flight 合并，不重复打 view 接口', () async {
      var viewHits = 0;
      final adapter = FakeHttpClientAdapter((options) async {
        viewHits++;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return jsonResponse(viewFixture());
      });
      final repo = ContentRepository(buildFakeClient(adapter));

      final results = await Future.wait([
        repo.videoDetail('BV1o6k4YUEeX'),
        repo.videoDetail('BV1o6k4YUEeX'),
      ]);
      expect(results[0].bvid, results[1].bvid);
      await repo.videoDetail('BV1o6k4YUEeX');
      expect(viewHits, 1, reason: '命中内存缓存不重复请求 view');
    });

    test('ugc_season 合集优先于分 P，rights 付费标记正确识别', () {
      final data = (viewFixture()['data'] as Map<String, dynamic>);
      data['rights'] = {...(data['rights'] as Map), 'ugc_pay': 1};
      data['ugc_season'] = {
        'sections': [
          {
            'episodes': [
              {
                'bvid': 'BV_ep1',
                'cid': 1001,
                'title': '合集第1首',
                'arc': {'title': 'arc标题', 'duration': 120},
              },
              {'bvid': '', 'cid': 1002, 'title': '无效空bvid应跳过'},
            ],
          },
        ],
      };
      final detail = VideoDetail.fromJson(data);
      expect(detail.isSeason, isTrue);
      expect(detail.isPay, isTrue);
      expect(detail.episodes.length, 1);
      expect(detail.episodes.single.bvid, 'BV_ep1');
      expect(detail.episodes.single.cid, 1001);
      expect(detail.episodes.single.durationSec, 120);
    });
  });

  group('playurl 取流与音质选择（纯协议，不依赖播放插件）', () {
    test('playurl 参数固定 platform=pc/fnval=16 且不传 qn，解析 3 档实测音频', () async {
      final adapter = FakeHttpClientAdapter(
        (options) async => jsonResponse(playurlFixture()),
      );
      final repo = ContentRepository(buildFakeClient(adapter));

      final result = await repo.playUrl('BV1o6k4YUEeX', 27451787552);
      expect(result.audios.length, 3);
      expect(result.audios.map((e) => e.id), [30216, 30232, 30280]);

      final req = adapter.requests.single;
      expect(req.uri.queryParameters['platform'], 'pc');
      expect(req.uri.queryParameters['fnval'], '16');
      expect(req.uri.queryParameters['fnver'], '0');
      expect(req.uri.queryParameters['fourk'], '1');
      expect(req.uri.queryParameters.containsKey('qn'), isFalse);
    });

    test('cid<=0 直接拒绝且不发送网络请求', () async {
      var hits = 0;
      final adapter = FakeHttpClientAdapter((options) async {
        hits++;
        return jsonResponse(playurlFixture());
      });
      final repo = ContentRepository(buildFakeClient(adapter));
      await expectLater(
        repo.playUrl('BV1', 0),
        throwsA(isA<BiliApiException>()),
      );
      expect(hits, 0);
    });

    test('音质档位选择与未验证 FLAC/Hi-Res 自动降级最高带宽', () {
      final audios = PlayUrlResult.fromJson(
        playurlFixture()['data'] as Map<String, dynamic>,
      ).audios;

      expect(pickDashAudio(audios, AudioQuality.auto)!.id, 30280);
      expect(pickDashAudio(audios, AudioQuality.k64)!.id, 30216);
      expect(pickDashAudio(audios, AudioQuality.k132)!.id, 30232);
      expect(pickDashAudio(audios, AudioQuality.k192)!.id, 30280);
      expect(pickDashAudio(audios, AudioQuality.flac)!.id, 30280);
      expect(pickDashAudio(audios, AudioQuality.hiRes)!.id, 30280);

      // 目标档缺失时降级可用最高带宽
      final onlyLow = [audios.first]; // 只有 64K
      expect(pickDashAudio(onlyLow, AudioQuality.k192)!.id, 30216);
    });

    test(
      'buildStreamInfo 强制桌面 MEDIA_UA + Referer + Origin，登录带 SESSDATA，直链不长期持久化',
      () async {
        final fixture = playurlFixture();
        final parsed = PlayUrlResult.fromJson(
          fixture['data'] as Map<String, dynamic>,
        );
        final client = buildFakeClient(
          FakeHttpClientAdapter((options) async => jsonResponse(fixture)),
        );
        final repo = ContentRepository(client);

        // 未登录：无 Cookie，但必须是桌面 UA
        final guestInfo = repo.buildStreamInfo(parsed, AudioQuality.k132);
        expect(guestInfo.qualityId, 30232);
        expect(guestInfo.headers['User-Agent'], isNotNull);
        expect(guestInfo.headers['User-Agent'], contains('Windows NT 10.0'));
        expect(guestInfo.headers['User-Agent'], isNot(contains('Mobile')));
        expect(guestInfo.headers['Referer'], 'https://www.bilibili.com/');
        expect(guestInfo.headers['Origin'], 'https://www.bilibili.com');
        expect(guestInfo.headers.containsKey('Cookie'), isFalse);
        expect(guestInfo.isExpiredAt(DateTime.now()), isFalse);

        // 已登录：headers Cookie 带 SESSDATA
        await client.cookieJar.putManual('SESSDATA', 'MY_SESS_FOR_CDN');
        final loginInfo = repo.buildStreamInfo(parsed, AudioQuality.auto);
        expect(loginInfo.headers['Cookie'], 'SESSDATA=MY_SESS_FOR_CDN');

        // durl 兜底与两者皆空抛错
        final durlOnly = PlayUrlResult.fromJson({
          'timelength': 1000,
          'durl': [
            {'url': 'https://example.com/fallback.mp4'},
          ],
        });
        expect(
          repo.buildStreamInfo(durlOnly, AudioQuality.auto).url,
          'https://example.com/fallback.mp4',
        );
        expect(
          () => repo.buildStreamInfo(
            const PlayUrlResult(audios: [], fallbackUrl: null, durationMs: 0),
            AudioQuality.auto,
          ),
          throwsA(isA<BiliApiException>()),
        );
      },
    );
  });
}
