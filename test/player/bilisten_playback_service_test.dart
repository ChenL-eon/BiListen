import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bilisten/src/core/error/bili_exception.dart';
import 'package:bilisten/src/data/bili/content_repository.dart';
import 'package:bilisten/src/player/audio_engine.dart';
import 'package:bilisten/src/player/bilisten_playback_service.dart';
import 'package:bilisten/src/player/playback_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_bili_adapter.dart';

class FakeLoadCall {
  const FakeLoadCall({
    required this.url,
    required this.headers,
    required this.initialPosition,
    required this.tag,
  });

  final String url;
  final Map<String, String> headers;
  final Duration initialPosition;
  final String tag;
}

/// 纯 Dart 模拟音频引擎：绝不触碰任何原生播放插件。
class FakeAudioEngine implements AudioEngine {
  final StreamController<EngineEvent> _controller =
      StreamController<EngineEvent>.broadcast();

  final List<FakeLoadCall> loads = <FakeLoadCall>[];
  final List<Duration> seeks = <Duration>[];
  final List<double> volumes = <double>[];
  int playCalls = 0;
  int pauseCalls = 0;
  int stopCalls = 0;
  bool disposed = false;
  bool autoEmitPlaying = true;

  Future<void> Function(FakeLoadCall call, int index)? onLoad;

  @override
  Stream<EngineEvent> get events => _controller.stream;

  @override
  Future<void> load({
    required String url,
    required Map<String, String> headers,
    required Duration initialPosition,
    required String tag,
  }) async {
    final record = FakeLoadCall(
      url: url,
      headers: headers,
      initialPosition: initialPosition,
      tag: tag,
    );
    loads.add(record);
    if (onLoad != null) {
      await onLoad!(record, loads.length);
    }
  }

  @override
  Future<void> play() async {
    playCalls++;
    if (autoEmitPlaying) {
      _controller.add(EngineEvent.playingChanged(true));
    }
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
    _controller.add(EngineEvent.playingChanged(false));
  }

  @override
  Future<void> seek(Duration position) async {
    seeks.add(position);
    _controller.add(EngineEvent.position(position));
  }

  @override
  Future<void> setVolume(double volume) async {
    volumes.add(volume);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await _controller.close();
  }

  void emitPosition(Duration position) =>
      _controller.add(EngineEvent.position(position));

  void emitError(String message) => _controller.add(EngineEvent.error(message));

  void emitCompleted() {
    _controller.add(EngineEvent.completed());
  }

  /// 测试直接注入原始引擎事件（如缓冲开始/结束、播放状态事件序列）。
  void emitEvent(EngineEvent event) => _controller.add(event);
}

Map<String, dynamic> loadFixture(String name) => Map<String, dynamic>.from(
  jsonDecode(File('test/fixtures/$name').readAsStringSync()) as Map,
);

({
  ContentRepository repo,
  FakeHttpClientAdapter adapter,
  List<Uri> playurlRequests,
})
buildOfflineBiliEnv({
  Map<String, int>? playurlDelaysMs,
  Map<String, int>? playurlForceCode,
}) {
  final playurlRequests = <Uri>[];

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
      return jsonResponse(loadFixture('nav.json'));
    }
    if (path.endsWith('/view')) {
      final fixture = loadFixture('view.json');
      final data = Map<String, dynamic>.from(fixture['data'] as Map);
      final bvid = options.uri.queryParameters['bvid'] ?? 'BV1test';
      data['bvid'] = bvid;
      data['title'] = '稿件 $bvid';
      return jsonResponse({'code': 0, 'data': data});
    }
    if (path.contains('/playurl')) {
      playurlRequests.add(options.uri);
      final bvid = options.uri.queryParameters['bvid'] ?? '';
      final cid = options.uri.queryParameters['cid'] ?? '0';
      final delay = playurlDelaysMs?[bvid] ?? 0;
      if (delay > 0) {
        await Future<void>.delayed(Duration(milliseconds: delay));
      }
      final forceCode = playurlForceCode?[bvid];
      if (forceCode != null && forceCode != 0) {
        return jsonResponse({
          'code': forceCode,
          'message': '模拟接口业务错误 $forceCode',
        });
      }
      final fixture = loadFixture('playurl.json');
      final data = Map<String, dynamic>.from(fixture['data'] as Map);
      final dash = Map<String, dynamic>.from(data['dash'] as Map);
      final audios = (dash['audio'] as List).map((a) {
        final m = Map<String, dynamic>.from(a as Map);
        final id = m['id'];
        m['base_url'] = 'https://upos.test/$cid-$id.m4s?deadline=2000000000';
        return m;
      }).toList();
      dash['audio'] = audios;
      data['dash'] = dash;
      return jsonResponse({'code': 0, 'data': data});
    }
    return jsonResponse({'code': 0, 'data': {}});
  });

  final client = buildFakeClient(adapter);
  final repo = ContentRepository(client, riskRetryDelay: Duration.zero);
  return (repo: repo, adapter: adapter, playurlRequests: playurlRequests);
}

