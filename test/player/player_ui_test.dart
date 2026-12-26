import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:biting/src/app/biting_app.dart';
import 'package:biting/src/data/bili/bili_client.dart';
import 'package:biting/src/data/bili/bili_providers.dart';
import 'package:biting/src/data/bili/cookie/cookie_store.dart';
import 'package:biting/src/features/player/player_page.dart';
import 'package:biting/src/player/playback_providers.dart';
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

  @override
  Future<void> playTrack(
    TrackRef track, {
    List<TrackRef>? queue,
    AudioQuality? quality,
  }) async {
    lastPlayTrack = track;
    lastPlayQueue = queue;
    final q = queue ?? <TrackRef>[track];
    final idx = q.indexWhere((e) => e.key == track.key);
    _emit(
      _state.copyWith(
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
        child: const BiTingApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // 搜索出列表
    await tester.enterText(find.byType(TextField), '测试');
    await tester.tap(find.widgetWithText(FilledButton, '搜索'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    // 标题显示阶段 3（区别于旧包）
    expect(find.text('BiTing · 阶段 3'), findsOneWidget);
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

    // 红线与边界检查：不做歌词、不做倍速、不做定时关闭、不做视频画面
    expect(find.textContaining('歌词'), findsNothing);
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
    await tester.tap(find.text('测试歌曲 纯享版'));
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
}
