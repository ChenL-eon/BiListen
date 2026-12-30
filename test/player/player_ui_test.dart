import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bilisten/src/app/bilisten_app.dart';
import 'package:bilisten/src/data/bili/bili_client.dart';
import 'package:bilisten/src/data/bili/bili_providers.dart';
import 'package:bilisten/src/data/bili/cookie/cookie_store.dart';
import 'package:bilisten/src/features/player/player_page.dart';
import 'package:bilisten/src/features/player/queue_page.dart';
import 'package:bilisten/src/player/playback_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_bili_adapter.dart';

/// 纯内存假播放服务：Widget 测试中绝不触碰 just_audio / audio_service 原生插件。
class FakePlaybackService implements PlaybackService {
  final StreamController<PlaybackState> _controller =
      StreamController<PlaybackState>.broadcast();

  PlaybackState _state = PlaybackState.initial();
  TrackRef? lastPlayTrack;
  List<TrackRef>? lastPlayQueue;
  final List<AudioQuality> qualityCalls = <AudioQuality>[];

  @override
  Stream<PlaybackState> get stateStream => _controller.stream;

  @override
  PlaybackState get currentState => _state;

  void _emit(PlaybackState next) {
    _state = next;
    _controller.add(next);
  }

  /// 测试辅助：模拟底层引擎解析出真实分集时长并推送（对应 mpv/just_audio duration 事件）。
  void emitDurationForTest(Duration d) {
    _emit(_state.copyWith(duration: d));
  }

  Duration lastInitialPosition = Duration.zero;

  @override
  Future<void> playTrack(
    TrackRef track, {
    List<TrackRef>? queue,
    AudioQuality? quality,
    Duration initialPosition = Duration.zero,
  }) async {
    lastInitialPosition = initialPosition;
    lastPlayTrack = track;
    lastPlayQueue = queue;
    final q = queue ?? <TrackRef>[track];
    final idx = q.indexWhere((e) => e.key == track.key);
    _emit(
      _state.copyWith(
        position: initialPosition,
        status: PlaybackStatus.playing,
        currentTrack: track,
        queue: q,
        queueIndex: idx < 0 ? 0 : idx,
        duration: Duration(seconds: track.durationSec),
        quality: quality ?? _state.quality,
        clearError: true,
      ),
    );
  }

  @override
  Future<void> playPause() async {
    _emit(
      _state.copyWith(
        status: _state.status == PlaybackStatus.playing
            ? PlaybackStatus.paused
            : PlaybackStatus.playing,
      ),
    );
  }

  @override
  Future<void> play() => playPause();

  @override
  Future<void> pause() async {
    _emit(_state.copyWith(status: PlaybackStatus.paused));
  }

  @override
  Future<void> next() async {
    if (_state.queue.isEmpty) return;
    final nextIdx = (_state.queueIndex + 1) % _state.queue.length;
    await playFromQueue(nextIdx);
  }

  @override
  Future<void> previous() async {
    if (_state.queue.isEmpty) return;
    final prevIdx =
        (_state.queueIndex - 1 + _state.queue.length) % _state.queue.length;
    await playFromQueue(prevIdx);
  }

  @override
  Future<void> seekTo(Duration position) async {
    _emit(_state.copyWith(position: position));
  }

  @override
  Future<void> setVolume(double volume) async {
    _emit(_state.copyWith(volume: volume));
  }

  @override
  Future<void> setQuality(AudioQuality quality) async {
    qualityCalls.add(quality);
    _emit(_state.copyWith(quality: quality));
  }

  @override
  Future<void> setLoopMode(LoopMode mode) async {
    _emit(_state.copyWith(loopMode: mode));
  }

  @override
  Future<void> playFromQueue(int index) async {
    if (index < 0 || index >= _state.queue.length) return;
    _emit(
      _state.copyWith(
        status: PlaybackStatus.playing,
        currentTrack: _state.queue[index],
        queueIndex: index,
      ),
    );
  }

  @override
  Future<void> appendToQueue(List<TrackRef> tracks) async {
    if (tracks.isEmpty) return;
    if (_state.status != PlaybackStatus.idle &&
        _state.currentTrack != null &&
        _state.queue.isNotEmpty) {
      _emit(
        _state.copyWith(
          queue: List<TrackRef>.unmodifiable(<TrackRef>[
            ..._state.queue,
            ...tracks,
          ]),
        ),
      );
    } else {
      await playTrack(tracks.first, queue: tracks);
    }
  }

