import 'package:bilisten/src/data/bili/content_repository.dart';
import 'package:bilisten/src/player/bilisten_playback_service.dart';
import 'package:bilisten/src/player/playback_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'bilisten_playback_service_test.dart'
    show FakeAudioEngine, buildOfflineBiliEnv;

void main() {
  // 纯 Dart 状态机测试一律用普通 test（真实事件循环），绝不在 testWidgets FakeAsync 中 await。
  const timeout = Timeout(Duration(seconds: 10));

  final a1 = TrackRef(
    bvid: 'BV_q',
    cid: 1001,
    title: '曲目A',
    upName: 'UP1',
    durationSec: 180,
  );
  final b2 = TrackRef(
    bvid: 'BV_q',
    cid: 1002,
    title: '曲目B',
    upName: 'UP1',
    durationSec: 180,
  );
  final c3 = TrackRef(
    bvid: 'BV_q',
    cid: 1003,
    title: '曲目C',
    upName: 'UP1',
    durationSec: 180,
  );
  final d4 = TrackRef(
    bvid: 'BV_q',
    cid: 1004,
    title: '曲目D',
    upName: 'UP1',
    durationSec: 180,
  );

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
    Duration prefetchDelay = const Duration(seconds: 30),
  }) {
    final s = BiListenPlaybackService(
      playerEngine: engine,
      contentRepository: repo,
      retryDelay: Duration.zero,
      prefetchDelay: prefetchDelay,
    );
    toDispose.add(s);
    return s;
  }

  test('追加到队列不打断当前播放（进度、曲目、引擎 load 次数均不变）', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo);

    await service.playTrack(a1, queue: <TrackRef>[a1, b2]);
    engine.emitPosition(const Duration(seconds: 42));
    await pumpEventQueue();
    final loadsBefore = engine.loads.length;
    final playBefore = engine.playCalls;

    await service.appendToQueue(<TrackRef>[c3, d4]);

    final st = service.currentState;
    expect(st.queue.map((e) => e.cid), <int?>[1001, 1002, 1003, 1004]);
    expect(st.queueIndex, 0);
    expect(st.currentTrack?.cid, 1001);
    expect(st.status, PlaybackStatus.playing);
    expect(st.position, const Duration(seconds: 42));
    expect(engine.loads.length, loadsBefore);
    expect(engine.playCalls, playBefore);
  }, timeout: timeout);

  test('idle 状态追加到队列：直接以新列表起播第一首', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo);

    expect(service.currentState.status, PlaybackStatus.idle);
    await service.appendToQueue(<TrackRef>[b2, c3]);

    final st = service.currentState;
    expect(st.status, PlaybackStatus.playing);
    expect(st.queue.length, 2);
    expect(st.currentTrack?.cid, 1002);
    expect(engine.loads.single.url, contains('/1002-'));
  }, timeout: timeout);

  test('下一首播放插到当前正后方且不重复插，点下一首立即切到插入曲目', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo);

    await service.playTrack(a1, queue: <TrackRef>[a1, c3, d4]);
    engine.emitPosition(const Duration(seconds: 30));
    await pumpEventQueue();

    await service.playNextInQueue(b2);
    expect(service.currentState.queue.map((e) => e.cid), <int?>[
      1001,
      1002,
      1003,
      1004,
    ]);
    expect(service.currentState.queueIndex, 0);
    expect(service.currentState.currentTrack?.cid, 1001);
    expect(service.currentState.position, const Duration(seconds: 30));

    // 紧邻下一首已经是 b2，再次设置不重复插入
    await service.playNextInQueue(b2);
    expect(service.currentState.queue.length, 4);

    // 当前曲目本身设为下一首也不动队列
    await service.playNextInQueue(a1);
    expect(service.currentState.queue.length, 4);

    // 手动切下一首 -> 应当播刚插入的 b2
    await service.next();
    expect(service.currentState.currentTrack?.cid, 1002);
    expect(engine.loads.last.url, contains('/1002-'));
  }, timeout: timeout);

  test('idle 时调用下一首播放直接起播该曲目', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo);

    await service.playNextInQueue(c3);
    expect(service.currentState.status, PlaybackStatus.playing);
    expect(service.currentState.currentTrack?.cid, 1003);
    expect(service.currentState.queue.single.cid, 1003);
  }, timeout: timeout);

  test('删除非当前播放项：删除前面项 queueIndex 前移且不断播，删除后面项不动当前项', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo);

    await service.playTrack(c3, queue: <TrackRef>[a1, b2, c3, d4]);
    final loadsBefore = engine.loads.length;

    // 删除当前项前面的 a1（index 0）
    await service.removeQueueItem(0);
    expect(service.currentState.queue.map((e) => e.cid), <int?>[
      1002,
      1003,
      1004,
    ]);
    expect(service.currentState.queueIndex, 1);
    expect(service.currentState.currentTrack?.cid, 1003);
    expect(service.currentState.status, PlaybackStatus.playing);
    expect(engine.loads.length, loadsBefore);

    // 删除当前项后面的 d4
    await service.removeQueueItem(2);
    expect(service.currentState.queue.map((e) => e.cid), <int?>[1002, 1003]);
    expect(service.currentState.queueIndex, 1);
    expect(engine.loads.length, loadsBefore);
  }, timeout: timeout);

  test('删除当前播放项自动切播补位（删中间顺延下一首，删末尾落到新末尾）', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo);

    await service.playTrack(a1, queue: <TrackRef>[a1, b2, c3]);
    await service.removeQueueItem(0); // 删正在播的 A，B 补位
    expect(service.currentState.queue.map((e) => e.cid), <int?>[1002, 1003]);
    expect(service.currentState.queueIndex, 0);
    expect(service.currentState.currentTrack?.cid, 1002);
    expect(service.currentState.status, PlaybackStatus.playing);
    expect(engine.loads.last.url, contains('/1002-'));

    // 切到最后一项 C 再删掉它 -> 补位到新的末尾 B
    await service.playFromQueue(1);
    expect(service.currentState.currentTrack?.cid, 1003);
    await service.removeQueueItem(1);
    expect(service.currentState.queue.map((e) => e.cid), <int?>[1002]);
    expect(service.currentState.queueIndex, 0);
    expect(service.currentState.currentTrack?.cid, 1002);
    expect(engine.loads.last.url, contains('/1002-'));
  }, timeout: timeout);

  test('删除唯一正在播放的曲目：停止播放回到 idle 并清空队列', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo);

    await service.playTrack(b2, queue: <TrackRef>[b2]);
    await service.removeQueueItem(0);

    expect(service.currentState.status, PlaybackStatus.idle);
    expect(service.currentState.queue, isEmpty);
    expect(service.currentState.currentTrack, isNull);
    expect(service.currentState.queueIndex, -1);
    expect(engine.stopCalls, greaterThanOrEqualTo(1));
  }, timeout: timeout);

  test('移动队列项 moveQueueItem：移动当前首或他人首均零重载不断播，重复 key 用引用精确定位', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo);

    final aDup = TrackRef(
      bvid: a1.bvid,
      cid: a1.cid,
      title: '曲目A-第二次出现',
      durationSec: 180,
    );
    // 队列：[a1, b2, c3, aDup]（其中 a1 和 aDup 的 key 相同）；playTrack 定位首个同 key 项，
    // 模拟用户从队列点第 4 项跳播到指定下标 index=3。
    await service.playTrack(a1, queue: <TrackRef>[a1, b2, c3, aDup]);
    await service.playFromQueue(3);
    expect(service.currentState.queueIndex, 3);
    expect(identical(service.currentState.currentTrack, aDup), isTrue);
    final loadsBefore = engine.loads.length;
    engine.emitPosition(const Duration(seconds: 25));
    await pumpEventQueue();

    // 1. 把第 0 项 a1 移到末尾：当前播放的 aDup 被挤到 index 2
    await service.moveQueueItem(0, 3);
    expect(service.currentState.queueIndex, 2);
    expect(service.currentState.currentTrack?.title, '曲目A-第二次出现');
    expect(service.currentState.position, const Duration(seconds: 25));
    expect(engine.loads.length, loadsBefore);

    // 2. 把正在播放的 aDup 自己移到第 0 位：currentTrack 仍是它、queueIndex 变 0、引擎完全未重载
    await service.moveQueueItem(2, 0);
    expect(service.currentState.queueIndex, 0);
    expect(identical(service.currentState.currentTrack, aDup), isTrue);
    expect(service.currentState.position, const Duration(seconds: 25));
    expect(engine.loads.length, loadsBefore);
    expect(service.currentState.status, PlaybackStatus.playing);
  }, timeout: timeout);

  test('拖拽移动后顺序对自然播完切下一首立即生效', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo);

    await service.playTrack(a1, queue: <TrackRef>[a1, b2, c3]);
    // 把 b2 移到末尾 -> 新顺序 [a1, c3, b2]
    await service.moveQueueItem(1, 2);
    expect(service.currentState.queue.map((e) => e.cid), <int?>[
      1001,
      1003,
      1002,
    ]);

    engine.emitCompleted();
    await pumpEventQueue(times: 40);

    expect(service.currentState.currentTrack?.cid, 1003);
    expect(engine.loads.last.url, contains('/1003-'));
  }, timeout: timeout);

  test('清空队列：keepCurrent=true 保留当前首继续播，keepCurrent=false 停止清空全部', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo);

    await service.playTrack(b2, queue: <TrackRef>[a1, b2, c3]);
    await service.playFromQueue(1);
    final loadsBefore = engine.loads.length;

    await service.clearQueue();
    expect(service.currentState.queue.length, 1);
    expect(service.currentState.queue.single.cid, 1002);
    expect(service.currentState.queueIndex, 0);
    expect(service.currentState.currentTrack?.cid, 1002);
    expect(service.currentState.status, PlaybackStatus.playing);
    expect(engine.loads.length, loadsBefore);

    await service.appendToQueue(<TrackRef>[d4]);
    expect(service.currentState.queue.length, 2);

    await service.clearQueue(keepCurrent: false);
    expect(service.currentState.status, PlaybackStatus.idle);
    expect(service.currentState.queue, isEmpty);
    expect(service.currentState.currentTrack, isNull);
    expect(engine.stopCalls, greaterThanOrEqualTo(1));
  }, timeout: timeout);

  test('并发安全：歌曲联网解析未完成时追加和拖拽队列，加载完成后不丢队列修改且按新顺序播', () async {
    final engine2 = FakeAudioEngine();
    final slowA = TrackRef(bvid: 'BV_slow_a', cid: 2001, title: '慢歌A');
    final fastB = TrackRef(bvid: 'BV_fast_b', cid: 2002, title: '快歌B');
    final extraC = TrackRef(bvid: 'BV_extra_c', cid: 2003, title: '追加C');
    final env2 = buildOfflineBiliEnv(
      playurlDelaysMs: <String, int>{'BV_slow_a': 200},
    );
    final service2 = buildService(engine2, env2.repo);

    final loadingFuture = service2.playTrack(
      slowA,
      queue: <TrackRef>[slowA, fastB],
    );
    // 等 30ms 确保已进入 loading 并发出 playurl 请求（尚未完成）。
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(service2.currentState.status, PlaybackStatus.loading);

    // 加载期间用户把后续顺序调换成 [fastB, slowA] 并追加了 extraC -> 最新队列 [fastB, slowA, extraC]
    await service2.moveQueueItem(1, 0);
    await service2.appendToQueue(<TrackRef>[extraC]);
    expect(service2.currentState.queue.map((e) => e.cid), <int?>[
      2002,
      2001,
      2003,
    ]);

    await loadingFuture;

    final st = service2.currentState;
    // 正在播放的仍是慢歌 A，但它现在在队列第 1 位（queueIndex=1），队列完整保留了追加的 extraC！
    expect(st.status, PlaybackStatus.playing);
    expect(st.currentTrack?.cid, 2001);
    expect(st.queue.map((e) => e.cid), <int?>[2002, 2001, 2003]);
    expect(st.queueIndex, 1);

    // 下一首应当按用户调整后的新顺序播放 extraC（下标 2），而不是最初顺序里的 fastB
    await service2.next();
    expect(service2.currentState.currentTrack?.cid, 2003);
  }, timeout: timeout);

  test('边界安全：越界删除/移动、空追加、原地移动均安全忽略不改变状态', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = buildService(engine, env.repo);

    // 空队列上的越界操作
    await service.removeQueueItem(0);
    await service.moveQueueItem(0, 1);
    await service.appendToQueue(const <TrackRef>[]);
    expect(service.currentState.queue, isEmpty);
    expect(service.currentState.status, PlaybackStatus.idle);

    await service.playTrack(a1, queue: <TrackRef>[a1, b2]);
    await service.removeQueueItem(-1);
    await service.removeQueueItem(99);
    await service.moveQueueItem(-1, 0);
    await service.moveQueueItem(0, 99);
    await service.moveQueueItem(1, 1);
    expect(service.currentState.queue.length, 2);
    expect(service.currentState.queueIndex, 0);
    expect(service.currentState.currentTrack?.cid, 1001);
  }, timeout: timeout);
}
