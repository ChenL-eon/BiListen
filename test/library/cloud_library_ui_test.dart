import 'dart:convert';
import 'dart:io';

import 'package:biting/src/core/theme/tokens.dart';
import 'package:biting/src/data/bili/bili_client.dart';
import 'package:biting/src/data/bili/bili_providers.dart';
import 'package:biting/src/data/bili/cookie/cookie_store.dart';
import 'package:biting/src/data/bili/models/bili_models.dart';
import 'package:biting/src/data/library/in_memory_library_service.dart';
import 'package:biting/src/features/library/cloud_library_page.dart';
import 'package:biting/src/features/library/library_page.dart';
import 'package:biting/src/features/library/library_providers.dart';
import 'package:biting/src/features/login/auth_controller.dart';
import 'package:biting/src/features/login/qr_login_page.dart';
import 'package:biting/src/player/playback_providers.dart';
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
}
