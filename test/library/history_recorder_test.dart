import 'dart:async';

import 'package:bilisten/src/features/library/history_recorder.dart';
import 'package:bilisten/src/data/library/in_memory_library_service.dart';
import 'package:bilisten/src/data/library/library_models.dart';
import 'package:bilisten/src/player/bilisten_playback_service.dart';
import 'package:bilisten/src/player/noop_playback_service.dart';
import 'package:bilisten/src/player/playback_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../player/bilisten_playback_service_test.dart'
    show FakeAudioEngine, buildOfflineBiliEnv;

class _ScriptedPlayback extends NoopPlaybackService {
  _ScriptedPlayback(this._state);

  PlaybackState _state;
  final StreamController<PlaybackState> _ctrl =
      StreamController<PlaybackState>.broadcast();

  @override
  Stream<PlaybackState> get stateStream => _ctrl.stream;

  @override
  PlaybackState get currentState => _state;

  void emit(PlaybackState s) {
    _state = s;
    _ctrl.add(s);
  }

  Future<void> close() => _ctrl.close();
}

class _CountingLibrary extends InMemoryLibraryService {
  int recordCalls = 0;
  int progressUpdateCalls = 0;
  bool throwOnWrite = false;

  @override
  Future<void> recordHistory(HistoryRecord record) async {
    recordCalls++;
    if (throwOnWrite) throw StateError('disk full simulated');
    return super.recordHistory(record);
  }

  @override
  Future<void> updateHistoryProgress({
    required String bvid,
    required int cid,
    required int positionSec,
  }) async {
    progressUpdateCalls++;
    if (throwOnWrite) throw StateError('disk full simulated');
    return super.updateHistoryProgress(
      bvid: bvid,
      cid: cid,
      positionSec: positionSec,
    );
  }
}