  @override
  Future<void> playNextInQueue(TrackRef track) async {
    if (_state.status == PlaybackStatus.idle ||
        _state.currentTrack == null ||
        _state.queue.isEmpty) {
      await playTrack(track, queue: <TrackRef>[track]);
      return;
    }
    final curIdx = _state.queueIndex;
    if (curIdx < 0 || curIdx >= _state.queue.length) return;
    if (_state.queue[curIdx].key == track.key) return;
    if (curIdx + 1 < _state.queue.length &&
        _state.queue[curIdx + 1].key == track.key) {
      return;
    }
    final q = List<TrackRef>.of(_state.queue)..insert(curIdx + 1, track);
    _emit(_state.copyWith(queue: List<TrackRef>.unmodifiable(q)));
  }

  @override
  Future<void> removeQueueItem(int index) async {
    if (index < 0 || index >= _state.queue.length) return;
    final q = List<TrackRef>.of(_state.queue)..removeAt(index);
    if (index == _state.queueIndex && _state.currentTrack != null) {
      if (q.isEmpty) {
        await stop();
      } else {
        final target = index < q.length ? index : q.length - 1;
        await playTrack(q[target], queue: q);
        // 修正 playTrack 可能重排到首位的逻辑，强制指定下标状态。
        _emit(
          _state.copyWith(
            queue: List<TrackRef>.unmodifiable(q),
            queueIndex: target,
            currentTrack: q[target],
          ),
        );
      }
      return;
    }
    var curIdx = _state.queueIndex;
    if (index < curIdx) curIdx -= 1;
    _emit(
      _state.copyWith(
        queue: List<TrackRef>.unmodifiable(q),
        queueIndex: q.isEmpty ? -1 : curIdx.clamp(0, q.length - 1),
      ),
    );
  }

  final List<String> moveCalls = <String>[];

  @override
  Future<void> moveQueueItem(int oldIndex, int newIndex) async {
    moveCalls.add('$oldIndex->$newIndex');
    if (oldIndex < 0 ||
        oldIndex >= _state.queue.length ||
        newIndex < 0 ||
        newIndex >= _state.queue.length ||
        oldIndex == newIndex) {
      return;
    }
    final q = List<TrackRef>.of(_state.queue);
    final curObj = (_state.queueIndex >= 0 && _state.queueIndex < q.length)
        ? q[_state.queueIndex]
        : null;
    final item = q.removeAt(oldIndex);
    q.insert(newIndex, item);
    var curIdx = _state.queueIndex;
    if (curObj != null) {
      final found = q.indexWhere((e) => identical(e, curObj));
      if (found >= 0) curIdx = found;
    }
    _emit(
      _state.copyWith(
        queue: List<TrackRef>.unmodifiable(q),
        queueIndex: curIdx,
      ),
    );
  }

  @override
  Future<void> clearQueue({bool keepCurrent = true}) async {
    if (keepCurrent &&
        _state.currentTrack != null &&
        _state.queue.isNotEmpty &&
        _state.status != PlaybackStatus.idle) {
      final cur = _state.queue[_state.queueIndex];
      _emit(
        _state.copyWith(
          queue: List<TrackRef>.unmodifiable(<TrackRef>[cur]),
          queueIndex: 0,
        ),
      );
    } else {
      await stop();
    }
  }

  @override
  Future<void> stop() async {
    _emit(PlaybackState.initial());
  }

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}