void main() {
  // 普通 test 跑在真实事件循环上（testWidgets 的 FakeAsync 会让 dio 内部 Timer 无法推进）。
  const timeout = Timeout(Duration(seconds: 10));

  late List<BiListenPlaybackService> toDispose;

  setUp(() {
    toDispose = <BiListenPlaybackService>[];
  });

  tearDown(() async {
    for (final s in toDispose) {
      await s.dispose();
    }
  });

  BiListenPlaybackService buildService(
    FakeAudioEngine engine,
    ContentRepository repo, {
    DateTime Function()? clock,
    Duration prefetchDelay = const Duration(seconds: 5),
  }) {
    final s = BiListenPlaybackService(
      playerEngine: engine,
      contentRepository: repo,
      clock: clock,
      retryDelay: Duration.zero,
      prefetchDelay: prefetchDelay,
    );
    toDispose.add(s);
    return s;
  }

  const t0 = TrackRef(
    bvid: 'BV01',
    cid: 101,
    title: '曲目A',
    upName: 'UP主',
    durationSec: 200,
  );
  const t1 = TrackRef(
    bvid: 'BV02',
    cid: 102,
    title: '曲目B',
    upName: 'UP主',
    durationSec: 200,
  );
  const t2 = TrackRef(
    bvid: 'BV03',
    cid: 103,
    title: '曲目C',
    upName: 'UP主',
    durationSec: 200,
  );
  const queue3 = <TrackRef>[t0, t1, t2];

  test('起播成功：按 auto 选最高档 30280，并携带桌面 UA/Referer/Origin 防盗链头', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo);

    await service.playTrack(t0, queue: queue3);

    final s = service.currentState;
    expect(s.status, PlaybackStatus.playing);
    expect(s.currentTrack?.bvid, 'BV01');
    expect(s.queueIndex, 0);
    expect(engine.loads, hasLength(1));
    expect(engine.loads.single.url, contains('101-30280.m4s'));
    expect(engine.loads.single.headers['Referer'], 'https://www.bilibili.com/');
    expect(engine.loads.single.headers['Origin'], 'https://www.bilibili.com');
    expect(engine.loads.single.headers['User-Agent'], isNotEmpty);
  }, timeout: timeout);

  test('cid 为空时自动先调详情接口补齐第一集 cid 再取流播放', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo);

    await service.playTrack(
      const TrackRef(bvid: 'BV_NO_CID', title: '无cid条目', upName: 'UP'),
    );

    final viewHits = env.adapter.countWhere(
      (r) => r.uri.path.endsWith('/view'),
    );
    expect(viewHits, 1, reason: 'cid 未知必须先请求一次详情补 cid');
    expect(service.currentState.currentTrack?.cid, 27451787552);
    expect(service.currentState.status, PlaybackStatus.playing);
    expect(engine.loads.single.url, contains('27451787552-30280.m4s'));
  }, timeout: timeout);

  test('列表循环模式下 next/previous 首尾相接切换队列', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo);

    await service.playTrack(t0, queue: queue3);
    await service.next();
    expect(service.currentState.queueIndex, 1);
    await service.next();
    expect(service.currentState.queueIndex, 2);
    await service.next();
    expect(service.currentState.queueIndex, 0);
    await service.previous();
    expect(service.currentState.queueIndex, 2);
  }, timeout: timeout);

  test('单曲循环自然播完后原位置 seek 0 重播且不重新请求 playurl', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo);

    await service.playTrack(t0, queue: queue3);
    await service.setLoopMode(LoopMode.single);
    final playurlCountBefore = env.playurlRequests.length;
    final loadCountBefore = engine.loads.length;

    engine.emitCompleted();
    await pumpEventQueue(times: 30);

    expect(service.currentState.queueIndex, 0, reason: '单曲循环绝不切下一首');
    expect(service.currentState.status, PlaybackStatus.playing);
    expect(engine.seeks, contains(Duration.zero));
    expect(engine.loads.length, loadCountBefore);
    expect(env.playurlRequests.length, playurlCountBefore);
  }, timeout: timeout);

  test('随机播放模式自然播完切换曲目不连续重复当前首', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo);

    await service.playTrack(t0, queue: queue3);
    await service.setLoopMode(LoopMode.shuffle);

    for (var i = 0; i < 12; i++) {
      final prevIdx = service.currentState.queueIndex;
      engine.emitCompleted();
      await pumpEventQueue(times: 40);
      final curIdx = service.currentState.queueIndex;
      expect(curIdx, inInclusiveRange(0, 2));
      expect(curIdx != prevIdx, isTrue, reason: '3首队列随机切歌不应原地不动');
    }
  }, timeout: timeout);

  test('切换音质从当前播放位置续播并切换到对应码率档', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo);

    await service.playTrack(t0, queue: queue3);
    engine.emitPosition(const Duration(seconds: 45));
    await pumpEventQueue(times: 10);

    await service.setQuality(AudioQuality.k64);

    expect(service.currentState.quality, AudioQuality.k64);
    expect(service.currentState.status, PlaybackStatus.playing);
    final lastLoad = engine.loads.last;
    expect(lastLoad.url, contains('101-30216.m4s'));
    expect(lastLoad.initialPosition.inSeconds, inInclusiveRange(44, 46));
  }, timeout: timeout);

  test('直链临期/过期后恢复播放自动重新解析直链并续播', () async {
    var clockTime = DateTime.fromMillisecondsSinceEpoch(
      (2000000000 - 1000) * 1000,
    );
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo, clock: () => clockTime);

    await service.playTrack(t0);
    final initialPlayurlHits = env.playurlRequests.length;

    await service.pause();
    clockTime = clockTime.add(const Duration(minutes: 20)); // 跨过临期安全余量
    await service.play();
    await pumpEventQueue(times: 10);

    expect(env.playurlRequests.length, greaterThan(initialPlayurlHits));
    expect(service.currentState.status, PlaybackStatus.playing);
  }, timeout: timeout);

  test('播放中遇到 403 自动重解析新直链并从出错进度续播恢复成功', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo);

    await service.playTrack(t0, queue: queue3);
    engine.emitPosition(const Duration(seconds: 30));

    final before = env.playurlRequests.length;
    engine.emitError(
      'ExoPlaybackException: Source error: HttpDataSourceException: response code 403',
    );
    await pumpEventQueue(times: 80);

    expect(
      env.playurlRequests.length,
      greaterThan(before),
      reason: '403 后必须重新调用 playurl 解析新直链',
    );
    expect(engine.loads.length, greaterThan(1), reason: '重解析后必须重新 load');
    expect(
      engine.loads.last.initialPosition.inSeconds,
      inInclusiveRange(29, 31),
      reason: '重解析后从断点续播',
    );
    expect(service.currentState.status, PlaybackStatus.playing);
    expect(
      service.currentState.currentTrack?.bvid,
      'BV01',
      reason: '403 原地续播不切歌',
    );
  }, timeout: timeout);

  test('全队列持续 403 时严格有限次尝试后停在 error，绝不死循环打接口', () async {
    final engine = FakeAudioEngine();
    engine.onLoad = (call, index) async {
      throw StateError(
        'ExoPlaybackException: HttpDataSourceException response code 403',
      );
    };
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo);

    await service.playTrack(t0, queue: queue3);
    await Future<void>.delayed(const Duration(milliseconds: 150));

    final hits = env.playurlRequests.length;
    expect(service.currentState.status, PlaybackStatus.error);
    expect(service.currentState.errorMessage, isNotNull);
    expect(hits, greaterThanOrEqualTo(3), reason: '队列中的曲目都被尝试过');
    expect(hits, lessThanOrEqualTo(9), reason: '3首队列最多每首尝试3次共9次，绝不无限重试');

    final hitsAfter = hits;
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(
      env.playurlRequests.length,
      hitsAfter,
      reason: '进入 error 后请求次数必须零增长',
    );
  }, timeout: timeout);

  test('单集不存在(-404)失败时自动跳过该首并起播队列下一首', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv(playurlForceCode: {'BV01': -404});
    final service = buildService(engine, env.repo);

    await service.playTrack(t0, queue: queue3);
    await pumpEventQueue(times: 40);

    expect(service.currentState.queueIndex, 1);
    expect(service.currentState.currentTrack?.bvid, 'BV02');
    expect(service.currentState.status, PlaybackStatus.playing);

    final bv01Hits = env.playurlRequests
        .where((u) => u.queryParameters['bvid'] == 'BV01')
        .length;
    expect(bv01Hits, 1, reason: '-404 业务错误不做原地无意义重试，直接切下一首');
  }, timeout: timeout);

  test('预取下一首至多 1 首，切下一首命中预取缓存不重复打 playurl', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(
      engine,
      env.repo,
      prefetchDelay: const Duration(milliseconds: 40),
    );

    await service.playTrack(t0, queue: queue3);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    await pumpEventQueue(times: 30);

    final c1 = env.playurlRequests
        .where((u) => u.queryParameters['cid'] == '101')
        .length;
    final c2Before = env.playurlRequests
        .where((u) => u.queryParameters['cid'] == '102')
        .length;
    final c3Before = env.playurlRequests
        .where((u) => u.queryParameters['cid'] == '103')
        .length;
    expect(c1, 1);
    expect(c2Before, 1, reason: '下一首被预取恰好 1 次');
    expect(c3Before, 0, reason: '至多预取下一首 1 首，不得连第3首也预取');

    final totalBeforeNext = env.playurlRequests.length;
    await service.next();

    expect(service.currentState.queueIndex, 1);
    expect(service.currentState.currentTrack?.bvid, 'BV02');
    expect(
      env.playurlRequests.length,
      totalBeforeNext,
      reason: '命中预取缓存切歌，不应再发新的 playurl 请求',
    );
  }, timeout: timeout);

  test('竞态防护：先点慢响应曲目再快切新曲，慢响应不得覆盖新曲播放', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv(
      playurlDelaysMs: {'BVSLOW': 150, 'BVFAST': 10},
    );
    final service = buildService(engine, env.repo);

    final slowFuture = service.playTrack(
      const TrackRef(bvid: 'BVSLOW', cid: 901, title: '慢歌'),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final fastFuture = service.playTrack(
      const TrackRef(bvid: 'BVFAST', cid: 902, title: '快歌'),
    );
    await Future.wait([slowFuture, fastFuture]);

    expect(service.currentState.currentTrack?.title, '快歌');
    expect(service.currentState.status, PlaybackStatus.playing);
  }, timeout: timeout);

  test('stop 清空当前曲目并回到 idle，dispose 完整释放引擎', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final s = BiListenPlaybackService(
      playerEngine: engine,
      contentRepository: env.repo,
      retryDelay: Duration.zero,
    );
    await s.playTrack(t0);
    await s.stop();
    expect(s.currentState.status, PlaybackStatus.idle);
    expect(s.currentState.currentTrack, isNull);
    expect(engine.stopCalls, 1);

    await s.dispose();
    expect(engine.disposed, isTrue);
    expect(BiliApiException.friendlyMessage(-404), isNotEmpty);
  }, timeout: timeout);

  test('跨稿件合集 cid 未知时按当前 bvid 补自身 pages 的 cid，绝不拿合集首集 cid 错配', () async {
    final engine = FakeAudioEngine();
    final playurlUris = <Uri>[];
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
      if (path.contains('/nav')) return jsonResponse(loadFixture('nav.json'));
      if (path.endsWith('/view')) {
        final fixture = loadFixture('view.json');
        final data = Map<String, dynamic>.from(fixture['data'] as Map);
        data['bvid'] = 'BV_ZHAI';
        data['title'] = '那个娶了初音未来的日本宅男';
        data['cid'] = 555001;
        data['pages'] = [
          {'cid': 555001, 'page': 1, 'part': '宅男正片', 'duration': 512},
        ];
        data['ugc_season'] = {
          'title': '373集游戏杂谈合集',
          'sections': [
            {
              'title': '默认',
              'episodes': [
                {
                  'bvid': 'BV_OTHER',
                  'cid': 111111,
                  'title': '游戏史上20位评选（别的稿件）',
                  'arc': {
                    'title': '游戏史上20位评选',
                    'duration': 610,
                    'pic': 'https://i0.hdslb.com/other.jpg',
                  },
                },
                {
                  'bvid': 'BV_ZHAI',
                  'cid': 555001,
                  'title': '那个娶了初音未来的日本宅男',
                  'arc': {
                    'title': '那个娶了初音未来的日本宅男',
                    'duration': 512,
                    'pic': 'https://i0.hdslb.com/zhai.jpg',
                  },
                },
              ],
            },
          ],
        };
        return jsonResponse({'code': 0, 'data': data});
      }
      if (path.contains('/playurl')) {
        playurlUris.add(options.uri);
        final fixture = loadFixture('playurl.json');
        final data = Map<String, dynamic>.from(fixture['data'] as Map);
        return jsonResponse({'code': 0, 'data': data});
      }
      return jsonResponse({'code': 0, 'data': {}});
    });
    final repo = ContentRepository(
      buildFakeClient(adapter),
      riskRetryDelay: Duration.zero,
    );

    final detail = await repo.videoDetail('BV_ZHAI');
    expect(detail.episodes.length, 2);
    expect(detail.episodes.first.bvid, 'BV_OTHER');
    // 合集第 1 集是别的 BV 的 cid=111111，但本稿件 firstCid 必须取自身 pages 的 555001
    expect(detail.firstCid, 555001);

    final s = buildService(engine, repo);
    await s.playTrack(const TrackRef(bvid: 'BV_ZHAI', title: '那个娶了初音未来的日本宅男'));

    expect(playurlUris, isNotEmpty);
    final lastReq = playurlUris.last;
    expect(lastReq.queryParameters['bvid'], 'BV_ZHAI');
    expect(lastReq.queryParameters['cid'], '555001');
    expect(s.currentState.status, PlaybackStatus.playing);
    expect(s.currentState.currentTrack?.cid, 555001);
  }, timeout: timeout);

  test('慢响应 A 迟到绝不灌进引擎覆盖已起播的快响应 B', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv(playurlDelaysMs: const {'BV_SLOW': 350});
    final s = buildService(engine, env.repo);

    final slowFuture = s.playTrack(
      const TrackRef(bvid: 'BV_SLOW', cid: 101, title: '慢歌A'),
    );
    await Future<void>.delayed(const Duration(milliseconds: 40));
    await s.playTrack(const TrackRef(bvid: 'BV_FAST', cid: 202, title: '快歌B'));

    expect(s.currentState.currentTrack?.bvid, 'BV_FAST');
    expect(s.currentState.status, PlaybackStatus.playing);

    // 等慢 A 接口返回并走完它的会话循环
    await slowFuture;
    await Future<void>.delayed(const Duration(milliseconds: 450));

    expect(
      engine.loads.where((l) => l.tag.startsWith('BV_SLOW')).length,
      0,
      reason: '过期的慢会话 A 绝不能调用底层引擎 load 污染快会话 B',
    );
    expect(engine.loads.last.tag, 'BV_FAST:202');
    expect(s.currentState.currentTrack?.bvid, 'BV_FAST');
    expect(s.currentState.status, PlaybackStatus.playing);
  }, timeout: timeout);

  test('loading 中被暂停后再点播放重新装载当前目标曲目，不直接播旧引擎流串歌', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv(playurlDelaysMs: const {'BV_Y': 250});
    final s = buildService(engine, env.repo);

    await s.playTrack(const TrackRef(bvid: 'BV_X', cid: 11, title: '旧歌X'));
    expect(s.currentState.status, PlaybackStatus.playing);
    expect(engine.loads.last.tag, 'BV_X:11');
    final playCallsAfterX = engine.playCalls;

    // 切到慢歌 B（处于协议解析 loading 阶段）后立刻暂停，再点播放
    final loadingB = s.playTrack(
      const TrackRef(bvid: 'BV_Y', cid: 22, title: '新歌Y'),
    );
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(s.currentState.status, PlaybackStatus.loading);

    await s.pause();
    expect(s.currentState.status, PlaybackStatus.paused);

    final resume = s.play();
    await Future.wait([loadingB, resume]);
    await Future<void>.delayed(const Duration(milliseconds: 60));

    expect(
      engine.loads.last.tag,
      'BV_Y:22',
      reason: '重播必须 load 当前目标 B 的流而非直接 play 旧歌 X',
    );
    expect(s.currentState.currentTrack?.bvid, 'BV_Y');
    expect(s.currentState.status, PlaybackStatus.playing);
    expect(engine.playCalls, greaterThan(playCallsAfterX));
  }, timeout: timeout);

  test('暂停态 seek 触发缓冲事件流始终保持 paused，点一次 playPause 即恢复 playing', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final s = buildService(engine, env.repo);

    await s.playTrack(const TrackRef(bvid: 'BV_SEEK', cid: 33, title: '可拖曲'));
    await s.pause();
    expect(s.currentState.status, PlaybackStatus.paused);

    // 复现真机 ExoPlayer 暂停态 seek 的事件序列
    engine.emitEvent(EngineEvent.buffering(true));
    engine.emitEvent(EngineEvent.playingChanged(false));
    engine.emitPosition(const Duration(seconds: 164));
    engine.emitEvent(EngineEvent.buffering(false));
    engine.emitEvent(EngineEvent.playingChanged(false));
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(s.currentState.status, PlaybackStatus.paused);
    expect(s.currentState.position.inSeconds, 164);

    await s.playPause();
    await Future<void>.delayed(Duration.zero);
    expect(s.currentState.status, PlaybackStatus.playing);

    // 播放中发生网络缓冲也不改业务状态，避免通知栏/按钮闪 loading
    engine.emitEvent(EngineEvent.buffering(true));
    await Future<void>.delayed(Duration.zero);
    expect(s.currentState.status, PlaybackStatus.playing);
  }, timeout: timeout);

  test('起播失败透传 BiliApiException 具体原因而非一刀切通用兜底文案', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv(playurlForceCode: const {'BV_ERR': -62002});
    final s = buildService(engine, env.repo);

    await s.playTrack(const TrackRef(bvid: 'BV_ERR', cid: 44, title: '报错曲'));

    expect(s.currentState.status, PlaybackStatus.error);
    expect(s.currentState.errorMessage, isNotNull);
    expect(s.currentState.errorMessage, contains('-62002'));
  }, timeout: timeout);
}
