import 'dart:async';

import 'package:bilisten/src/desktop/smtc/smtc_bridge.dart';
import 'package:bilisten/src/desktop/smtc/smtc_controller.dart';
import 'package:bilisten/src/player/playback_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSmtcBridge implements SmtcBridge {
  bool startResult = true;
  int startCalls = 0;
  int? lastHwnd;
  final List<bool> enabledHistory = <bool>[];
  final List<Map<String, Object?>> metadataCalls = <Map<String, Object?>>[];
  final List<Map<String, int>> playbackCalls = <Map<String, int>>[];
  final List<SmtcEvent> queuedEvents = <SmtcEvent>[];
  int stopCalls = 0;

  @override
  bool start(int hwnd) {
    startCalls++;
    lastHwnd = hwnd;
    return startResult;
  }

  @override
  void setEnabled(bool enabled) {
    enabledHistory.add(enabled);
  }

  @override
  void setMetadata({
    required String title,
    required String artist,
    String? coverUrl,
    String? coverPath,
    required int durationMs,
    required bool canNext,
    required bool canPrevious,
  }) {
    metadataCalls.add({
      'title': title,
      'artist': artist,
      'coverUrl': coverUrl,
      'coverPath': coverPath,
      'durationMs': durationMs,
      'canNext': canNext,
      'canPrevious': canPrevious,
    });
  }

  @override
  void setPlayback({
    required int statusCode,
    required int positionMs,
    required int durationMs,
  }) {
    playbackCalls.add({
      'statusCode': statusCode,
      'positionMs': positionMs,
      'durationMs': durationMs,
    });
  }

  @override
  List<SmtcEvent> pollEvents() {
    final copy = List<SmtcEvent>.of(queuedEvents);
    queuedEvents.clear();
    return copy;
  }

  @override
  void stop() {
    stopCalls++;
  }
}

class _FakePlayback implements PlaybackService {
  final StreamController<PlaybackState> _controller =
      StreamController<PlaybackState>.broadcast(sync: true);
  PlaybackState _state = const PlaybackState(
    status: PlaybackStatus.playing,
    currentTrack: TrackRef(
      bvid: 'BV1test',
      cid: 12345,
      title: '测试曲目',
      partTitle: '测试分P',
      upName: '测试UP主',
      coverUrl: 'https://i0.hdslb.com/test.jpg',
      durationSec: 180,
    ),
    position: Duration(seconds: 10),
    duration: Duration(seconds: 180),
  );

  int playCalls = 0;
  int pauseCalls = 0;
  int nextCalls = 0;
  int previousCalls = 0;
  int stopCalls = 0;
  final List<Duration> seeks = <Duration>[];

  @override
  Stream<PlaybackState> get stateStream => _controller.stream;

  @override
  PlaybackState get currentState => _state;

  void emit(PlaybackState s) {
    _state = s;
    _controller.add(s);
  }

  @override
  Future<void> play() async => playCalls++;

  @override
  Future<void> pause() async => pauseCalls++;

  @override
  Future<void> next() async => nextCalls++;

  @override
  Future<void> previous() async => previousCalls++;

  @override
  Future<void> stop() async => stopCalls++;

  @override
  Future<void> seekTo(Duration position) async => seeks.add(position);

  @override
  Future<void> playTrack(
    TrackRef track, {
    List<TrackRef>? queue,
    AudioQuality? quality,
    Duration initialPosition = Duration.zero,
  }) async {}

  @override
  Future<void> playPause() async {}

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> setQuality(AudioQuality quality) async {}

  @override
  Future<void> setLoopMode(LoopMode mode) async {}

  @override
  Future<void> playFromQueue(int index) async {}

  @override
  Future<void> appendToQueue(List<TrackRef> tracks) async {}

  @override
  Future<void> playNextInQueue(TrackRef track) async {}

  @override
  Future<void> removeQueueItem(int index) async {}

  @override
  Future<void> moveQueueItem(int oldIndex, int newIndex) async {}

  @override
  Future<void> clearQueue({bool keepCurrent = true}) async {}

  @override
  Future<void> dispose() async => _controller.close();
}