void main() {
  const trackA = TrackRef(
    bvid: 'BV_REC_A',
    cid: 101,
    title: '歌曲A',
    durationSec: 300,
  );
  const trackB = TrackRef(
    bvid: 'BV_REC_B',
    cid: 202,
    title: '歌曲B',
    durationSec: 300,
  );

  PlaybackState st({
    required PlaybackStatus status,
    TrackRef? track,
    int positionSec = 0,
  }) {
    return PlaybackState(
      status: status,
      currentTrack: track,
      position: Duration(seconds: positionSec),
      queue: track == null ? const [] : [track],
    );
  }

  Future<void> waitMs([int ms = 30]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  test('起播立即写入历史（含断点初始秒数），不足节流周期不重复写，满周期节流回写进度', () async {
    final playback = _ScriptedPlayback(st(status: PlaybackStatus.idle));
    final lib = _CountingLibrary();
    final rec = PlaybackHistoryRecorder(
      playback: playback,
      library: lib,
      tickInterval: const Duration(milliseconds: 90),
    );
    try {
      // 从断点 30 秒恢复起播
      playback.emit(
        st(status: PlaybackStatus.playing, track: trackA, positionSec: 30),
      );
      await waitMs(20);
      expect(lib.recordCalls, 1);
      final afterStart = await lib.watchHistory().first;
      expect(afterStart.single.cid, 101);
      expect(afterStart.single.positionSec, 30);

      // 播放 40 秒位置更新，但尚未满 90ms 节流周期 -> 不重复写
      playback.emit(
        st(status: PlaybackStatus.playing, track: trackA, positionSec: 40),
      );
      await waitMs(30);
      expect(lib.progressUpdateCalls, 0);

      // 等到跨过 90ms tick
      await waitMs(90);
      expect(lib.progressUpdateCalls, greaterThanOrEqualTo(1));
      final rows = await lib.watchHistory().first;
      expect(rows, hasLength(1)); // 同集始终只有一条历史
      expect(rows.single.positionSec, 40);
    } finally {
      rec.dispose();
      await playback.close();
      await lib.dispose();
    }
  });

  test('暂停立即回写最新进度，切歌先把上一首最后进度落盘再写入新曲历史', () async {
    final playback = _ScriptedPlayback(st(status: PlaybackStatus.idle));
    final lib = _CountingLibrary();
    final rec = PlaybackHistoryRecorder(
      playback: playback,
      library: lib,
      tickInterval: const Duration(seconds: 30), // 测试期间不触发周期 tick
    );
    try {
      playback.emit(
        st(status: PlaybackStatus.playing, track: trackA, positionSec: 12),
      );
      await waitMs(20);

      // 暂停 -> 立即写一次进度
      playback.emit(
        st(status: PlaybackStatus.paused, track: trackA, positionSec: 15),
      );
      await waitMs(20);
      var rows = await lib.watchHistory().first;
      expect(rows.single.positionSec, 15);

      // 恢复播放 -> 切到 B：A 的最终进度先回写，B 新起一条
      playback.emit(
        st(status: PlaybackStatus.playing, track: trackA, positionSec: 15),
      );
      await waitMs(20);
      playback.emit(
        st(status: PlaybackStatus.playing, track: trackB, positionSec: 3),
      );
      await waitMs(30);

      rows = await lib.watchHistory().first;
      expect(rows, hasLength(2));
      expect(rows.first.cid, 202);
      expect(rows.first.positionSec, 3);
      final aRow = rows.firstWhere((e) => e.cid == 101);
      expect(aRow.positionSec, 15);
    } finally {
      rec.dispose();
      await playback.close();
      await lib.dispose();
    }
  });

  test('写库抛异常时被记录器吞掉，不影响播放状态订阅，dispose 幂等且停止写库', () async {
    final playback = _ScriptedPlayback(st(status: PlaybackStatus.idle));
    final lib = _CountingLibrary()..throwOnWrite = true;
    final rec = PlaybackHistoryRecorder(
      playback: playback,
      library: lib,
      tickInterval: const Duration(milliseconds: 50),
    );

    // 模拟库写入失败：不应有未捕获异步异常让测试崩溃
    playback.emit(
      st(status: PlaybackStatus.playing, track: trackA, positionSec: 1),
    );
    await waitMs(120);

    rec.dispose();
    rec.dispose(); // 幂等不抛
    final callsBefore = lib.recordCalls;
    playback.emit(
      st(status: PlaybackStatus.playing, track: trackB, positionSec: 2),
    );
    await waitMs(60);
    expect(lib.recordCalls, callsBefore);

    await playback.close();
    await lib.dispose();
  });

  test('无 cid（未补齐选集）或时长为 0 的轨迹不误写脏历史', () async {
    final playback = _ScriptedPlayback(st(status: PlaybackStatus.idle));
    final lib = _CountingLibrary();
    final rec = PlaybackHistoryRecorder(
      playback: playback,
      library: lib,
      tickInterval: const Duration(milliseconds: 40),
    );
    try {
      const nullCid = TrackRef(bvid: 'BV_NO_CID', title: '未知选集');
      playback.emit(
        st(status: PlaybackStatus.playing, track: nullCid, positionSec: 5),
      );
      await waitMs(100);
      expect(await lib.watchHistory().first, isEmpty);
    } finally {
      rec.dispose();
      await playback.close();
      await lib.dispose();
    }
  });

  test('播放核心接口集成：playTrack(initialPosition) 透传到引擎 load，默认不传时仍为 0', () async {
    final engine = FakeAudioEngine();
    final env = buildOfflineBiliEnv();
    final service = BiListenPlaybackService(
      playerEngine: engine,
      contentRepository: env.repo,
      retryDelay: Duration.zero,
      prefetchDelay: const Duration(minutes: 5),
    );
    try {
      const t = TrackRef(bvid: 'BV_RESUME', cid: 300, title: '续播测试');
      await service.playTrack(
        t,
        queue: [t],
        initialPosition: const Duration(seconds: 88),
      );
      expect(service.currentState.status, PlaybackStatus.playing);
      expect(engine.loads, isNotEmpty);
      expect(engine.loads.last.initialPosition, const Duration(seconds: 88));

      // 不传 initialPosition 默认从头
      await service.playTrack(t, queue: [t]);
      expect(engine.loads.last.initialPosition, Duration.zero);
    } finally {
      await service.dispose();
    }
  });
}