void main() {
  Map<String, dynamic> loadJson(String path) => Map<String, dynamic>.from(
    jsonDecode(File(path).readAsStringSync()) as Map,
  );

  Future<FakePlaybackService> pumpHome(WidgetTester tester) async {
    final fakePlayer = FakePlaybackService();
    final searchFixture = loadJson('test/fixtures/search.json');
    (searchFixture['data']['result'] as List).first['title'] = '测试歌曲 纯享版';
    final firstBvid =
        (searchFixture['data']['result'] as List).first['bvid'] as String;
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
        ],
        child: const BiListenApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // 搜索出列表
    await tester.enterText(find.byType(TextField), '测试');
    await tester.tap(find.widgetWithText(FilledButton, '搜索'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    // 方案 A：移除首页硬编码「阶段 6」调试角标，保留品牌标题
    expect(find.text('阶段 6'), findsNothing);
    expect(firstBvid, isNotEmpty);
    return fakePlayer;
  }

  testWidgets('快捷起播出现底部迷你播放条，点进全屏播放页切音质/循环且无任何红线功能入口', (tester) async {
    final fake = await pumpHome(tester);

    // 未播放时不显示迷你播放条
    expect(find.byKey(const Key('mini_player_bar')), findsNothing);

    // 点击第一条搜索结果的快捷播放按钮
    final firstBvidForKey =
        ((loadJson('test/fixtures/search.json')['data']['result'] as List)
                .first['bvid'])
            as String;
    final quickBtn = find.byKey(Key('quick_play_$firstBvidForKey'));
    await tester.tap(quickBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(fake.lastPlayTrack, isNotNull);
    expect(find.byKey(const Key('mini_player_bar')), findsOneWidget);

    // 点击迷你条进入全屏播放页
    await tester.tap(find.byKey(const Key('mini_player_bar')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(PlayerPage), findsOneWidget);
    expect(find.byKey(const Key('player_play_pause_button')), findsOneWidget);
    expect(find.byKey(const Key('player_next_button')), findsOneWidget);
    expect(find.byKey(const Key('player_previous_button')), findsOneWidget);
    expect(find.byKey(const Key('player_loop_button')), findsOneWidget);

    // 边界检查：二期 9C 已开放 LRC 歌词切换入口（默认仍为黑胶视图）；仍不做倍速、定时关闭与视频画面。
    expect(find.byKey(const Key('player_tab_lyrics')), findsOneWidget);
    expect(find.byKey(const Key('player_tab_vinyl')), findsOneWidget);
    expect(find.textContaining('倍速'), findsNothing);
    expect(find.textContaining('定时'), findsNothing);

    // 点击 64K 音质 Chip 调用 setQuality
    final k64Chip = find.byKey(const Key('quality_chip_k64'));
    await tester.ensureVisible(k64Chip);
    await tester.tap(k64Chip);
    await tester.pump();
    expect(fake.qualityCalls, contains(AudioQuality.k64));

    // 点击循环按钮从 list 切到 single
    await tester.tap(find.byKey(const Key('player_loop_button')));
    await tester.pump();
    expect(fake.currentState.loopMode, LoopMode.single);

    // 返回首页，迷你条依然常驻底部
    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('mini_player_bar')), findsOneWidget);
  });

  testWidgets('详情弹窗支持播放全部与点击指定分集起播并传入完整队列', (tester) async {
    final fake = await pumpHome(tester);

    // 点开第一条卡片进详情 bottom sheet
    final cardText = find.text('1. 001. 安和桥 - 宋冬野');
    await tester.tap(find.text('测试歌曲 纯享版').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byKey(const Key('play_all_button')), findsOneWidget);
    expect(cardText, findsOneWidget);

    // 点击第 2 集直接起播第 2 集，队列含 3 集
    final ep1 = find.byKey(const Key('episode_item_1'));
    await tester.ensureVisible(ep1);
    await tester.tap(ep1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(fake.lastPlayTrack?.cid, 27451787637);
    expect(fake.lastPlayQueue?.length, 3);
    expect(find.byKey(const Key('mini_player_bar')), findsOneWidget);
  });

  testWidgets('详情追加到队列 + 迷你条直达队列页：跳播、删除、拖拽排序、清空待播全链路', (tester) async {
    final fake = await pumpHome(tester);
    final firstBvid =
        ((loadJson('test/fixtures/search.json')['data']['result'] as List)
                .first['bvid'])
            as String;

    // 1. 快捷起播 1 首，底部出现迷你播放条及队列按钮
    await tester.tap(find.byKey(Key('quick_play_$firstBvid')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('mini_queue_button')), findsOneWidget);

    // 2. 点开详情弹窗点击「追加到队列」把 3 集追加到末尾（不打断当前播放）
    await tester.tap(find.text('测试歌曲 纯享版').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final appendBtn = find.byKey(const Key('append_all_button'));
    await tester.ensureVisible(appendBtn);
    await tester.tap(appendBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(fake.currentState.queue.length, 4);
    expect(find.textContaining('已追加 3 集'), findsOneWidget);

    // 3. 点底部迷你条的队列按钮直达队列管理页
    await tester.tap(find.byKey(const Key('mini_queue_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(QueuePage), findsOneWidget);
    expect(find.text('播放队列（4）'), findsOneWidget);

    // 红线检查：队列页无歌词/倍速/定时
    expect(find.textContaining('歌词'), findsNothing);
    expect(find.textContaining('倍速'), findsNothing);
    expect(find.textContaining('定时'), findsNothing);

    // 4. 点击第 2 项（index 1，即详情第 1 集）跳播
    await tester.tap(find.byKey(const Key('queue_item_1')));
    await tester.pump();
    expect(fake.currentState.queueIndex, 1);
    expect(fake.currentState.currentTrack?.cid, 27451787552);

    // 5. 删除第 0 项（非当前项）：队列变 3 首，当前首 cid 不变、下标前移到 0
    await tester.tap(find.byKey(const Key('queue_remove_0')));
    await tester.pump();
    expect(fake.currentState.queue.length, 3);
    expect(fake.currentState.queueIndex, 0);
    expect(fake.currentState.currentTrack?.cid, 27451787552);

    // 6. 真实手柄拖拽测试：按住第 2 项（index 2）手柄向上拖过第 0 项
    final curTrackBeforeDrag = fake.currentState.currentTrack;
    final handleFinder = find.byKey(const Key('queue_drag_2'));
    await tester.ensureVisible(handleFinder);
    await tester.pump();
    final startPoint = tester.getCenter(handleFinder);
    final gesture = await tester.startGesture(startPoint);
    for (var step = 0; step < 8; step++) {
      await gesture.moveBy(const Offset(0, -26));
      await tester.pump(const Duration(milliseconds: 40));
    }
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(fake.moveCalls, isNotEmpty, reason: '拖拽手柄应触发 moveQueueItem');
    expect(
      identical(fake.currentState.currentTrack, curTrackBeforeDrag),
      isTrue,
      reason: '拖拽排序绝不能改变正在播放的曲目或打断播放',
    );

    // 7. 清空待播：弹窗确认后只剩当前正在播放的 1 首继续播
    await tester.tap(find.byKey(const Key('queue_clear_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('清空待播队列？'), findsOneWidget);
    await tester.tap(find.byKey(const Key('queue_clear_confirm')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(fake.currentState.queue.length, 1);
    expect(fake.currentState.currentTrack?.cid, 27451787552);
    expect(fake.currentState.status, PlaybackStatus.playing);
    expect(find.text('播放队列（1）'), findsOneWidget);
  });

  testWidgets('详情选集「下一首播放」插到当前曲目之后，切下一首时立即播放该集', (tester) async {
    final fake = await pumpHome(tester);
    final firstBvid =
        ((loadJson('test/fixtures/search.json')['data']['result'] as List)
                .first['bvid'])
            as String;

    // 先快捷起播一首（单曲队列）
    await tester.tap(find.byKey(Key('quick_play_$firstBvid')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final originalCid = fake.currentState.currentTrack?.cid;

    // 打开详情，点第 2 集的「下一首播放」按钮（不点整行立即播放）
    await tester.tap(find.text('测试歌曲 纯享版').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final playNextBtn = find.byKey(const Key('episode_play_next_1'));
    await tester.ensureVisible(playNextBtn);
    await tester.tap(playNextBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // 当前播放曲目完全没被打断，队列变成 2 首且插入项在第 1 位
    expect(fake.currentState.queue.length, 2);
    expect(fake.currentState.queueIndex, 0);
    expect(fake.currentState.currentTrack?.cid, originalCid);
    expect(fake.currentState.queue[1].cid, 27451787637);

    // 点迷你条「下一首」-> 切到刚插入的第 2 集
    await tester.tap(find.byKey(const Key('mini_next')));
    await tester.pump();
    expect(fake.currentState.currentTrack?.cid, 27451787637);
  });
}
