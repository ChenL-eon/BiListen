import 'dart:convert';
import 'dart:io';

import 'package:bilisten/src/app/bilisten_app.dart';
import 'package:bilisten/src/core/constants/app_info.dart';
import 'package:bilisten/src/data/bili/cookie/cookie_store.dart';
import 'package:bilisten/src/data/bili/bili_client.dart';
import 'package:bilisten/src/data/bili/bili_providers.dart';
import 'package:bilisten/src/data/library/in_memory_library_service.dart';
import 'package:bilisten/src/data/library/library_models.dart';
import 'package:bilisten/src/features/library/library_providers.dart';
import 'package:bilisten/src/player/playback_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_bili_adapter.dart';
import '../player/player_ui_test.dart' show FakePlaybackService;

void main() {
  Map<String, dynamic> loadJson(String path) => Map<String, dynamic>.from(
    jsonDecode(File(path).readAsStringSync()) as Map,
  );

  Future<void> settle(WidgetTester tester, [int ms = 300]) async {
    await tester.pump();
    await tester.pump(Duration(milliseconds: ms));
    await tester.pump();
  }

  Future<(FakePlaybackService, InMemoryLibraryService)> pumpApp(
    WidgetTester tester, {
    List<FavoriteRecord>? favorites,
    List<HistoryRecord>? history,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final fakePlayer = FakePlaybackService();
    final fakeLib = InMemoryLibraryService(
      initialFavorites: favorites,
      initialHistory: history,
    );

    final searchFixture = loadJson('test/fixtures/search.json');
    (searchFixture['data']['result'] as List).first['title'] = '测试歌曲 纯享版';
    final viewFixture = loadJson('test/fixtures/view.json');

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
        return jsonResponse(loadJson('test/fixtures/nav.json'));
      }
      if (path.contains('/wbi/search/type')) {
        return jsonResponse(searchFixture);
      }
      if (path.endsWith('/view')) {
        return jsonResponse(viewFixture);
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
          playbackServiceProvider.overrideWithValue(fakePlayer),
          audioHandlerInitProvider.overrideWith((ref) async {}),
          libraryServiceProvider.overrideWithValue(fakeLib),
        ],
        child: const BiListenApp(),
      ),
    );
    await settle(tester, 100);
    return (fakePlayer, fakeLib);
  }

  Future<FakePlaybackService> searchAndOpenDetail(WidgetTester tester) async {
    final searchFixture = loadJson('test/fixtures/search.json');
    final firstBvid =
        (searchFixture['data']['result'] as List).first['bvid'] as String;

    await tester.enterText(find.byType(TextField).first, '测试');
    await tester.tap(find.widgetWithText(FilledButton, '搜索').first);
    await settle(tester, 200);
    await tester.tap(find.text('测试歌曲 纯享版').first);
    await settle(tester, 500);

    expect(firstBvid, isNotEmpty);
    expect(find.byKey(const Key('detail_favorite_button')), findsOneWidget);
    // 返回 FakePlaybackService：由调用方从外部拿
    return FakePlaybackService(); // 占位不用（调用方使用 pumpApp 返回的引用）
  }

  testWidgets('首页无调试角标且收藏/历史/设置三个入口齐全，详情弹窗收藏与取消收藏闭环', (tester) async {
    final (fake, lib) = await pumpApp(tester);
    expect(find.text('阶段 6'), findsNothing);
    expect(find.byKey(const Key('home_favorites_button')), findsOneWidget);
    expect(find.byKey(const Key('home_history_button')), findsOneWidget);
    expect(find.byKey(const Key('home_settings_button')), findsOneWidget);

    await searchAndOpenDetail(tester);

    // 初始未收藏
    expect(find.text('收藏本稿件（本地）'), findsOneWidget);
    final detailFavBtn = find.byKey(const Key('detail_favorite_button'));
    await tester.ensureVisible(detailFavBtn);
    await tester.tap(detailFavBtn);
    await settle(tester);

    var favs = await lib.watchFavorites().first;
    expect(favs, hasLength(1));
    expect(favs.single.bvid, isNotEmpty);
    expect(find.text('已收藏本稿件（点击取消）'), findsOneWidget);

    // 再点取消
    await tester.tap(detailFavBtn);
    await settle(tester);
    favs = await lib.watchFavorites().first;
    expect(favs, isEmpty);
    expect(find.text('收藏本稿件（本地）'), findsOneWidget);

    expect(fake, isNotNull);
  });

  testWidgets('资料库收藏 Tab：按稿件展示，点击起播传入收藏队列，取消收藏后移除', (tester) async {
    final favorites = [
      const FavoriteRecord(
        bvid: 'BV_FAV_1',
        cid: 11,
        title: '收藏曲目一',
        upName: 'UP甲',
        durationSec: 200,
        createdAtMs: 3000,
      ),
      const FavoriteRecord(
        bvid: 'BV_FAV_2',
        cid: null,
        title: '收藏曲目二（无cid自动补第一集）',
        upName: 'UP乙',
        durationSec: 150,
        createdAtMs: 2000,
      ),
    ];
    final (fake, _) = await pumpApp(tester, favorites: favorites);

    await tester.tap(find.byKey(const Key('home_favorites_button')));
    await settle(tester, 450);

    expect(find.text('资料库'), findsOneWidget);
    expect(find.text('收藏曲目一'), findsOneWidget);
    expect(find.text('收藏曲目二（无cid自动补第一集）'), findsOneWidget);

    // 点击第一条收藏直接起播（队列包含 2 条，切下一首也能播）
    await tester.tap(find.byKey(const ValueKey('favorite_card_BV_FAV_1')));
    await settle(tester, 150);
    expect(fake.lastPlayTrack?.bvid, 'BV_FAV_1');
    expect(fake.lastPlayTrack?.cid, 11);
    expect(fake.lastPlayQueue, hasLength(2));

    // 取消第一条收藏
    await tester.tap(find.byKey(const ValueKey('fav_remove_BV_FAV_1')));
    await settle(tester, 150);
    expect(find.byKey(const ValueKey('favorite_card_BV_FAV_1')), findsNothing);
    expect(
      find.byKey(const ValueKey('favorite_card_BV_FAV_2')),
      findsOneWidget,
    );
  });

  testWidgets('资料库历史 Tab：点击历史断点续播并传完整队列，单条删除与清空确认均生效', (tester) async {
    final history = [
      const HistoryRecord(
        id: 1,
        bvid: 'BV_HIS_1',
        cid: 101,
        title: '历史第一首',
        positionSec: 73,
        playedAtMs: 3000,
        durationSec: 300,
      ),
      const HistoryRecord(
        id: 2,
        bvid: 'BV_HIS_2',
        cid: 202,
        title: '历史第二首',
        positionSec: 0,
        playedAtMs: 2000,
        durationSec: 300,
      ),
    ];
    final (fake, _) = await pumpApp(tester, history: history);

    await tester.tap(find.byKey(const Key('home_history_button')));
    await settle(tester, 450);

    expect(find.text('历史第一首'), findsOneWidget);
    expect(find.textContaining('已播至 01:13'), findsOneWidget);

    // 点击历史第一条：断点 73 秒传给播放服务，队列含全部历史
    await tester.tap(find.byKey(const ValueKey('history_card_1')));
    await settle(tester, 150);
    expect(fake.lastPlayTrack?.bvid, 'BV_HIS_1');
    expect(fake.lastInitialPosition, const Duration(seconds: 73));
    expect(fake.lastPlayQueue, hasLength(2));

    // 单条删除 id=1
    await tester.tap(find.byKey(const ValueKey('history_delete_1')));
    await settle(tester, 150);
    expect(find.byKey(const ValueKey('history_card_1')), findsNothing);
    expect(find.byKey(const ValueKey('history_card_2')), findsOneWidget);

    // 清空历史：先点取消，历史仍在；再点确认清空，列表清空
    await tester.tap(find.byKey(const Key('clear_history_button')));
    await settle(tester, 250);
    expect(
      find.byKey(const Key('confirm_clear_history_button')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('cancel_clear_history_button')));
    await settle(tester, 250);
    expect(find.byKey(const ValueKey('history_card_2')), findsOneWidget);

    await tester.tap(find.byKey(const Key('clear_history_button')));
    await settle(tester, 250);
    await tester.tap(find.byKey(const Key('confirm_clear_history_button')));
    await settle(tester, 300);
    expect(find.text('暂无播放历史'), findsOneWidget);
  });

  testWidgets('设置页修改默认音质与循环模式持久化并同步到播放核心，无红线功能入口', (tester) async {
    final (fake, _) = await pumpApp(tester);

    await tester.tap(find.byKey(const Key('home_settings_button')));
    await settle(tester, 450);

    expect(find.text('默认音质'), findsOneWidget);
    expect(find.text('默认循环模式'), findsOneWidget);
    expect(find.text('队列与缓存说明'), findsOneWidget);
    // 1. 先在首屏选择 192K 音质
    final qChip = find.byKey(const Key('settings_quality_k192'));
    await tester.ensureVisible(qChip);
    await settle(tester, 50);
    await tester.tap(qChip);
    await settle(tester, 100);

    // 2. 向下滚动选择单曲循环（用 dragUntilVisible 保证被卸载时能重新构建出来）
    final lChip = find.byKey(const Key('settings_loop_single'));
    await tester.dragUntilVisible(
      lChip,
      find.widgetWithText(ListView, '默认音质'),
      const Offset(0, -120),
    );
    await settle(tester, 50);
    await tester.tap(lChip);
    await settle(tester, 100);

    // 3. 继续向下滚到「关于」断言版本与项目地址（ListView 视口外子项未构建属正常懒加载）
    await tester.dragUntilVisible(
      find.text('关于'),
      find.widgetWithText(ListView, '默认音质'),
      const Offset(0, -200),
    );
    await settle(tester, 100);
    expect(find.text('关于'), findsOneWidget);
    expect(
      find.textContaining('https://github.com/ChenL-eon/BiListen'),
      findsOneWidget,
    );
    expect(find.text(AppInfo.fullVersion), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('biting.settings.default_quality'), 'k192');
    expect(prefs.getString('biting.settings.loop_mode'), 'single');

    // 播放服务同步收到（FakePlaybackService 的 setQuality/setLoopMode 记录）
    expect(fake.qualityCalls, contains(AudioQuality.k192));
    expect(fake.currentState.loopMode, LoopMode.single);
  });
}
