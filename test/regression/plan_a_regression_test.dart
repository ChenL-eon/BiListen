import 'dart:convert';
import 'dart:io';

import 'package:bilisten/src/data/bili/bili_client.dart';
import 'package:bilisten/src/data/bili/bili_providers.dart';
import 'package:bilisten/src/data/bili/content_repository.dart';
import 'package:bilisten/src/data/bili/cookie/cookie_store.dart';
import 'package:bilisten/src/data/library/in_memory_library_service.dart';
import 'package:bilisten/src/data/library/library_models.dart';
import 'package:bilisten/src/features/detail/video_detail_sheet.dart';
import 'package:bilisten/src/features/library/history_recorder.dart';
import 'package:bilisten/src/features/library/library_providers.dart';
import 'package:bilisten/src/features/search/search_controller.dart';
import 'package:bilisten/src/player/playback_providers.dart';
import 'package:bilisten/src/widgets/wave_seek_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_bili_adapter.dart';
import '../player/player_ui_test.dart' show FakePlaybackService;

Map<String, dynamic> _loadJson(String path) =>
    Map<String, dynamic>.from(jsonDecode(File(path).readAsStringSync()) as Map);

void main() {
  const timeout = Timeout(Duration(seconds: 10));

  group('方案 A · partTitle 数据链路透传与本地持久化', () {
    test(
      'TrackRef / FavoriteRecord / HistoryRecord 的 displayTitle 优先分集名并互相透传',
      () {
        const track = TrackRef(
          bvid: 'BV1',
          cid: 101,
          title: '超长专辑主标题前缀',
          partTitle: '丁世光-《Simon》',
          durationSec: 275,
        );
        expect(track.title, '超长专辑主标题前缀');
        expect(track.displayTitle, '丁世光-《Simon》');

        final fav = FavoriteRecord(
          bvid: track.bvid,
          cid: track.cid,
          title: track.title,
          partTitle: track.partTitle,
          createdAtMs: 1,
        );
        expect(fav.displayTitle, '丁世光-《Simon》');
        expect(fav.toTrackRef().partTitle, '丁世光-《Simon》');

        const hist = HistoryRecord(
          id: 1,
          bvid: 'BV1',
          cid: 101,
          title: '超长专辑主标题前缀',
          partTitle: '丁世光-《Simon》',
          durationSec: 275,
          positionSec: 30,
          playedAtMs: 1,
        );
        expect(hist.displayTitle, '丁世光-《Simon》');
        expect(hist.toTrackRef().partTitle, '丁世光-《Simon》');

        // 无 partTitle 的旧记录回退主标题，保证历史存量数据兼容
        const legacy = HistoryRecord(
          id: 2,
          bvid: 'BV2',
          cid: 1,
          title: '旧版历史标题',
          durationSec: 100,
          positionSec: 10,
          playedAtMs: 1,
        );
        expect(legacy.displayTitle, '旧版历史标题');
      },
    );

    test(
      'InMemoryLibraryService 与 PlaybackHistoryRecorder 完整保留 partTitle',
      () async {
        final lib = InMemoryLibraryService();
        await lib.setFavorite(
          favorite: true,
          record: FavoriteRecord(
            bvid: 'BV_FAV',
            cid: 501,
            title: '合集大标题',
            partTitle: '第二集 独唱版',
            durationSec: 200,
            createdAtMs: 1,
          ),
        );
        final favs = await lib.watchFavorites().first;
        expect(favs.single.partTitle, '第二集 独唱版');
        expect(favs.single.toTrackRef().partTitle, '第二集 独唱版');

        final fakePlayer = FakePlaybackService();
        final recorder = PlaybackHistoryRecorder(
          playback: fakePlayer,
          library: lib,
        );
        await fakePlayer.playTrack(
          const TrackRef(
            bvid: 'BV_HIS',
            cid: 502,
            title: '合集大标题',
            partTitle: '第三集 现场版',
            durationSec: 180,
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 30));
        final hist = await lib.watchHistory().first;
        expect(hist, isNotEmpty);
        expect(hist.first.partTitle, '第三集 现场版');
        expect(hist.first.displayTitle, '第三集 现场版');

        recorder.dispose();
        await fakePlayer.dispose();
        await lib.dispose();
      },
    );
  });

  group('方案 A · 跨稿件合集详情定位与选集展示', () {
    testWidgets('打开非首集合集时自动滚动定位并标识当前稿件行，点选集携带分集 partTitle', (tester) async {
      final viewFixture = _loadJson('test/fixtures/view.json');
      final baseData = Map<String, dynamic>.from(viewFixture['data'] as Map);
      final episodes = <Map<String, dynamic>>[
        for (var i = 0; i < 30; i++)
          {
            'bvid': i == 14 ? 'BV_TARGET' : 'BV_OTHER_$i',
            'cid': 800000 + i,
            'title': i == 14 ? '目标稿件正片' : '其他分集$i',
            'arc': {
              'title': i == 14 ? '目标稿件正片' : '其他分集$i',
              'duration': 200 + i,
              'pic': 'https://i0.hdslb.com/ep_$i.jpg',
            },
          },
      ];
      baseData['ugc_season'] = {
        'title': '30集跨稿件合集',
        'sections': [
          {'title': '默认', 'episodes': episodes},
        ],
      };
      final baseBvid = baseData['bvid'] as String;

      final adapter = FakeHttpClientAdapter((options) async {
        final path = options.uri.path;
        if (options.uri.host == 'www.bilibili.com') {
          return rawResponse(
            '<html/>',
            setCookies: <String>['buvid3=B3; Domain=.bilibili.com; Path=/'],
          );
        }
        if (path.contains('/finger/spi')) {
          return jsonResponse({
            'code': 0,
            'data': {'b_4': 'B4'},
          });
        }
        if (path.contains('/nav')) {
          return jsonResponse(_loadJson('test/fixtures/nav.json'));
        }
        if (path.endsWith('/view')) {
          final reqBvid = options.uri.queryParameters['bvid'] ?? baseBvid;
          final data = Map<String, dynamic>.from(baseData);
          data['bvid'] = reqBvid == 'BV_TARGET' ? 'BV_TARGET' : reqBvid;
          data['title'] = '三十集跨稿件合集主标题';
          return jsonResponse({'code': 0, 'data': data});
        }
        return jsonResponse({'code': 0, 'data': {}});
      });

      final fakePlayer = FakePlaybackService();
      final lib = InMemoryLibraryService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cookieStoreProvider.overrideWithValue(InMemoryCookieStore()),
            biliClientProvider.overrideWith((ref) {
              final client = BiliClient(
                cookieJar: ref.watch(cookieJarProvider),
              );
              client.dio.httpClientAdapter = adapter;
              return client;
            }),
            playbackServiceProvider.overrideWithValue(fakePlayer),
            libraryServiceProvider.overrideWithValue(lib),
            audioHandlerInitProvider.overrideWith((ref) async {}),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () => showVideoDetailSheet(
                      context,
                      bvid: 'BV_TARGET',
                      title: '目标稿件正片',
                    ),
                    child: const Text('打开目标详情'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开目标详情'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump(); // 触发首帧 postFrame 定位
      await tester.pump(const Duration(milliseconds: 30));
      await tester.pump(const Duration(milliseconds: 30));

      // 当前稿件行自动定位到屏幕内（不靠测试手动 ensureVisible 帮滚）
      final targetLine = find.text('15. 目标稿件正片');
      expect(targetLine, findsOneWidget);
      final rect = tester.getRect(targetLine);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(600));

      final marker = find.textContaining('当前稿件 · ');
      expect(marker, findsOneWidget);

      // 第 1 集「其他分集0」不在可视区，证明列表确实已自动滚动离开顶部
      final firstLine = find.text('1. 其他分集0');
      if (firstLine.evaluate().isNotEmpty) {
        final firstRect = tester.getRect(firstLine);
        expect(firstRect.top < 0 || firstRect.bottom > 600, isTrue);
      }

      await tester.tap(find.byKey(const Key('episode_item_14')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(fakePlayer.lastPlayTrack?.bvid, 'BV_TARGET');
      expect(fakePlayer.lastPlayTrack?.cid, 800014);
      expect(fakePlayer.lastPlayTrack?.partTitle, '目标稿件正片');
      expect(fakePlayer.lastPlayTrack?.displayTitle, '目标稿件正片');
      expect(fakePlayer.lastPlayTrack?.title, '三十集跨稿件合集主标题');
      expect(fakePlayer.lastPlayQueue?.length, 30);

      await tester.pumpWidget(const SizedBox.shrink());
      await fakePlayer.dispose();
      await lib.dispose();
    });
  });

  group('方案 A · 波浪进度条手势回归（审查 #3）', () {
    testWidgets('拖拽后直接松手回调最新拖拽值而非旧 widget.value', (tester) async {
      final endValues = <double>[];
      var cancelCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 200,
                child: WaveSeekBar(
                  value: 20, // 外部故意不随 onChanged 更新，模拟异步状态流滞后
                  max: 100,
                  onChanged: (_) {},
                  onChangeEnd: endValues.add,
                  onChangeCancel: () => cancelCount++,
                ),
              ),
            ),
          ),
        ),
      );

      final topLeft = tester.getTopLeft(find.byType(WaveSeekBar));
      // 从 x=40（20s）拖到 x=160（80s）处松手
      final gesture = await tester.startGesture(
        Offset(topLeft.dx + 40, topLeft.dy + 18),
      );
      await tester.pump();
      await gesture.moveBy(const Offset(120, 0));
      await tester.pump();
      await gesture.up();
      await tester.pump();

      expect(cancelCount, 0);
      expect(endValues, hasLength(1));
      expect(endValues.single, closeTo(80, 5));
    });

    testWidgets('拖拽被系统取消时触发 onChangeCancel 且不触发 onChangeEnd', (tester) async {
      final endValues = <double>[];
      var cancelCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 200,
                child: WaveSeekBar(
                  value: 20,
                  max: 100,
                  onChanged: (_) {},
                  onChangeEnd: endValues.add,
                  onChangeCancel: () => cancelCount++,
                ),
              ),
            ),
          ),
        ),
      );

      final topLeft = tester.getTopLeft(find.byType(WaveSeekBar));
      final gesture = await tester.startGesture(
        Offset(topLeft.dx + 40, topLeft.dy + 18),
      );
      await tester.pump();
      await gesture.moveBy(const Offset(80, 0));
      await tester.pump();
      await gesture.cancel();
      await tester.pump();

      expect(cancelCount, 1);
      expect(endValues, isEmpty);
    });
  });

  group('方案 A · 搜索控制器竞态回归（审查 #4）', () {
    ContentRepository buildSearchRepo({
      required Map<String, int> delaysByKeyword,
    }) {
      final template =
          (_loadJson('test/fixtures/search.json')['data'] as Map)['result']
              as List;
      final itemTemplate = Map<String, dynamic>.from(template.first as Map);

      final adapter = FakeHttpClientAdapter((options) async {
        final path = options.uri.path;
        if (options.uri.host == 'www.bilibili.com') {
          return rawResponse(
            '<html/>',
            setCookies: <String>['buvid3=B3; Domain=.bilibili.com; Path=/'],
          );
        }
        if (path.contains('/finger/spi')) {
          return jsonResponse({
            'code': 0,
            'data': {'b_4': 'B4'},
          });
        }
        if (path.contains('/nav')) {
          return jsonResponse(_loadJson('test/fixtures/nav.json'));
        }
        if (path.contains('/wbi/search/type')) {
          final kw = options.uri.queryParameters['keyword'] ?? '';
          final page =
              int.tryParse(options.uri.queryParameters['page'] ?? '1') ?? 1;
          final key = '$kw#$page';
          final delay = delaysByKeyword[key] ?? delaysByKeyword[kw] ?? 0;
          if (delay > 0) {
            await Future<void>.delayed(Duration(milliseconds: delay));
          }
          final tag = kw == 'alpha'
              ? 'BV_ALPHA_$page'
              : kw == 'beta'
              ? 'BV_BETA_1'
              : kw == 'slowOld'
              ? 'BV_SLOW_OLD'
              : 'BV_FAST_NEW';
          return jsonResponse({
            'code': 0,
            'data': {
              'page': page,
              'numPages': kw == 'beta' ? 1 : 10,
              'numResults': 200,
              'result': [
                {...itemTemplate, 'bvid': tag, 'title': '结果 $kw 第$page 页'},
              ],
            },
          });
        }
        return jsonResponse({'code': 0, 'data': {}});
      });

      return ContentRepository(
        buildFakeClient(adapter),
        riskRetryDelay: Duration.zero,
      );
    }

    test('loading 中提交新关键词不会被 isLoading 吞掉，且旧慢搜索返回不覆盖新词结果', () async {
      final repo = buildSearchRepo(
        delaysByKeyword: const {'slowOld': 280, 'fastNew': 10},
      );
      final container = ProviderContainer(
        overrides: [contentRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(searchProvider.notifier);
      final f1 = notifier.search('slowOld');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(container.read(searchProvider).isLoading, isTrue);

      final f2 = notifier.search('fastNew');
      await Future.wait([f1, f2]);
      await Future<void>.delayed(const Duration(milliseconds: 320));

      final state = container.read(searchProvider);
      expect(state.keyword, 'fastNew');
      expect(state.isLoading, isFalse);
      expect(state.items.map((e) => e.bvid).toList(), ['BV_FAST_NEW']);
    }, timeout: timeout);

    test('loadMore 加载旧词第 2 页期间切换新关键词，旧分页结果绝不拼进新列表', () async {
      final repo = buildSearchRepo(
        delaysByKeyword: const {'alpha#1': 10, 'alpha#2': 260, 'beta#1': 10},
      );
      final container = ProviderContainer(
        overrides: [contentRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(searchProvider.notifier);
      await notifier.search('alpha');
      expect(container.read(searchProvider).hasMore, isTrue);
      expect(container.read(searchProvider).items.single.bvid, 'BV_ALPHA_1');

      final loadMoreFuture = notifier.loadMore();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(container.read(searchProvider).isLoadingMore, isTrue);

      await notifier.search('beta');
      expect(container.read(searchProvider).keyword, 'beta');

      await loadMoreFuture;
      await Future<void>.delayed(const Duration(milliseconds: 40));

      final state = container.read(searchProvider);
      expect(state.keyword, 'beta');
      expect(state.items.map((e) => e.bvid).toList(), ['BV_BETA_1']);
      expect(state.isLoadingMore, isFalse);
    }, timeout: timeout);
  });
}
