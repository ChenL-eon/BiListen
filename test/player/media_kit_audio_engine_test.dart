import 'dart:async';

import 'package:bilisten/src/player/audio_engine.dart';
import 'package:bilisten/src/player/bilisten_playback_service.dart';
import 'package:bilisten/src/player/playback_service.dart';
import 'package:bilisten/src/player/windows/media_kit_audio_engine.dart';
import 'package:bilisten/src/player/windows/media_kit_player_port.dart';
import 'package:flutter_test/flutter_test.dart';

import 'bilisten_playback_service_test.dart' show buildOfflineBiliEnv;

class FakeMediaKitPlayerPort implements MediaKitPlayerPort {
  final StreamController<Duration> posC =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> durC =
      StreamController<Duration>.broadcast();
  final StreamController<bool> playingC = StreamController<bool>.broadcast();
  final StreamController<bool> bufferingC = StreamController<bool>.broadcast();
  final StreamController<bool> completedC = StreamController<bool>.broadcast();
  final StreamController<String> errorC = StreamController<String>.broadcast();

  final List<String> calls = <String>[];
  String? lastUrl;
  Map<String, String>? lastHeaders;
  Duration? lastStart;
  bool? lastPlayFlag;
  double? lastVolume0To100;

  Object? openErrorToThrow;
  Duration playDelay = Duration.zero;
  bool disposed = false;

  @override
  Stream<Duration> get positionStream => posC.stream;

  @override
  Stream<Duration> get durationStream => durC.stream;

  @override
  Stream<bool> get playingStream => playingC.stream;

  @override
  Stream<bool> get bufferingStream => bufferingC.stream;

  @override
  Stream<bool> get completedStream => completedC.stream;

  @override
  Stream<String> get errorStream => errorC.stream;

  @override
  Future<void> openUrl({
    required String url,
    required Map<String, String> headers,
    Duration? start,
    required bool play,
  }) async {
    calls.add('openUrl');
    lastUrl = url;
    lastHeaders = headers;
    lastStart = start;
    lastPlayFlag = play;
    if (playDelay > Duration.zero) {
      await Future<void>.delayed(playDelay);
    }
    if (openErrorToThrow != null) throw openErrorToThrow!;
  }

  @override
  Future<void> play() async {
    calls.add('play');
    if (playDelay > Duration.zero) {
      await Future<void>.delayed(playDelay);
    }
    playingC.add(true);
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    playingC.add(false);
  }

  @override
  Future<void> seek(Duration position) async {
    calls.add('seek:$position');
    posC.add(position);
  }

  @override
  Future<void> setVolume(double volume0To100) async {
    lastVolume0To100 = volume0To100;
    calls.add('setVolume:$volume0To100');
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await posC.close();
    await durC.close();
    await playingC.close();
    await bufferingC.close();
    await completedC.close();
    await errorC.close();
  }
}

