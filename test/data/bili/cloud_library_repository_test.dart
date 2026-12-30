import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bilisten/src/core/error/bili_exception.dart';
import 'package:bilisten/src/data/bili/bili_providers.dart';
import 'package:bilisten/src/data/bili/cloud_library_repository.dart';
import 'package:bilisten/src/features/library/cloud_library_providers.dart';
import 'package:bilisten/src/features/login/auth_controller.dart';
import 'package:bilisten/src/data/bili/models/bili_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_bili_adapter.dart';

class _FixedAuthController extends AuthController {
  _FixedAuthController(this._state);

  final AuthState _state;

  @override
  AuthState build() => _state;
}

class _MutableAuthController extends AuthController {
  _MutableAuthController(this._current);

  AuthState _current;

  @override
  AuthState build() => _current;

  void setAuth(AuthState next) {
    _current = next;
    state = next;
  }
}

void main() {
  Map<String, dynamic> loadFixture(String name) => Map<String, dynamic>.from(
    jsonDecode(File('test/fixtures/$name').readAsStringSync()) as Map,
  );

  test('云端收藏夹列表：up_mid 参数正确、按 id 字段取 media_id、无 w_rid 签名', () async {
    final adapter = FakeHttpClientAdapter((options) async {
      if (options.uri.path.contains('list-all')) {
        return jsonResponse(loadFixture('fav_folder_list.json'));
      }
      return jsonResponse({'code': 0, 'data': {}});
    });
    final client = buildFakeClient(adapter);
    final repo = CloudLibraryRepository(client);

    final folders = await repo.fetchFavoriteFolders(3461570000001);
    expect(folders, hasLength(2));
    expect(folders.first.id, 2012345678);
    expect(folders.first.fid, 123456789);
    expect(folders.first.id, isNot(folders.first.fid));
    expect(folders.first.mediaCount, 12);

    final req = adapter.requests
        .where((r) => r.uri.path.contains('list-all'))
        .single;
    expect(req.uri.queryParameters['up_mid'], '3461570000001');
    expect(req.uri.queryParameters.containsKey('w_rid'), isFalse);
  });

  test('未提供有效 upMid 时不发网络请求，直接抛未登录异常', () async {
    final adapter = FakeHttpClientAdapter((options) async {
      return jsonResponse(loadFixture('fav_folder_list.json'));
    });
    final repo = CloudLibraryRepository(buildFakeClient(adapter));

    await expectLater(
      repo.fetchFavoriteFolders(0),
      throwsA(isA<BiliApiException>().having((e) => e.code, 'code', -101)),
    );
    expect(adapter.requests, isEmpty);
  });

  test(
    '收藏夹条目：media_id/pn/ps/platform 参数正确、medias 为 null 容错、非视频条目协议层不过滤',
    () async {
      final adapter = FakeHttpClientAdapter((options) async {
        if (options.uri.path.contains('resource/list')) {
          final ps = options.uri.queryParameters['ps'];
          if (ps == '50') {
            return jsonResponse({
              'code': 0,
              'data': {'medias': null, 'has_more': false},
            });
          }
          return jsonResponse(loadFixture('fav_resource_list.json'));
        }
        return jsonResponse({'code': 0, 'data': {}});
      });
      final client = buildFakeClient(adapter);
      final repo = CloudLibraryRepository(client);

      final page = await repo.fetchFolderItems(2012345678, page: 2);
      expect(page.items, hasLength(2), reason: '非视频条目不得在协议层被丢弃');
      expect(page.page, 2);
      expect(page.hasMore, isTrue);

      final normal = page.items.first;
      expect(normal.canPlayAudio, isTrue);
      expect(
        normal.coverUrl,
        'https://i0.hdslb.com/bfs/archive/cloud_cover_1.jpg',
      );
      expect(normal.upperName, '测试音乐人A');
      expect(normal.toTrackRef().cid, isNull, reason: '列表无 cid，交由播放前详情补全');

      final nonVideo = page.items.last;
      expect(nonVideo.type, 3);
      expect(nonVideo.canPlayAudio, isFalse);

      final req = adapter.requests
          .where((r) => r.uri.path.contains('resource/list'))
          .first;
      expect(req.uri.queryParameters['media_id'], '2012345678');
      expect(req.uri.queryParameters['pn'], '2');
      expect(req.uri.queryParameters['platform'], 'web');

      final emptyPage = await repo.fetchFolderItems(2012345678, pageSize: 50);
      expect(emptyPage.items, isEmpty);
      expect(emptyPage.hasMore, isFalse);
    },
  );

  test('云端历史：携带登录 Cookie、游标透传、max=0 时 hasMore=false', () async {
    final adapter = FakeHttpClientAdapter((options) async {
      return jsonResponse(loadFixture('history_cursor.json'));
    });
    final client = buildFakeClient(adapter);
    await client.cookieJar.putManual(
      'SESSDATA',
      'fake_sess_for_cloud_test',
      domain: 'bilibili.com',
    );
    final repo = CloudLibraryRepository(client);

    final page = await repo.fetchHistory(max: 0, viewAt: 0);
    expect(page.items, hasLength(2));
    expect(page.hasMore, isTrue);
    expect(page.nextMax, 1188888888888);
    expect(page.nextViewAt, 1766998800);

    final first = page.items.first;
    expect(first.toTrackRef().cid, 2300000001);
    expect(first.toTrackRef().upName, '测试音乐人C');
    expect(page.items[1].coverUrl, startsWith('https://i2.hdslb.com/'));

    final req = adapter.requests.last;
    expect(
      req.cookie ?? '',
      contains('SESSDATA=fake_sess_for_cloud_test'),
      reason: '云端历史必须携带 CookieJar 中的登录 Cookie',
    );
    expect(req.uri.queryParameters['max'], '0');
    expect(req.uri.queryParameters['business'], '');
  });

  test('云端历史游标 max == 0 时 hasMore=false 且空列表不误判', () async {
    final adapter = FakeHttpClientAdapter((options) async {
      final fixture = loadFixture('history_cursor.json');
      final data = fixture['data'] as Map<String, dynamic>;
      (data['cursor'] as Map<String, dynamic>)['max'] = 0;
      return jsonResponse(fixture);
    });
    final repo = CloudLibraryRepository(buildFakeClient(adapter));
    final page = await repo.fetchHistory(max: 123, viewAt: 456);
    expect(page.hasMore, isFalse);
    expect(page.items, hasLength(2));
  });

  test('风控/未登录错误原样映射为 BiliApiException，不静默吞掉', () async {
    final adapter = FakeHttpClientAdapter((options) async {
      return jsonResponse({'code': -101, 'message': '账号未登录'});
    });
    final repo = CloudLibraryRepository(buildFakeClient(adapter));
    await expectLater(
      repo.fetchHistory(),
      throwsA(isA<BiliApiException>().having((e) => e.code, 'code', -101)),
    );
  });

  test('Riverpod 云端状态：未登录不发请求；登录后加载、loadMore 游标分页去重且游标耗尽后停止请求', () async {
    final adapter = FakeHttpClientAdapter((options) async {
      if (options.uri.path.contains('list-all')) {
        return jsonResponse(loadFixture('fav_folder_list.json'));
      }
      if (options.uri.path.contains('history/cursor')) {
        final max = options.uri.queryParameters['max'];
        if (max == '0' || max == null) {
          return jsonResponse(loadFixture('history_cursor.json'));
        }
        return jsonResponse({
          'code': 0,
          'data': {
            'cursor': {'max': 0, 'view_at': 0},
            'list': [
              // 与上一页重复的一条（同 bvid/cid/viewAt），测试合并去重
              (loadFixture('history_cursor.json')['data'] as Map)['list'][1],
              {
                'title': '第二页新历史（脱敏）',
                'cover': '',
                'duration': 100,
                'author_name': 'UP_E',
                'view_at': 1766991000,
                'history': {
                  'bvid': 'BV1new411c7N',
                  'cid': 2300000099,
                  'business': 'archive',
                },
              },
            ],
          },
        });
      }
      return jsonResponse({'code': 0, 'data': {}});
    });

    // 1) 未登录容器
    final guestContainer = ProviderContainer(
      overrides: [
        biliClientProvider.overrideWithValue(buildFakeClient(adapter)),
        authStateProvider.overrideWith(
          () => _FixedAuthController(const AuthState(isInitializing: false)),
        ),
      ],
    );
    addTearDown(guestContainer.dispose);

    final guestFolders = await guestContainer.read(cloudFoldersProvider.future);
    expect(guestFolders, isEmpty);
    expect(adapter.requests, isEmpty, reason: '未登录不得请求云端接口');

    // 2) 已登录容器
    final authContainer = ProviderContainer(
      overrides: [
        biliClientProvider.overrideWithValue(buildFakeClient(adapter)),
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
      ],
    );
    addTearDown(authContainer.dispose);

    final folders = await authContainer.read(cloudFoldersProvider.future);
    expect(folders, hasLength(2));

    await authContainer.read(cloudHistoryProvider.future);
    final repoState1 = authContainer.read(cloudHistoryProvider).value!;
    expect(repoState1.items, hasLength(2));

    await authContainer.read(cloudHistoryProvider.notifier).loadMore();
    final stateAfterMore = authContainer.read(cloudHistoryProvider).value!;
    expect(stateAfterMore.items, hasLength(3), reason: '重复游标边界项应去重合并');
    expect(stateAfterMore.hasMore, isFalse);
    expect(stateAfterMore.items.last.title, '第二页新历史（脱敏）');

    final beforeStopCount = adapter.countWhere(
      (r) => r.uri.path.contains('history/cursor'),
    );
    await authContainer.read(cloudHistoryProvider.notifier).loadMore();
    final afterStopCount = adapter.countWhere(
      (r) => r.uri.path.contains('history/cursor'),
    );
    expect(afterStopCount, beforeStopCount, reason: '游标耗尽后不得再发分页请求');
  });

  test('真实线上 resource/list 完整 JSON fixture：字段类型与封面 URL 规范化解析吻合', () async {
    final adapter = FakeHttpClientAdapter((options) async {
      return jsonResponse(loadFixture('cloud_fav_resource_online.json'));
    });
    final client = buildFakeClient(adapter);
    final repo = CloudLibraryRepository(client);

    final page = await repo.fetchFolderItems(90917946, pageSize: 5);
    expect(page.items, hasLength(4));
    expect(page.hasMore, isTrue, reason: '线上 has_more 真实类型为 bool');
    expect(
      page.items.first.durationSec,
      229,
      reason: '线上 duration 真实类型为秒数 int',
    );
    for (final item in page.items) {
      expect(item.bvid, startsWith('BV'));
      expect(item.durationSec, greaterThan(0));
      expect(
        item.coverUrl,
        startsWith('https://i'),
        reason: '线上 http:// 封面须规范化为 https://',
      );
      expect(item.upperName, isNotEmpty);
      expect(item.canPlayAudio, isTrue);
      expect(
        item.toTrackRef().cid,
        isNull,
        reason: 'resource/list 无 cid，播放前由详情补全',
      );
    }
  });

  group('9A 云端历史并发与登出回归', () {
    Map<String, dynamic> pagePayload(List<String> bvids, int maxCursor) {
      return {
        'code': 0,
        'data': {
          'cursor': {
            'max': maxCursor,
            'view_at': 1766998800,
            'business': 'archive',
          },
          'list': [
            for (var i = 0; i < bvids.length; i++)
              {
                'title': '曲目_${bvids[i]}',
                'long_title': '',
                'cover': '',
                'duration': 200,
                'author_name': 'UP',
                'view_at': 1766998800 - i,
                'progress': 10,
                'history': {
                  'oid': 1000 + i,
                  'bvid': bvids[i],
                  'cid': 2000 + i,
                  'business': 'archive',
                },
              },
          ],
        },
      };
    }

    test('慢速 loadMore 在 refresh 之后迟到返回时直接丢弃，绝不回滚覆盖新首屏', () async {
      final slowMoreGate = Completer<void>();
      final loadMoreStarted = Completer<void>();
      var cursorHits = 0;

      final adapter = FakeHttpClientAdapter((options) async {
        if (!options.uri.path.contains('history/cursor')) {
          return jsonResponse({'code': 0, 'data': {}});
        }
        cursorHits++;
        if (cursorHits == 1) {
          return jsonResponse(pagePayload(['BVold1', 'BVold2'], 111));
        }
        if (cursorHits == 2) {
          if (!loadMoreStarted.isCompleted) loadMoreStarted.complete();
          await slowMoreGate.future;
          return jsonResponse(pagePayload(['BVold2', 'BVold3'], 222));
        }
        return jsonResponse(pagePayload(['BVfresh1'], 0));
      });

      final container = ProviderContainer(
        overrides: [
          biliClientProvider.overrideWithValue(buildFakeClient(adapter)),
          authStateProvider.overrideWith(
            () => _FixedAuthController(
              const AuthState(
                isInitializing: false,
                profile: UserProfile(mid: 1, uname: 'u', faceUrl: ''),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(cloudHistoryProvider.future);
      final initial = container.read(cloudHistoryProvider).value!;
      expect(initial.items.map((e) => e.bvid), ['BVold1', 'BVold2']);
      expect(initial.hasMore, isTrue);

      final loadFuture = container
          .read(cloudHistoryProvider.notifier)
          .loadMore();
      await loadMoreStarted.future.timeout(const Duration(seconds: 3));

      // loadMore 尚未返回时执行下拉刷新拿到新首屏
      await container.read(cloudHistoryProvider.notifier).refresh();
      expect(
        container.read(cloudHistoryProvider).value!.items.map((e) => e.bvid),
        ['BVfresh1'],
      );

      // 放行旧 loadMore 迟到响应
      slowMoreGate.complete();
      await loadFuture.timeout(const Duration(seconds: 3));

      expect(
        container.read(cloudHistoryProvider).value!.items.map((e) => e.bvid),
        ['BVfresh1'],
        reason: '过期的 loadMore 响应不得把新首屏覆盖回旧列表',
      );
    });

    test('loadMore 在飞期间退出登录触发 rebuild 后，迟到分页结果绝不写回未登录空态', () async {
      final slowMoreGate = Completer<void>();
      final loadMoreStarted = Completer<void>();
      var cursorHits = 0;
      final authCtl = _MutableAuthController(
        const AuthState(
          isInitializing: false,
          profile: UserProfile(mid: 1, uname: 'u', faceUrl: ''),
        ),
      );

      final adapter = FakeHttpClientAdapter((options) async {
        if (!options.uri.path.contains('history/cursor')) {
          return jsonResponse({'code': 0, 'data': {}});
        }
        cursorHits++;
        if (cursorHits == 1) {
          return jsonResponse(pagePayload(['BVold1', 'BVold2'], 111));
        }
        if (!loadMoreStarted.isCompleted) loadMoreStarted.complete();
        await slowMoreGate.future;
        return jsonResponse(pagePayload(['BVold3'], 0));
      });

      final container = ProviderContainer(
        overrides: [
          biliClientProvider.overrideWithValue(buildFakeClient(adapter)),
          authStateProvider.overrideWith(() => authCtl),
        ],
      );
      addTearDown(container.dispose);

      await container.read(cloudHistoryProvider.future);
      final loadFuture = container
          .read(cloudHistoryProvider.notifier)
          .loadMore();
      await loadMoreStarted.future.timeout(const Duration(seconds: 3));

      // 在请求未返回时退出登录：先等未登录空态收敛，再放行迟到的旧分页响应
      authCtl.setAuth(const AuthState(isInitializing: false));
      for (var i = 0; i < 40; i++) {
        final s = container.read(cloudHistoryProvider);
        if (!s.isLoading && (s.value?.items.isEmpty ?? true)) break;
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      expect(
        container.read(cloudHistoryProvider).value?.items ?? const [],
        isEmpty,
        reason: '退出登录后云端历史应立即收敛为未登录空态',
      );

      slowMoreGate.complete();
      await loadFuture.timeout(const Duration(seconds: 3));
      for (var i = 0; i < 10; i++) {
        container.read(cloudHistoryProvider);
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      expect(
        container.read(cloudHistoryProvider).value?.items ?? const [],
        isEmpty,
        reason: '退出登录后旧账号的分页响应绝不写回云端历史',
      );
    });
  });
}