void main() {
  test('SmtcEventType.fromCode 映射全部已定义事件码', () {
    for (final t in SmtcEventType.values) {
      expect(SmtcEventType.fromCode(t.code), t);
    }
    expect(SmtcEventType.fromCode(0), isNull);
    expect(SmtcEventType.fromCode(999), isNull);
  });

  test('mapStatusCode 正确映射 playing/paused/loading/stopped', () {
    expect(SmtcController.mapStatusCode(PlaybackStatus.playing), 1);
    expect(SmtcController.mapStatusCode(PlaybackStatus.paused), 2);
    expect(SmtcController.mapStatusCode(PlaybackStatus.loading), 2);
    expect(SmtcController.mapStatusCode(PlaybackStatus.idle), 0);
    expect(SmtcController.mapStatusCode(PlaybackStatus.completed), 0);
    expect(SmtcController.mapStatusCode(PlaybackStatus.error), 0);
  });

  testWidgets('未收到原生 initResult 前不通知接管媒体键，收到成功后通知 true 并幂等', (tester) async {
    final bridge = _FakeSmtcBridge();
    final playback = _FakePlayback();
    final activeEvents = <bool>[];
    final controller = SmtcController(
      playback: playback,
      bridge: bridge,
      hwndProvider: () => 123456,
      onSmtcActiveChanged: activeEvents.add,
      pollInterval: const Duration(milliseconds: 50),
      initTimeout: const Duration(seconds: 5),
    );
    addTearDown(controller.dispose);

    controller.start(enabled: true);
    expect(bridge.startCalls, 1);
    expect(bridge.lastHwnd, 123456);
    expect(bridge.enabledHistory, contains(true));
    expect(bridge.metadataCalls, isNotEmpty);
    expect(bridge.metadataCalls.first['title'], '测试分P');
    expect(bridge.metadataCalls.first['artist'], '测试UP主');
    // 未收到 initResult 之前绝不发出接管通知。
    expect(activeEvents, isEmpty);
    expect(controller.isSmtcConfirmed, isFalse);

    bridge.queuedEvents.add(
      const SmtcEvent(SmtcEventType.initResult, value: 0),
    );
    controller.pollOnce();
    expect(activeEvents, [true]);
    expect(controller.isSmtcConfirmed, isTrue);

    // 重复 initResult 不重复回调。
    bridge.queuedEvents.add(
      const SmtcEvent(SmtcEventType.initResult, value: 0),
    );
    controller.pollOnce();
    expect(activeEvents, [true]);

    // 关闭开关：释放原生线程并通知恢复热键。
    controller.setEnabled(false);
    expect(activeEvents, [true, false]);
    expect(bridge.stopCalls, 1);
    expect(controller.isSmtcConfirmed, isFalse);

    // 幂等：再次关闭不重复 stop。
    controller.setEnabled(false);
    expect(bridge.stopCalls, 1);
  });

  testWidgets('SMTC init 失败或 bridge.start 返回 false 时优雅回退不接管热键', (tester) async {
    // 场景 1：原生返回非零 HRESULT。
    final bridge = _FakeSmtcBridge();
    final playback = _FakePlayback();
    final activeEvents = <bool>[];
    final controller = SmtcController(
      playback: playback,
      bridge: bridge,
      hwndProvider: () => 999,
      onSmtcActiveChanged: activeEvents.add,
      pollInterval: const Duration(milliseconds: 50),
      initTimeout: const Duration(seconds: 5),
    );
    controller.start(enabled: true);
    bridge.queuedEvents.add(
      const SmtcEvent(SmtcEventType.initResult, value: -2147220991),
    );
    controller.pollOnce();
    expect(activeEvents, isEmpty); // 从未变成 active，也就无需 false 通知。
    expect(controller.isSmtcConfirmed, isFalse);
    expect(bridge.stopCalls, 1);
    controller.dispose();

    // 场景 2：bridge.start 立即失败。
    final bridge2 = _FakeSmtcBridge()..startResult = false;
    final controller2 = SmtcController(
      playback: playback,
      bridge: bridge2,
      hwndProvider: () => 999,
      onSmtcActiveChanged: activeEvents.add,
    );
    controller2.start(enabled: true);
    expect(controller2.isEnabled, isFalse);
    expect(bridge2.stopCalls, 1);
    expect(activeEvents, isEmpty);
    controller2.dispose();
  });

  testWidgets('HWND 无效或 init 超时不确认接管时绝不启用', (tester) async {
    final bridge = _FakeSmtcBridge();
    final playback = _FakePlayback();
    final activeEvents = <bool>[];
    final controller = SmtcController(
      playback: playback,
      bridge: bridge,
      hwndProvider: () => null,
      onSmtcActiveChanged: activeEvents.add,
      initTimeout: const Duration(milliseconds: 100),
    );
    controller.start(enabled: true);
    expect(bridge.startCalls, 0);

    // hwnd 正常但 init 一直不来：超时后仍不接管热键。
    final bridge2 = _FakeSmtcBridge();
    final controller2 = SmtcController(
      playback: playback,
      bridge: bridge2,
      hwndProvider: () => 888,
      onSmtcActiveChanged: activeEvents.add,
      initTimeout: const Duration(milliseconds: 100),
      pollInterval: const Duration(milliseconds: 50),
    );
    controller2.start(enabled: true);
    await tester.pump(const Duration(milliseconds: 200));
    expect(controller2.isSmtcConfirmed, isFalse);
    expect(activeEvents, isEmpty);
    controller2.dispose();
    controller.dispose();
  });

  testWidgets('SMTC 控制事件正确路由到 PlaybackService 并回写 seek', (tester) async {
    final bridge = _FakeSmtcBridge();
    final playback = _FakePlayback();
    final controller = SmtcController(
      playback: playback,
      bridge: bridge,
      hwndProvider: () => 123,
      initTimeout: const Duration(seconds: 10),
    );
    controller.start(enabled: true);

    bridge.queuedEvents.addAll(const [
      SmtcEvent(SmtcEventType.play),
      SmtcEvent(SmtcEventType.pause),
      SmtcEvent(SmtcEventType.next),
      SmtcEvent(SmtcEventType.previous),
      SmtcEvent(SmtcEventType.stop),
      SmtcEvent(SmtcEventType.seek, value: 65000),
    ]);
    controller.pollOnce();
    await tester.pump();

    expect(playback.playCalls, 1);
    expect(playback.pauseCalls, 1);
    expect(playback.nextCalls, 1);
    expect(playback.previousCalls, 1);
    expect(playback.stopCalls, 1);
    expect(playback.seeks, [const Duration(seconds: 65)]);
    expect(
      bridge.playbackCalls.any((m) => m['positionMs'] == 65000),
      isTrue,
      reason: 'seek 后必须立即向 SMTC 时间线回写目标位置',
    );
    controller.dispose();
  });

  testWidgets('播放进度自然推进不频繁刷原生时间线，seek 跳变立即刷新', (tester) async {
    final bridge = _FakeSmtcBridge();
    final playback = _FakePlayback();
    final controller = SmtcController(
      playback: playback,
      bridge: bridge,
      hwndProvider: () => 123,
      pollInterval: const Duration(seconds: 10),
      initTimeout: const Duration(seconds: 30),
    );
    controller.start(enabled: true);
    final initialCount = bridge.playbackCalls.length;

    // 模拟正常播放推进：位置与预期时间线一致，不应产生新的 setPlayback 写入。
    playback.emit(
      playback.currentState.copyWith(position: const Duration(seconds: 11)),
    );
    expect(bridge.playbackCalls.length, initialCount);

    // 外部 seek 跳到 90 秒：偏差超 1.2s 阈值，必须立即同步。
    playback.emit(
      playback.currentState.copyWith(position: const Duration(seconds: 90)),
    );
    expect(bridge.playbackCalls.length, initialCount + 1);
    expect(bridge.playbackCalls.last['positionMs'], 90000);

    // 切换曲目必须立即推送新元数据。
    const newTrack = TrackRef(
      bvid: 'BV2next',
      cid: 999,
      title: '第二首',
      upName: 'UP2',
    );
    playback.emit(
      playback.currentState.copyWith(
        currentTrack: newTrack,
        position: Duration.zero,
      ),
    );
    expect(bridge.metadataCalls.last['title'], '第二首');
    controller.dispose();
  });

  test('dispose 幂等且释放后忽略后续播放流与开关', () {
    final bridge = _FakeSmtcBridge();
    final playback = _FakePlayback();
    final controller = SmtcController(
      playback: playback,
      bridge: bridge,
      hwndProvider: () => 123,
    );
    controller.start(enabled: true);
    controller.dispose();
    controller.dispose();
    expect(bridge.stopCalls, 1);
    controller.setEnabled(true);
    expect(bridge.startCalls, 1);
  });

  test('首帧整稿估值时长修正为真实分集时长时立即刷新时间线，不用 durationSec 兜底', () {
    final bridge = _FakeSmtcBridge();
    final playback = _FakePlayback();
    final controller = SmtcController(
      playback: playback,
      bridge: bridge,
      hwndProvider: () => 123,
      pollInterval: const Duration(hours: 1),
      initTimeout: const Duration(seconds: 5),
    )..start(enabled: true);

    // 首帧 s.duration 为 0，TrackRef.durationSec 是整稿 11732s：不应写入 11732000 误导 SMTC。
    playback.emit(
      playback.currentState.copyWith(
        status: PlaybackStatus.loading,
        duration: Duration.zero,
      ),
    );
    expect(bridge.playbackCalls.last['durationMs'], 0);

    // 真实分集时长 248.546s 解析出来：即使旧缓存 _lastSentDurationMs 为 0 也必须刷新。
    playback.emit(
      playback.currentState.copyWith(
        status: PlaybackStatus.playing,
        position: const Duration(seconds: 3),
        duration: const Duration(milliseconds: 248546),
      ),
    );
    expect(bridge.playbackCalls.last['durationMs'], 248546);

    // 非 0 -> 非 0 的时长精化（248546 -> 248500）也立即刷新。
    playback.emit(
      playback.currentState.copyWith(
        position: const Duration(seconds: 4),
        duration: const Duration(milliseconds: 248500),
      ),
    );
    expect(bridge.playbackCalls.last['durationMs'], 248500);
    controller.dispose();
  });

  test('封面异步下载完成补发纯元数据不扰时间线，切歌后旧封面结果作废', () async {
    final bridge = _FakeSmtcBridge();
    final playback = _FakePlayback();
    final completers = <String, Completer<String?>>{};
    final controller = SmtcController(
      playback: playback,
      bridge: bridge,
      hwndProvider: () => 123,
      coverFileLoader: (url) {
        final c = Completer<String?>();
        completers[url] = c;
        return c.future;
      },
      pollInterval: const Duration(hours: 1),
      initTimeout: const Duration(seconds: 5),
    )..start(enabled: true);

    playback.emit(
      playback.currentState.copyWith(
        currentTrack: const TrackRef(
          bvid: 'BV_coverA',
          cid: 1001,
          title: '歌A',
          coverUrl: 'https://i0.hdslb.com/a.jpg',
          durationSec: 200,
        ),
        position: const Duration(seconds: 5),
        duration: const Duration(seconds: 200),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    final playCallsBefore = bridge.playbackCalls.length;

    completers['https://i0.hdslb.com/a.jpg']!.complete('C:/temp/coverA.jpg');
    await Future<void>.delayed(Duration.zero);
    expect(bridge.metadataCalls.last['coverPath'], 'C:/temp/coverA.jpg');
    expect(bridge.metadataCalls.last['title'], '歌A');
    expect(bridge.playbackCalls.length, playCallsBefore);

    // 切到 B，B 的封面未完成；切到 C 后 B 的封面才回来，必须被丢弃。
    playback.emit(
      playback.currentState.copyWith(
        currentTrack: const TrackRef(
          bvid: 'BV_coverB',
          cid: 2002,
          title: '歌B',
          coverUrl: 'https://i0.hdslb.com/b.jpg',
          durationSec: 200,
        ),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    playback.emit(
      playback.currentState.copyWith(
        currentTrack: const TrackRef(
          bvid: 'BV_coverC',
          cid: 3003,
          title: '歌C',
          coverUrl: null,
          durationSec: 200,
        ),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    final metaBeforeStale = bridge.metadataCalls.length;
    completers['https://i0.hdslb.com/b.jpg']!.complete('C:/temp/coverB.jpg');
    await Future<void>.delayed(Duration.zero);
    expect(bridge.metadataCalls.length, metaBeforeStale);
    controller.dispose();
  });
}