void main() {
  const timeout = Timeout(Duration(seconds: 10));

  late FakeMediaKitPlayerPort port;
  late MediaKitAudioEngine engine;
  late List<EngineEvent> received;
  StreamSubscription<EngineEvent>? sub;

  setUp(() {
    port = FakeMediaKitPlayerPort();
    engine = MediaKitAudioEngine(port: port);
    received = <EngineEvent>[];
    sub = engine.events.listen(received.add);
  });

  tearDown(() async {
    await sub?.cancel();
    await engine.dispose();
  });

  test(
    'load 按契约传 play:false 不自动播放，传递防盗链头与 start 起始位置；0 进度 start 为 null',
    () async {
      await engine.load(
        url: 'https://upos.test/a.m4s',
        headers: const {
          'User-Agent': 'UA',
          'Referer': 'https://www.bilibili.com',
        },
        initialPosition: const Duration(seconds: 45),
        tag: 'BV1:123',
      );
      expect(port.lastUrl, 'https://upos.test/a.m4s');
      expect(port.lastHeaders?['User-Agent'], 'UA');
      expect(port.lastStart, const Duration(seconds: 45));
      expect(port.lastPlayFlag, isFalse);
      expect(port.calls, isNot(contains('play')));

      await engine.load(
        url: 'https://upos.test/b.m4s',
        headers: const {},
        initialPosition: Duration.zero,
        tag: 'BV1:124',
      );
      expect(port.lastStart, isNull);
      expect(port.lastPlayFlag, isFalse);
    },
    timeout: timeout,
  );

  test('load 加载失败直接 throw 而不重复向 events 发 error', () async {
    port.openErrorToThrow = StateError('open failed 403');
    await expectLater(
      engine.load(
        url: 'https://upos.test/bad.m4s',
        headers: const {},
        initialPosition: Duration.zero,
        tag: 't',
      ),
      throwsA(isA<StateError>()),
    );
    await pumpEventQueue();
    expect(received.where((e) => e.type == EngineEventType.error), isEmpty);
  }, timeout: timeout);

  test('play 非阻塞立即返回（port 内部耗时 500ms 也不等待），异步错误经 events 回流', () async {
    port.playDelay = const Duration(milliseconds: 500);
    final sw = Stopwatch()..start();
    await engine.play();
    sw.stop();
    expect(sw.elapsedMilliseconds, lessThan(150), reason: 'engine.play 必须立即返回');

    port.playDelay = Duration.zero;
    // 模拟异步播放失败错误流
    port.errorC.add('Server returned 403 Forbidden');
    await pumpEventQueue();
    expect(received.any((e) => e.type == EngineEventType.error), isTrue);
  }, timeout: timeout);

  test('setVolume 把业务 0~1 正确换算为 mpv 0~100（0.5 -> 50.0）并夹在有效范围', () async {
    await engine.setVolume(0.5);
    expect(port.lastVolume0To100, 50.0);
    await engine.setVolume(1.0);
    expect(port.lastVolume0To100, 100.0);
    await engine.setVolume(0.0);
    expect(port.lastVolume0To100, 0.0);
    await engine.setVolume(2.5);
    expect(port.lastVolume0To100, 100.0);
  }, timeout: timeout);

  test('pause / seek / stop 正确透传到底层端口', () async {
    await engine.pause();
    await engine.seek(const Duration(seconds: 12));
    await engine.stop();
    expect(port.calls, contains('pause'));
    expect(port.calls, contains('seek:0:00:12.000000'));
    expect(port.calls, contains('stop'));
  }, timeout: timeout);

  test('事件流映射：position、有效 duration、buffering、error 正确转为 EngineEvent', () async {
    port.durC.add(Duration.zero); // 0 时长忽略
    port.durC.add(const Duration(seconds: 180));
    port.posC.add(const Duration(seconds: 5));
    port.bufferingC.add(true);
    port.bufferingC.add(false);
    await pumpEventQueue();

    expect(
      received.any(
        (e) =>
            e.type == EngineEventType.duration &&
            e.value == const Duration(seconds: 180),
      ),
      isTrue,
    );
    expect(
      received.any(
        (e) => e.type == EngineEventType.duration && e.value == Duration.zero,
      ),
      isFalse,
    );
    expect(
      received.any(
        (e) =>
            e.type == EngineEventType.position &&
            e.value == const Duration(seconds: 5),
      ),
      isTrue,
    );
    expect(
      received.where((e) => e.type == EngineEventType.buffering).length,
      2,
    );
  }, timeout: timeout);

  test(
    '自然播完去抖：mpv 先发 playing(false) 再发 completed(true) 时只发 completed 不闪 paused',
    () async {
      // 先进入 playing 状态
      port.playingC.add(true);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      received.clear();
      port.playingC.add(false);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      port.completedC.add(true);

      // 等超过 120ms 去抖窗口，确认 playing(false) 已被吞掉。
      await Future<void>.delayed(const Duration(milliseconds: 220));

      final types = received.map((e) => e.type).toList();
      expect(types, contains(EngineEventType.completed));
      expect(
        types,
        isNot(contains(EngineEventType.playingChanged)),
        reason: '播完不得闪 paused/playing 切换',
      );
    },
    timeout: timeout,
  );

  test(
    '用户手动暂停（只发 playing(false) 无 completed）经去抖后正常发出 playingChanged(false)',
    () async {
      received.clear();
      port.playingC.add(false);
      await Future<void>.delayed(const Duration(milliseconds: 200));

      final pEvents = received
          .where((e) => e.type == EngineEventType.playingChanged)
          .toList();
      expect(pEvents.length, 1);
      expect(pEvents.single.flag, isFalse);
    },
    timeout: timeout,
  );

  test('load 切换窗口内忽略旧流完成的 completed(true)，防止切歌瞬间连跳两首', () async {
    port.playDelay = const Duration(milliseconds: 60);
    final loadFuture = engine.load(
      url: 'https://upos.test/next.m4s',
      headers: const {},
      initialPosition: Duration.zero,
      tag: 'next',
    );
    // 在 openUrl 尚未完成的 loading 窗口内，旧流 EOF 发来 completed(true)。
    await Future<void>.delayed(const Duration(milliseconds: 10));
    port.completedC.add(true);
    await loadFuture;
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(received.where((e) => e.type == EngineEventType.completed), isEmpty);
  }, timeout: timeout);

  test('dispose 释放底层端口并关闭事件流，此后调用安全不崩溃', () async {
    final localSub = engine.events.listen((_) {});
    await engine.dispose();
    await localSub.cancel();
    expect(port.disposed, isTrue);
    await engine.play();
    await engine.pause();
    await engine.setVolume(0.5);
    await engine.stop();
    // tearDown 会再次 dispose，验证幂等安全。
  }, timeout: timeout);
  _registerMediaKitIntegrationTests();
}

