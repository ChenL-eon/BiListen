import 'dart:convert';
import 'dart:io';

import 'package:bilisten/src/core/theme/tokens.dart';
import 'package:bilisten/src/data/bili/bili_client.dart';
import 'package:bilisten/src/data/bili/bili_providers.dart';
import 'package:bilisten/src/data/bili/cookie/cookie_store.dart';
import 'package:bilisten/src/data/bili/models/bili_models.dart';
import 'package:bilisten/src/data/bili/models/cloud_library_models.dart'
    show CloudFavoriteFolder;
import 'package:bilisten/src/data/library/in_memory_library_service.dart';
import 'package:bilisten/src/features/library/cloud_library_page.dart';
import 'package:bilisten/src/features/library/library_page.dart';
import 'package:bilisten/src/features/library/library_providers.dart';
import 'package:bilisten/src/features/login/auth_controller.dart';
import 'package:bilisten/src/features/login/qr_login_page.dart';
import 'package:bilisten/src/player/playback_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_bili_adapter.dart';
import '../player/player_ui_test.dart' show FakePlaybackService;

class _FixedAuthController extends AuthController {
  _FixedAuthController(this._state);

  final AuthState _state;

  @override
  AuthState build() => _state;
}

void main() {
  Map<String, dynamic> loadJson(String path) => Map<String, dynamic>.from(
    jsonDecode(File(path).readAsStringSync()) as Map,
  );

  Future<void> settle(WidgetTester tester, [int ms = 350]) async {
    await tester.pump();
    await tester.pump(Duration(milliseconds: ms));
    await tester.pump();
    await tester.pump(Duration(milliseconds: ms));
  }

  FakeHttpClientAdapter buildAdapter() {
    return FakeHttpClientAdapter((options) async {
      final path = options.uri.path;
      if (path.contains('list-all')) {
        return jsonResponse(loadJson('test/fixtures/fav_folder_list.json'));
      }
      if (path.contains('resource/list')) {
        return jsonResponse(loadJson('test/fixtures/fav_resource_list.json'));
      }
      if (path.contains('history/cursor')) {
        return jsonResponse(loadJson('test/fixtures/history_cursor.json'));
      }
      if (path.contains('qrcode/generate')) {
        return jsonResponse({
          'code': 0,
          'data': {
            'url': 'https://passport.bilibili.com/h5/login?k=cloud_test',
            'qrcode_key': 'cloudtestkey123456',
          },
        });
      }
      if (path.contains('qrcode/poll')) {
        return jsonResponse({
          'code': 0,
          'data': {'code': 86101, 'message': '未扫码'},
        });
      }
      if (path.contains('/nav')) {
        return jsonResponse({
          'code': -101,
          'message': '账号未登录',
          'data': {'isLogin': false},
        });
      }
      return jsonResponse({'code': 0, 'data': {}});
    });
  }

  Future<(FakePlaybackService, InMemoryLibraryService, FakeHttpClientAdapter)>
  pumpLibrary(WidgetTester tester, {required bool loggedIn}) async {
    final fakePlayer = FakePlaybackService();
    final fakeLib = InMemoryLibraryService();
    final adapter = buildAdapter();

    final authState = loggedIn
        ? const AuthState(
            isInitializing: false,
            profile: UserProfile(
              mid: 3461570000001,
              uname: '测试用户',
              faceUrl: '',
            ),
          )
        : const AuthState(isInitializing: false);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cookieStoreProvider.overrideWithValue(InMemoryCookieStore()),
          biliClientProvider.overrideWith((ref) {
            final client = BiliClient(cookieJar: ref.watch(cookieJarProvider));
            client.dio.httpClientAdapter = adapter;
            return client;
          }),
          authStateProvider.overrideWith(() => _FixedAuthController(authState)),
          playbackServiceProvider.overrideWithValue(fakePlayer),
          audioHandlerInitProvider.overrideWith((ref) async {}),
          libraryServiceProvider.overrideWithValue(fakeLib),
        ],
        child: MaterialApp(
          theme: AppTokens.lightTheme(),
          home: const LibraryPage(),
        ),
      ),
    );
    await settle(tester, 200);
    return (fakePlayer, fakeLib, adapter);
  }

  testWidgets('本地收藏与历史两个原有 Tab 原样保留，新增第 3 个「云端」Tab', (tester) async {
    await pumpLibrary(tester, loggedIn: false);
    expect(find.text('本地收藏'), findsWidgets);
    expect(find.text('播放历史'), findsWidgets);
    expect(find.byKey(const Key('library_cloud_tab')), findsOneWidget);
    // 本地 Tab 默认选中，游客空态可见
    expect(find.text('暂无本地收藏'), findsOneWidget);
  });

  testWidgets('未登录点「云端」显示登录引导，点击跳扫码登录页且返回后取消轮询无请求云端接口', (tester) async {
    final (_, _, adapter) = await pumpLibrary(tester, loggedIn: false);

    await tester.tap(find.byKey(const Key('library_cloud_tab')));
    await settle(tester);

    expect(find.text('登录后查看 B 站云端'), findsOneWidget);
    expect(find.byKey(const Key('cloud_login_button')), findsOneWidget);
    expect(adapter.countWhere((r) => r.uri.path.contains('/x/v3/fav/')), 0);
    expect(adapter.countWhere((r) => r.uri.path.contains('history/cursor')), 0);

    await tester.tap(find.byKey(const Key('cloud_login_button')));
    await settle(tester, 300);
    expect(find.byType(QrLoginPage), findsOneWidget);

    // 关闭扫码页：点击页面自带「取消」按钮走 _closePage -> cancelSession（防孤儿轮询 Timer）
    await tester.tap(find.text('取消').last);
    await settle(tester, 300);
    expect(find.byType(QrLoginPage), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('已登录浏览云端收藏与历史：可起播、可进收藏夹、非视频条目保留提示且绝不改本地库', (tester) async {
    final (fakePlayer, fakeLib, adapter) = await pumpLibrary(
      tester,
      loggedIn: true,
    );

    await tester.tap(find.byKey(const Key('library_cloud_tab')));
    await settle(tester);

    // 默认显示「云端收藏夹」两个收藏夹，此时尚未请求云端历史
    expect(find.text('纯音乐循环（脱敏）'), findsOneWidget);
    expect(find.text('默认收藏夹（脱敏）'), findsOneWidget);
    expect(adapter.countWhere((r) => r.uri.path.contains('history/cursor')), 0);

    // 切到「云端历史」
    await tester.tap(find.byKey(const Key('cloud_subtab_history')));
    await settle(tester);
    expect(find.text('云端历史歌曲一（脱敏）'), findsOneWidget);

    // 点击第一条历史：应按 fixture 的 progress=60 断点续播，且携带 history.cid
    await tester.tap(
      find.byKey(const ValueKey('cloud_hist_BV1yy411c7mE_2300000001_0')),
    );
    await settle(tester, 200);
    expect(fakePlayer.lastPlayTrack?.bvid, 'BV1yy411c7mE');
    expect(fakePlayer.lastPlayTrack?.cid, 2300000001);
    expect(fakePlayer.lastInitialPosition, const Duration(seconds: 60));

    // 切回云端收藏夹并点开第一个收藏夹二级页
    await tester.tap(find.byKey(const Key('cloud_subtab_folders')));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('cloud_folder_2012345678')));
    await settle(tester, 500);

    expect(find.byType(CloudFolderDetailPage), findsOneWidget);
    expect(
      adapter.countWhere(
        (r) =>
            r.uri.path.contains('resource/list') &&
            r.uri.queryParameters['media_id'] == '2012345678',
      ),
      1,
      reason: '二级页应按收藏夹的 id 作为 media_id 请求',
    );

    // 非视频条目在 UI 保留展示，点击只提示不触发播放
    final nonVideoFinder = find.byKey(const ValueKey('cloud_media_2200000002'));
    expect(nonVideoFinder, findsOneWidget);
    await tester.ensureVisible(nonVideoFinder);
    await tester.pump(const Duration(milliseconds: 100));
    fakePlayer.lastPlayTrack = null;
    await tester.tap(nonVideoFinder);
    await settle(tester, 400);
    expect(fakePlayer.lastPlayTrack, isNull);
    expect(find.textContaining('非视频稿件（类型 3）'), findsOneWidget);

    // 正常视频条目点击可起播（cid 为 null 交给播放前详情补全）
    final normalCard = find.byKey(const ValueKey('cloud_media_4160000001'));
    await tester.tap(normalCard);
    await settle(tester, 200);
    expect(fakePlayer.lastPlayTrack?.bvid, 'BV1xx411c7mD');
    expect(fakePlayer.lastPlayTrack?.cid, isNull);

    // 「播放列表」只把可起播的视频稿件放入队列
    await tester.tap(find.byKey(const Key('cloud_folder_play_all_button')));
    await settle(tester, 200);
    expect(fakePlayer.lastPlayQueue, isNotNull);
    expect(fakePlayer.lastPlayQueue, hasLength(1));

    // 核心验收：浏览与起播云端列表，本身绝不向本地收藏/历史库写入任何记录
    expect(await fakeLib.watchFavorites().first, isEmpty);
    expect(await fakeLib.watchHistory().first, isEmpty);

    // 退出二级页清理
    Navigator.of(tester.element(find.byType(CloudFolderDetailPage))).pop();
    await settle(tester, 300);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('收藏夹二级页跨页重复稿件按 id 去重合并，不产生重复 ValueKey 或多余条目', (tester) async {
    final adapter = FakeHttpClientAdapter((options) async {
      final path = options.uri.path;
      if (path.contains('resource/list')) {
        final pn = int.tryParse(options.uri.queryParameters['pn'] ?? '1') ?? 1;
        final List<int> ids = pn == 1
            ? [for (var i = 5001; i <= 5015; i++) i]
            : [5015, 5016, 5017]; // 5015 跨页重复
        return jsonResponse({
          'code': 0,
          'data': {
            'medias': [
              for (final id in ids)
                {
                  'id': id,
                  'type': 2,
                  'title': '云端曲目$id',
                  'cover': '',
                  'intro': '',
                  'duration': 200,
                  'bvid': 'BVtest$id',
                  'upper': {'mid': 1, 'name': 'UP主', 'face': ''},
                  'attr': 0,
                },
            ],
            'has_more': pn == 1,
          },
        });
      }
      return jsonResponse({'code': 0, 'data': {}});
    });
    final fakePlayer = FakePlaybackService();
    final fakeLib = InMemoryLibraryService();
    addTearDown(fakePlayer.dispose);
    addTearDown(fakeLib.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cookieStoreProvider.overrideWithValue(InMemoryCookieStore()),
          biliClientProvider.overrideWith((ref) {
            final client = BiliClient(cookieJar: ref.watch(cookieJarProvider));
            client.dio.httpClientAdapter = adapter;
            return client;
          }),
          authStateProvider.overrideWith(
            () => _FixedAuthController(
              const AuthState(
                isInitializing: false,
                profile: UserProfile(
                  mid: 3461570000001,
                  uname: '测试用户',
                  faceUrl: '',
                ),
              ),
            ),
          ),
          playbackServiceProvider.overrideWithValue(fakePlayer),
          audioHandlerInitProvider.overrideWith((ref) async {}),
          libraryServiceProvider.overrideWithValue(fakeLib),
        ],
        child: const MaterialApp(
          home: CloudFolderDetailPage(
            folder: CloudFavoriteFolder(
              id: 2012345678,
              fid: 123456789,
              mid: 3461570000001,
              title: '纯音乐循环',
              mediaCount: 17,
            ),
          ),
        ),
      ),
    );
    await settle(tester, 500);
    expect(find.byType(CloudFolderDetailPage), findsOneWidget);

    // 下滑触底加载第 2 页
    for (var attempt = 0; attempt < 4; attempt++) {
      await tester.fling(
        find.byType(ListView).last,
        const Offset(0, -2500),
        8000,
      );
      await settle(tester, 400);
      final page2Count = adapter.countWhere(
        (r) =>
            r.uri.path.contains('resource/list') &&
            r.uri.queryParameters['pn'] == '2',
      );
      if (page2Count >= 1) {
        await settle(tester, 300);
        break;
      }
    }

    final page2Count = adapter.countWhere(
      (r) =>
          r.uri.path.contains('resource/list') &&
          r.uri.queryParameters['pn'] == '2',
    );
    expect(page2Count, greaterThanOrEqualTo(1), reason: '应已触发第 2 页加载');
    expect(tester.takeException(), isNull, reason: '跨页重复条目不得引发重复 Key 渲染异常');

    final listViews = tester
        .widgetList<ListView>(find.byType(ListView))
        .toList();
    // ListView.separated 的 SliverChildBuilderDelegate.childCount = 2 * itemCount - 1，
    // 去重后 _items 为 5001..5017 共 17 个唯一条目 → itemCount = 18 → childCount = 35（若未去重 18 条则为 37）。
    final delegate =
        listViews.last.childrenDelegate as SliverChildBuilderDelegate;
    expect(delegate.childCount, 35);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