void _registerMediaKitIntegrationTests() {
  // Windows 业务核心 + MediaKitAudioEngine + FakeMediaKitPlayerPort 端到端集成（全程离线）。
  const t0 = TrackRef(bvid: 'BV01', cid: 101, title: '曲目A', durationSec: 180);
  const t1 = TrackRef(bvid: 'BV01', cid: 102, title: '曲目B', durationSec: 180);
  const queue = <TrackRef>[t0, t1];

  test('Windows 集成：起播透传防盗链头、自然播完不闪 paused 并切到下一集', () async {
    final env = buildOfflineBiliEnv();
    final port = FakeMediaKitPlayerPort();
    final engine = MediaKitAudioEngine(port: port);
    final service = BiListenPlaybackService(
      playerEngine: engine,
      contentRepository: env.repo,
      retryDelay: const Duration(milliseconds: 20),
      prefetchDelay: const Duration(days: 1),
    );
    addTearDown(() async {
      await service.dispose();
      await port.dispose();
    });

    await service.playTrack(t0, queue: queue);
    await pumpEventQueue();
    expect(service.currentState.status, PlaybackStatus.playing);
    expect(service.currentState.queueIndex, 0);
    expect(port.lastPlayFlag, isFalse, reason: 'load 阶段必须 play:false');
    expect(port.lastHeaders?['Referer'], contains('bilibili.com'));
    expect(port.lastUrl, startsWith('https://upos.test/101-'));

    port.durC.add(const Duration(seconds: 180));
    port.posC.add(const Duration(seconds: 30));
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(service.currentState.position, const Duration(seconds: 30));

    // mpv 自然播完：先发 playing(false) 再发 completed(true)，不能闪 paused 也不能卡住不切集。
    port.playingC.add(false);
    await Future<void>.delayed(const Duration(milliseconds: 15));
    port.completedC.add(true);
    await Future<void>.delayed(const Duration(milliseconds: 350));
    await pumpEventQueue();

    expect(service.currentState.queueIndex, 1, reason: '自然播完应切到第 2 集');
    expect(port.lastUrl, startsWith('https://upos.test/102-'));
    expect(service.currentState.status, PlaybackStatus.playing);
  }, timeout: const Timeout(Duration(seconds: 10)));

  test('Windows 集成：mpv 报 Server returned 403 时原地重解析续播当前集而不切下一集', () async {
    final env = buildOfflineBiliEnv();
    final port = FakeMediaKitPlayerPort();
    final engine = MediaKitAudioEngine(port: port);
    final service = BiListenPlaybackService(
      playerEngine: engine,
      contentRepository: env.repo,
      retryDelay: const Duration(milliseconds: 20),
      prefetchDelay: const Duration(days: 1),
    );
    addTearDown(() async {
      await service.dispose();
      await port.dispose();
    });

    await service.playTrack(t0, queue: queue);
    await pumpEventQueue();
    final initialOpenCalls = port.calls.where((c) => c == 'openUrl').length;
    final beforePlayurl = env.playurlRequests.length;

    port.errorC.add(
      'Failed to open https://upos.test/101-30280.m4s: Server returned 403 Forbidden',
    );
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await pumpEventQueue();

    final afterOpenCalls = port.calls.where((c) => c == 'openUrl').length;
    expect(service.currentState.status, PlaybackStatus.playing);
    expect(service.currentState.queueIndex, 0, reason: '403 链接过期必须原地重解析续播当前首');
    expect(
      afterOpenCalls,
      greaterThan(initialOpenCalls),
      reason: '应重新调用引擎 load 加载重解析后的直链',
    );
    expect(
      env.playurlRequests.length,
      greaterThan(beforePlayurl),
      reason: '应重新请求 playurl 接口',
    );
  }, timeout: const Timeout(Duration(seconds: 10)));
}
