import 'dart:async';
import 'dart:math';

import '../core/error/bili_exception.dart';
import '../data/bili/content_repository.dart';
import 'audio_engine.dart';
import 'playback_service.dart';

/// 跨平台共享的播放业务核心（纯 Dart，不 import 任何播放插件）。
///
/// 关键设计（关键风险点）：
/// 1. 会话代数 [_epoch]：每次切歌/重载自增，所有网络 await 后校验代数，慢响应绝不覆盖新曲目；
/// 2. 非重入有界恢复循环 [_runSession]：内部不递归调用自身，外层最多遍历当前队列剩余曲目一遍
///    （同时受 [maxAutoSkipTracks] 上限约束），内层同一首最多 1 + [maxStreamRetriesPerTrack] 次
///    尝试，因此无论队列全 403 还是单曲循环失败都**数学上必然终止**，绝不死循环或高频打接口；
/// 3. [AudioEngine.play] 立即返回不阻塞，播放中异步错误经 [AudioEngine.events] 回流本类统一恢复。
class BiListenPlaybackService implements PlaybackService {
  BiListenPlaybackService({
    required AudioEngine playerEngine,
    required ContentRepository contentRepository,
    DateTime Function()? clock,
    this.retryDelay = const Duration(milliseconds: 1500),
    this.prefetchDelay = const Duration(seconds: 5),
    this.maxAutoSkipTracks = 8,
    this.maxStreamRetriesPerTrack = 2,
  }) : _engine = playerEngine,
       _content = contentRepository,
       _clock = clock ?? DateTime.now {
    _engineSub = _engine.events.listen(
      _onEngineEvent,
      onError: (Object e) =>
          unawaited(_recoverMidPlayError(e.toString(), error: e)),
    );
  }

  final AudioEngine _engine;
  final ContentRepository _content;
  final DateTime Function() _clock;

  /// 403/410 等链接失效重解析前的退避等待。
  final Duration retryDelay;

  /// 开始播放后延迟多久预取下一首（与当前曲 playurl 拉开间隔，避免高频请求）。
  final Duration prefetchDelay;

  /// 单次故障最多连续跳过的下一首数量（同时受队列长度限制）。
  final int maxAutoSkipTracks;

  /// 同一首因链接失效/网络错误重解析的最大次数（不含首次加载）。
  final int maxStreamRetriesPerTrack;

  final StreamController<PlaybackState> _stateController =
      StreamController<PlaybackState>.broadcast();
  StreamSubscription<EngineEvent>? _engineSub;

  PlaybackState _state = PlaybackState.initial();

  /// 当前已加载进引擎的直链信息（仅内存，不持久化，不进数据库）。
  StreamInfo? _activeStream;

  /// 最近一次成功 load 进引擎的曲目 key：防止 loading 中暂停再点播放时误播旧引擎流（串歌）。
  String? _loadedTrackKey;

  /// 引擎 load 串行队列：并发慢响应解析即使先后返回，也绝不交叉并发调用底层 setUrl。
  Future<void> _engineLoadQueue = Future<void>.value();

  /// 会话代数令牌：切歌/stop/dispose 自增，使旧会话循环与慢响应立即失效。
  int _epoch = 0;

  /// 队列结构版本号：append/remove/move/clear 等不打断当前播放的队列操作自增。
  /// 供正在联网解析的 [_runSession] 检测「加载期间队列被用户修改过」，防止旧快照覆盖新队列。
  int _queueRev = 0;

  /// 当前是否有恢复会话循环在运行（防止播放中事件与加载恢复并发重入）。
  bool _sessionLoopRunning = false;

  bool _disposed = false;

  Timer? _prefetchTimer;
  ({String trackKey, AudioQuality quality, StreamInfo stream})? _prefetchCache;
  final Set<String> _prefetchTriedKeys = <String>{};
  final Random _random = Random();

  @override
  Stream<PlaybackState> get stateStream => _stateController.stream;

  @override
  PlaybackState get currentState => _state;

  void _emit(PlaybackState next) {
    if (_disposed) return;
    _state = next;
    _stateController.add(_state);
  }

  /// 将底层引擎 load 排入串行队列；轮到执行时若会话代数已过期则直接丢弃，绝不污染引擎。
  Future<void> _enqueueEngineLoad({
    required int sessionId,
    required StreamInfo stream,
    required Duration initialPosition,
    required String tag,
  }) {
    final completer = Completer<void>();
    _engineLoadQueue = _engineLoadQueue.catchError((_) {}).then((_) async {
      if (sessionId != _epoch || _disposed) {
        completer.complete();
        return;
      }
      try {
        await _engine.load(
          url: stream.url,
          headers: stream.headers,
          initialPosition: initialPosition,
          tag: tag,
        );
        if (!completer.isCompleted) completer.complete();
      } catch (e) {
        if (!completer.isCompleted) completer.completeError(e);
      }
    });
    return completer.future;
  }

  @override
  Future<void> playTrack(
    TrackRef track, {
    List<TrackRef>? queue,
    AudioQuality? quality,
    Duration initialPosition = Duration.zero,
  }) async {
    _ensureNotDisposed();
    _prefetchCache = null;
    _prefetchTriedKeys.clear();

    var targetQueue = (queue != null && queue.isNotEmpty)
        ? List<TrackRef>.unmodifiable(queue)
        : <TrackRef>[track];
    var index = targetQueue.indexWhere((e) => e.key == track.key);
    if (index < 0) {
      index = targetQueue.indexWhere(
        (e) => e.bvid == track.bvid && (track.cid == null || track.cid! <= 0),
      );
    }
    if (index < 0) {
      targetQueue = List<TrackRef>.unmodifiable(<TrackRef>[
        track,
        ...targetQueue,
      ]);
      index = 0;
    }

    await _runSession(
      queue: targetQueue,
      startIndex: index,
      quality: quality ?? _state.quality,
      initialPosition: initialPosition < Duration.zero
          ? Duration.zero
          : initialPosition,
      autoPlay: true,
      allowSkipOnFail: true,
      resetSkipBudget: true,
    );
  }

  @override
  Future<void> playPause() async {
    if (_state.status == PlaybackStatus.playing ||
        _state.status == PlaybackStatus.loading) {
      await pause();
    } else {
      await play();
    }
  }

  @override
  Future<void> play() async {
    _ensureNotDisposed();
    if (_state.status == PlaybackStatus.playing) return;

    if (_state.queue.isEmpty) return;
    final index = _state.queueIndex.clamp(0, _state.queue.length - 1);

    // 直链临期/过期或处于 error、completed 状态时，从对应位置重新解析起播，实现无缝恢复。
    final needReload =
        _activeStream == null ||
        _loadedTrackKey == null ||
        _state.currentTrack?.key != _loadedTrackKey ||
        _activeStream!.isExpiredAt(_clock()) ||
        _state.status == PlaybackStatus.error ||
        _state.status == PlaybackStatus.completed ||
        _state.status == PlaybackStatus.idle;

    if (needReload) {
      final startPos = _state.status == PlaybackStatus.completed
          ? Duration.zero
          : _state.position;
      await _runSession(
        queue: _state.queue,
        startIndex: index,
        quality: _state.quality,
        initialPosition: startPos,
        autoPlay: true,
        allowSkipOnFail: false,
        resetSkipBudget: true,
      );
    } else {
      try {
        await _engine.play();
      } catch (e) {
        await _recoverMidPlayError(e.toString(), error: e);
        return;
      }
      _emit(_state.copyWith(status: PlaybackStatus.playing, clearError: true));
    }
  }

  @override
  Future<void> pause() async {
    _ensureNotDisposed();
    if (_state.status != PlaybackStatus.playing &&
        _state.status != PlaybackStatus.loading) {
      return;
    }
    // 若暂停时正处于加载会话，递增代数终止尚未完成的自动恢复（用户主动要求暂停）。
    // 同时作废 _loadedTrackKey：引擎内可能仍是上一首旧流，下次 play() 必须重新 load 当前曲目。
    if (_sessionLoopRunning && _state.status == PlaybackStatus.loading) {
      ++_epoch;
      _loadedTrackKey = null;
    }
    await _engine.pause();
    _emit(_state.copyWith(status: PlaybackStatus.paused));
  }

  @override
  Future<void> next() async {
    _ensureNotDisposed();
    if (_state.queue.isEmpty) {
      if (_state.currentTrack != null) {
        await _runSession(
          queue: <TrackRef>[_state.currentTrack!],
          startIndex: 0,
          quality: _state.quality,
          initialPosition: Duration.zero,
          autoPlay: true,
          allowSkipOnFail: false,
          resetSkipBudget: true,
        );
      }
      return;
    }
    final nextIndex = _nextIndexForManual();
    await _runSession(
      queue: _state.queue,
      startIndex: nextIndex,
      quality: _state.quality,
      initialPosition: Duration.zero,
      autoPlay: true,
      allowSkipOnFail: true,
      resetSkipBudget: true,
    );
  }

  @override
  Future<void> previous() async {
    _ensureNotDisposed();
    if (_state.queue.isEmpty) {
      if (_state.currentTrack != null) {
        await _runSession(
          queue: <TrackRef>[_state.currentTrack!],
          startIndex: 0,
          quality: _state.quality,
          initialPosition: Duration.zero,
          autoPlay: true,
          allowSkipOnFail: false,
          resetSkipBudget: true,
        );
      }
      return;
    }
    final current = _state.queueIndex < 0 ? 0 : _state.queueIndex;
    final len = _state.queue.length;
    final prevIndex = (current - 1 + len) % len;
    await _runSession(
      queue: _state.queue,
      startIndex: prevIndex,
      quality: _state.quality,
      initialPosition: Duration.zero,
      autoPlay: true,
      allowSkipOnFail: true,
      resetSkipBudget: true,
    );
  }

  int _nextIndexForManual() {
    final len = _state.queue.length;
    if (len <= 1) return 0;
    final current = _state.queueIndex.clamp(0, len - 1);
    if (_state.loopMode == LoopMode.shuffle) {
      var pick = _random.nextInt(len);
      if (pick == current) pick = (pick + 1) % len;
      return pick;
    }
    return (current + 1) % len;
  }

  @override
  Future<void> seekTo(Duration position) async {
    _ensureNotDisposed();
    if (_state.currentTrack == null || _state.queue.isEmpty) return;
    var target = position < Duration.zero ? Duration.zero : position;
    if (_state.duration > Duration.zero && target > _state.duration) {
      target = _state.duration;
    }
    _emit(_state.copyWith(position: target));

    if (_activeStream == null ||
        _state.currentTrack?.key != _loadedTrackKey ||
        _activeStream!.isExpiredAt(_clock())) {
      final resume =
          _state.status == PlaybackStatus.playing ||
          _state.status == PlaybackStatus.loading;
      await _runSession(
        queue: _state.queue,
        startIndex: _state.queueIndex.clamp(0, _state.queue.length - 1),
        quality: _state.quality,
        initialPosition: target,
        autoPlay: resume,
        allowSkipOnFail: false,
        resetSkipBudget: false,
        forceNoPrefetch: true,
      );
      return;
    }
    await _engine.seek(target);
  }

  @override
  Future<void> setVolume(double volume) async {
    _ensureNotDisposed();
    final clamped = volume.clamp(0.0, 1.0).toDouble();
    await _engine.setVolume(clamped);
    _emit(_state.copyWith(volume: clamped));
  }

  @override
  Future<void> setQuality(AudioQuality quality) async {
    _ensureNotDisposed();
    if (quality == _state.quality) return;
    _prefetchCache = null;
    _prefetchTriedKeys.clear();

    final pos = _state.position;
    final resume =
        _state.status == PlaybackStatus.playing ||
        _state.status == PlaybackStatus.loading;

    if (_state.currentTrack == null || _state.queue.isEmpty) {
      _emit(_state.copyWith(quality: quality));
      return;
    }

    // 切音质重新解析目标档位并从原位置续播；失败时回退自动最高兜底。
    await _runSession(
      queue: _state.queue,
      startIndex: _state.queueIndex.clamp(0, _state.queue.length - 1),
      quality: quality,
      initialPosition: pos,
      autoPlay: resume,
      allowSkipOnFail: false,
      resetSkipBudget: true,
      forceNoPrefetch: true,
      fallbackQuality: AudioQuality.auto,
    );
  }

  @override
  Future<void> setLoopMode(LoopMode mode) async {
    _emit(_state.copyWith(loopMode: mode));
    if (mode == LoopMode.shuffle) {
      _prefetchTimer?.cancel();
    }
  }

  @override
  Future<void> playFromQueue(int index) async {
    _ensureNotDisposed();
    if (index < 0 || index >= _state.queue.length) return;
    await _runSession(
      queue: _state.queue,
      startIndex: index,
      quality: _state.quality,
      initialPosition: Duration.zero,
      autoPlay: true,
      allowSkipOnFail: true,
      resetSkipBudget: true,
    );
  }

  bool get _hasActiveQueueContext {
    return _state.queue.isNotEmpty &&
        _state.currentTrack != null &&
        _state.status != PlaybackStatus.idle &&
        _state.queueIndex >= 0 &&
        _state.queueIndex < _state.queue.length;
  }

  @override
  Future<void> appendToQueue(List<TrackRef> tracks) async {
    _ensureNotDisposed();
    if (tracks.isEmpty) return;

    if (_hasActiveQueueContext) {
      // 已在播放/暂停/加载：只追加到队尾，当前曲目、进度、直链完全不动。
      final nextQueue = List<TrackRef>.unmodifiable(<TrackRef>[
        ..._state.queue,
        ...tracks,
      ]);
      ++_queueRev;
      _emit(_state.copyWith(queue: nextQueue));
      _onQueueOrderChanged();
      return;
    }

    // 当前 idle：没有正在播放的歌曲会被打断，直接以新追加的列表起播第一首。
    await playTrack(tracks.first, queue: List<TrackRef>.unmodifiable(tracks));
  }

  @override
  Future<void> playNextInQueue(TrackRef track) async {
    _ensureNotDisposed();
    if (!_hasActiveQueueContext) {
      await playTrack(track, queue: <TrackRef>[track]);
      return;
    }

    final curIdx = _state.queueIndex;
    final q = _state.queue;
    final current = q[curIdx];
    // 插入的就是当前正在播放的曲目本身，或紧邻下一首已经是它：不重复插入、不动当前播放。
    if (current.key == track.key) return;
    if (curIdx + 1 < q.length && q[curIdx + 1].key == track.key) return;

    final next = List<TrackRef>.of(q)..insert(curIdx + 1, track);
    ++_queueRev;
    // 只插入在 curIdx 之后的位置，当前播放曲目的下标 curIdx 保持不变。
    _emit(_state.copyWith(queue: List<TrackRef>.unmodifiable(next)));
    _onQueueOrderChanged();
  }

  @override
  Future<void> removeQueueItem(int index) async {
    _ensureNotDisposed();
    final q = _state.queue;
    if (index < 0 || index >= q.length) return;

    final removingCurrent =
        index == _state.queueIndex && _hasActiveQueueContext;
    if (removingCurrent) {
      final next = List<TrackRef>.of(q)..removeAt(index);
      ++_queueRev;
      if (next.isEmpty) {
        await stop();
        return;
      }
      // 删除当前项后自动播放补位曲目：原下一首自然顺延到 index 位置；删最后一项则落到新末尾。
      final targetIdx = index < next.length ? index : next.length - 1;
      await _runSession(
        queue: List<TrackRef>.unmodifiable(next),
        startIndex: targetIdx,
        quality: _state.quality,
        initialPosition: Duration.zero,
        autoPlay: true,
        allowSkipOnFail: true,
        resetSkipBudget: true,
      );
      return;
    }

    // 删除非当前项：当前曲目引用、播放状态与进度完全保留。
    final next = List<TrackRef>.of(q)..removeAt(index);
    var curIdx = _state.queueIndex;
    if (curIdx >= 0) {
      if (index < curIdx) curIdx -= 1;
      if (next.isEmpty) {
        curIdx = -1;
      } else if (curIdx >= next.length) {
        curIdx = next.length - 1;
      }
    }
    ++_queueRev;
    _emit(
      _state.copyWith(
        queue: List<TrackRef>.unmodifiable(next),
        queueIndex: curIdx,
      ),
    );
    _onQueueOrderChanged();
  }

  @override
  Future<void> moveQueueItem(int oldIndex, int newIndex) async {
    _ensureNotDisposed();
    final q = _state.queue;
    if (q.length < 2 ||
        oldIndex < 0 ||
        oldIndex >= q.length ||
        newIndex < 0 ||
        newIndex >= q.length ||
        oldIndex == newIndex) {
      return;
    }

    final next = List<TrackRef>.of(q);
    final moved = next.removeAt(oldIndex);
    next.insert(newIndex, moved);

    // 用对象引用 identical 追踪当前播放项的新下标：即使队列里有重复 key 的歌曲也绝不会指错。
    var newCurIdx = _state.queueIndex;
    if (_state.queueIndex >= 0 && _state.queueIndex < q.length) {
      final curObj = q[_state.queueIndex];
      final found = next.indexWhere((e) => identical(e, curObj));
      if (found >= 0) newCurIdx = found;
    }

    ++_queueRev;
    // 绝不调用引擎 load/play/seek：移动当前曲目本身也绝不打断音乐、不重置进度。
    _emit(
      _state.copyWith(
        queue: List<TrackRef>.unmodifiable(next),
        queueIndex: newCurIdx,
      ),
    );
    _onQueueOrderChanged();
  }

  @override
  Future<void> clearQueue({bool keepCurrent = true}) async {
    _ensureNotDisposed();
    if (!keepCurrent) {
      ++_queueRev;
      await stop();
      return;
    }

    if (!_hasActiveQueueContext) {
      ++_queueRev;
      await stop();
      return;
    }

    if (_state.queue.length == 1 && _state.queueIndex == 0) return;

    // 只保留正在播放的这一首作为队列唯一项继续播完，其余待播项清空。
    final keepItem = _state.queue[_state.queueIndex];
    ++_queueRev;
    _emit(
      _state.copyWith(
        queue: List<TrackRef>.unmodifiable(<TrackRef>[keepItem]),
        queueIndex: 0,
      ),
    );
    _onQueueOrderChanged();
  }

  /// 队列顺序/长度变化后同步预取：下一首可能已变，作废旧预取缓存并按新顺序重新排期。
  void _onQueueOrderChanged() {
    _prefetchTimer?.cancel();
    _prefetchTimer = null;
    _prefetchCache = null;
    if (_state.status == PlaybackStatus.playing &&
        _state.loopMode != LoopMode.shuffle &&
        _state.queue.length >= 2 &&
        _state.queueIndex >= 0) {
      _schedulePrefetch(_epoch, _state.queue, _state.queueIndex);
    }
  }

  /// 非重入有界会话循环：负责加载某首并处理「同一首重解析」与「自动切下一首」。
  ///
  /// 终止性证明（外层迭代）：每次失败必执行 `autoSkips++`，当
  /// `autoSkips > min(queue.length - 1, maxAutoSkipTracks)` 或 `allowSkipOnFail == false`
  /// 时立即 return；内层每次未加载成功必执行 `streamRetries++` 并在超过
  /// [maxStreamRetriesPerTrack] 后 break。故循环次数严格有上界，必终止。
  Future<void> _runSession({
    required List<TrackRef> queue,
    required int startIndex,
    required AudioQuality quality,
    required Duration initialPosition,
    required bool autoPlay,
    required bool allowSkipOnFail,
    required bool resetSkipBudget,
    bool forceNoPrefetch = false,
    AudioQuality? fallbackQuality,
    int initialAutoSkips = 0,
    int initialStreamRetries = 0,
  }) async {
    var sessionQueue = queue;
    if (_disposed || sessionQueue.isEmpty) return;
    final sessionId = ++_epoch;
    _prefetchTimer?.cancel();
    _sessionLoopRunning = true;

    try {
      var index = startIndex.clamp(0, sessionQueue.length - 1);
      var pos = initialPosition;
      var streamRetries = initialStreamRetries;
      var autoSkips = initialAutoSkips;
      var currentQuality = quality;
      var usedFallback = false;

      while (true) {
        if (sessionId != _epoch || _disposed) return;

        var redirectCount = 0;
        Object? failure;
        // 内层：同一首尝试（首次 + 最多 maxStreamRetriesPerTrack 次重解析续播）。
        innerLoop:
        while (streamRetries <= maxStreamRetriesPerTrack) {
          if (sessionId != _epoch || _disposed) return;

          final rawTrack = sessionQueue[index];
          final revBeforeResolve = _queueRev;
          _emit(
            _state.copyWith(
              status: PlaybackStatus.loading,
              currentTrack: rawTrack,
              queue: List<TrackRef>.unmodifiable(sessionQueue),
              queueIndex: index,
              position: pos,
              duration: rawTrack.durationSec > 0
                  ? Duration(seconds: rawTrack.durationSec)
                  : _state.duration,
              quality: currentQuality,
              clearError: true,
            ),
          );

          ({TrackRef track, StreamInfo stream})? resolved;

          try {
            resolved = await _resolveTrackStream(
              rawTrack,
              currentQuality,
              allowPrefetchCache:
                  !forceNoPrefetch &&
                  streamRetries == 0 &&
                  pos == Duration.zero,
            );
          } catch (e) {
            failure = e;
          }

          if (failure == null && resolved != null) {
            // 关键并发保护：进入底层 load 前及排队执行前都校验会话代数。
            // 慢响应 A 即便在快请求 B 已开播后才解析返回，也绝不会 setUrl 灌进引擎覆盖 B。
            if (sessionId != _epoch || _disposed) return;
            try {
              await _enqueueEngineLoad(
                sessionId: sessionId,
                stream: resolved.stream,
                initialPosition: pos,
                tag: resolved.track.key,
              );
            } catch (e) {
              failure = e;
              resolved = null;
            }
          }

          if (failure == null && resolved != null) {
            if (sessionId != _epoch || _disposed) return;
            final updatedQueue = List<TrackRef>.of(sessionQueue)
              ..[index] = resolved.track;
            _activeStream = resolved.stream;
            _loadedTrackKey = resolved.track.key;

            var playStarted = !autoPlay;
            if (autoPlay) {
              try {
                await _engine.play();
                playStarted = true;
              } catch (e) {
                failure = e;
                playStarted = false;
              }
            }

            // 加载期间若用户执行过队列追加/删除/排序（_queueRev 变化），必须用最新 _state.queue 合并，
            // 绝不能用会话启动时的旧队列快照覆盖用户的修改。
            if (_queueRev != revBeforeResolve) {
              final resolvedTrack = resolved.track;
              final liveQueue = _state.queue;
              var liveIdx = liveQueue.indexWhere(
                (e) => e.key == resolvedTrack.key,
              );
              if (liveIdx < 0) {
                liveIdx = liveQueue.indexWhere((e) => e.key == rawTrack.key);
              }

              if (liveIdx < 0 || liveQueue.isEmpty) {
                // 正在加载的当前曲目已被用户从队列移除（如删当前项或清空队列）：暂停引擎。
                await _engine.pause();
                if (sessionId != _epoch || _disposed) return;
                if (liveQueue.isEmpty) {
                  _emit(
                    PlaybackState(
                      status: PlaybackStatus.idle,
                      quality: currentQuality,
                      loopMode: _state.loopMode,
                      volume: _state.volume,
                    ),
                  );
                  return;
                }
                // 队列里还有用户保留的其它歌曲：有界重定向到新队列第 0 首重新解析（最多 8 次硬上限）。
                redirectCount++;
                if (redirectCount > maxAutoSkipTracks) {
                  failure = StateError('队列频繁变更导致播放重定向超限');
                  break innerLoop;
                }
                sessionQueue = liveQueue;
                index = 0;
                pos = Duration.zero;
                streamRetries = 0;
                continue innerLoop;
              }

              final merged = List<TrackRef>.of(liveQueue)
                ..[liveIdx] = resolved.track;
              final mergedQueue = List<TrackRef>.unmodifiable(merged);
              index = liveIdx;
              sessionQueue = mergedQueue;
              if (playStarted) {
                if (sessionId != _epoch || _disposed) return;
                final d = _state.duration > Duration.zero
                    ? _state.duration
                    : Duration(seconds: resolved.track.durationSec);
                _emit(
                  _state.copyWith(
                    status: autoPlay
                        ? PlaybackStatus.playing
                        : PlaybackStatus.paused,
                    currentTrack: resolved.track,
                    queue: mergedQueue,
                    queueIndex: index,
                    position: pos,
                    duration: d,
                    quality: currentQuality,
                    clearError: true,
                  ),
                );
                if (autoPlay) _schedulePrefetch(sessionId, mergedQueue, index);
                return;
              }
            }

            if (playStarted) {
              if (sessionId != _epoch || _disposed) return;
              final d = _state.duration > Duration.zero
                  ? _state.duration
                  : Duration(seconds: resolved.track.durationSec);
              _emit(
                _state.copyWith(
                  status: autoPlay
                      ? PlaybackStatus.playing
                      : PlaybackStatus.paused,
                  currentTrack: resolved.track,
                  queue: List<TrackRef>.unmodifiable(updatedQueue),
                  queueIndex: index,
                  position: pos,
                  duration: d,
                  quality: currentQuality,
                  clearError: true,
                ),
              );
              if (autoPlay) _schedulePrefetch(sessionId, updatedQueue, index);
              return;
            }
          }

          // 本次加载/起播失败：判断是否值得原地重解析（403/410/网络类问题）。
          if (sessionId != _epoch || _disposed) return;
          if (_isLinkOrNetworkError(failure) &&
              streamRetries < maxStreamRetriesPerTrack) {
            streamRetries++;
            pos = _state.position; // 保留可能已播到的最新进度。
            if (retryDelay > Duration.zero) {
              await Future<void>.delayed(retryDelay);
            }
            continue;
          }
          break; // 非链接类错误或重试耗尽，跳出内层循环。
        }

        if (sessionId != _epoch || _disposed) return;

        // 切音质兜底：若指定音质解析不出，尝试一次自动最高再报错。
        if (fallbackQuality != null &&
            !usedFallback &&
            currentQuality != fallbackQuality) {
          usedFallback = true;
          currentQuality = fallbackQuality;
          streamRetries = 0;
          continue;
        }

        // 外层：判断是否允许自动切下一首，以及是否触及防死循环上限。
        if (!allowSkipOnFail || sessionQueue.length <= 1) {
          await _engine.pause();
          if (sessionId == _epoch && !_disposed) {
            _emit(
              _state.copyWith(
                status: PlaybackStatus.error,
                quality: currentQuality,
                errorMessage: _formatFailureMessage(failure),
              ),
            );
          }
          return;
        }

        final maxSkips = sessionQueue.length - 1 < maxAutoSkipTracks
            ? sessionQueue.length - 1
            : maxAutoSkipTracks;
        autoSkips++;
        if (autoSkips > maxSkips) {
          await _engine.pause();
          if (sessionId == _epoch && !_disposed) {
            _emit(
              _state.copyWith(
                status: PlaybackStatus.error,
                quality: currentQuality,
                errorMessage: '连续多首音频暂时无法播放，请检查网络、登录状态或稍后再试',
              ),
            );
          }
          return;
        }

        // 切下一首继续外层循环（album/sessionQueue 遍历，每首独立分配新的重试额度）。
        index = (index + 1) % sessionQueue.length;
        pos = Duration.zero;
        streamRetries = 0;
      }
    } finally {
      if (_epoch == sessionId) {
        _sessionLoopRunning = false;
      }
    }
  }

  String _friendlyErrorMessage(String? fallback) {
    return fallback != null && fallback.isNotEmpty
        ? fallback
        : '当前音频暂时无法播放（可尝试切换音质或检查网络）';
  }

  /// 优先展示协议层返回的具体业务原因（如未获取到音频地址、权限不足等），避免一刀切吞掉根因。
  String _formatFailureMessage(Object? failure) {
    if (failure is BiliApiException && failure.message.trim().isNotEmpty) {
      return failure.message.trim();
    }
    return _friendlyErrorMessage(_state.errorMessage);
  }

  bool _isLinkOrNetworkError(Object? e) {
    if (e == null) return false;
    if (e is BiliApiException) {
      // -404 稿件不存在、-101 未登录等业务错误原地重试无意义；WBI 签名失效 (-403) 拦截器已刷新，亦可再试一次。
      return e.code == -403 || e.isWbiKeyOrSignError;
    }
    final s = e.toString();
    return s.contains('403') ||
        s.contains('410') ||
        s.contains('HttpDataSource') ||
        s.contains('SourceException') ||
        s.contains('SocketException') ||
        s.contains('HttpException') ||
        s.contains('timeout') ||
        s.contains('TimeoutException') ||
        s.contains('Failed host lookup') ||
        // libmpv / ffmpeg http 拉流报错文本（Windows media_kit 引擎错误回流）。
        s.contains('Server returned 4') ||
        s.contains('Server returned 5') ||
        s.contains('HTTP error') ||
        s.contains('http error') ||
        s.contains('Failed to open') ||
        s.contains('Failed to recognize file format') ||
        s.contains('Network error');
  }

  Future<({TrackRef track, StreamInfo stream})> _resolveTrackStream(
    TrackRef track,
    AudioQuality quality, {
    required bool allowPrefetchCache,
  }) async {
    final hasCid = track.cid != null && track.cid! > 0;
    if (allowPrefetchCache &&
        hasCid &&
        _prefetchCache != null &&
        _prefetchCache!.trackKey == track.key &&
        _prefetchCache!.quality == quality &&
        !_prefetchCache!.stream.isExpiredAt(_clock())) {
      final cached = _prefetchCache!.stream;
      _prefetchCache = null; // 用掉即清，缓存里至多保留 1 首。
      return (track: track, stream: cached);
    }

    var resolvedTrack = track;
    if (!hasCid) {
      final detail = await _content.videoDetail(track.bvid);
      // 关键修复：跨稿件合集（ugc_season）里补 cid 必须用当前 bvid 自身 pages 的 cid，
      // 绝不能拿合集第 1 集（可能是别的 BV）的 cid 配当前 bvid 请求 playurl。
      final cid = detail.firstCid;
      if (cid <= 0) {
        throw const BiliApiException(-404, '未获取到该稿件可播放的分集 cid');
      }
      String? partTitle = track.partTitle;
      int partDuration = track.durationSec;
      for (final p in detail.pages) {
        if (p.cid == cid) {
          if (p.part.trim().isNotEmpty) partTitle = p.part.trim();
          if (partDuration <= 0 && p.durationSec > 0) {
            partDuration = p.durationSec;
          }
          break;
        }
      }
      resolvedTrack = TrackRef(
        bvid: track.bvid,
        cid: cid,
        title: track.title.trim().isNotEmpty ? track.title : detail.title,
        partTitle: partTitle,
        upName: track.upName ?? detail.ownerName,
        coverUrl: (track.coverUrl != null && track.coverUrl!.isNotEmpty)
            ? track.coverUrl
            : detail.coverUrl,
        durationSec: partDuration > 0 ? partDuration : detail.durationSec,
      );
    }

    final playResult = await _content.playUrl(
      resolvedTrack.bvid,
      resolvedTrack.cid!,
    );
    final stream = _content.buildStreamInfo(playResult, quality);
    return (track: resolvedTrack, stream: stream);
  }

  void _onEngineEvent(EngineEvent event) {
    if (_disposed) return;
    switch (event.type) {
      case EngineEventType.position:
        final pos = event.value ?? Duration.zero;
        if ((_state.position - pos).inMilliseconds.abs() >= 100) {
          _emit(_state.copyWith(position: pos));
        }
      case EngineEventType.duration:
        final d = event.value;
        if (d != null && d > Duration.zero && d != _state.duration) {
          _emit(_state.copyWith(duration: d));
        }
      case EngineEventType.buffering:
        // 底层网络缓冲（含暂停态 seek 重缓冲、Windows mpv buffering）绝不直接改写业务播放状态：
        // 若把暂停态改成 loading，缓冲结束的事件无法把它恢复回 paused（真机实测卡死需点两次按钮）。
        // 播放/暂停状态只由主动加载会话 _runSession 与 playingChanged 决定。
        break;
      case EngineEventType.playingChanged:
        if (event.flag) {
          if (_state.status != PlaybackStatus.playing) {
            _emit(
              _state.copyWith(status: PlaybackStatus.playing, clearError: true),
            );
          }
        } else if (_state.status == PlaybackStatus.playing) {
          _emit(_state.copyWith(status: PlaybackStatus.paused));
        }
      case EngineEventType.completed:
        if (!_sessionLoopRunning) {
          unawaited(_handleNaturalCompletion());
        }
      case EngineEventType.error:
        if (!_sessionLoopRunning) {
          unawaited(_recoverMidPlayError(event.message ?? '播放出错'));
        }
    }
  }

  Future<void> _recoverMidPlayError(String message, {Object? error}) async {
    if (_disposed || _state.status == PlaybackStatus.idle) return;
    if (_sessionLoopRunning) return;
    if (_state.queue.isEmpty || _state.currentTrack == null) {
      _emit(
        _state.copyWith(status: PlaybackStatus.error, errorMessage: message),
      );
      return;
    }

    final linkLike = _isLinkOrNetworkError(error ?? message);
    // 链接类失效从当前进度原地重解析续播；非链接错误多首直接切下一首（不白试当前曲），单曲直接报错。
    if (!linkLike && _state.queue.length <= 1) {
      await _engine.pause();
      _emit(
        _state.copyWith(
          status: PlaybackStatus.error,
          errorMessage: message.isNotEmpty ? message : '当前音频暂时无法播放',
        ),
      );
      return;
    }
    final startPos = linkLike ? _state.position : Duration.zero;
    await _runSession(
      queue: _state.queue,
      startIndex: _state.queueIndex.clamp(0, _state.queue.length - 1),
      quality: _state.quality,
      initialPosition: startPos,
      autoPlay: true,
      allowSkipOnFail: true,
      resetSkipBudget: true,
      forceNoPrefetch: true,
      initialAutoSkips: 0,
      initialStreamRetries: linkLike ? 0 : maxStreamRetriesPerTrack + 1,
    );
  }

  Future<void> _handleNaturalCompletion() async {
    if (_disposed || _state.status == PlaybackStatus.idle) return;
    final epoch = _epoch;

    if (_state.loopMode == LoopMode.single) {
      // 单曲循环：直接原链 seek 0 + play 重播，不重新打 playurl。
      try {
        await _engine.seek(Duration.zero);
        if (epoch != _epoch || _disposed) return;
        await _engine.play();
        if (epoch != _epoch || _disposed) return;
        _emit(
          _state.copyWith(
            status: PlaybackStatus.playing,
            position: Duration.zero,
          ),
        );
      } catch (e) {
        if (epoch == _epoch && !_disposed) {
          await _recoverMidPlayError(e.toString(), error: e);
        }
      }
      return;
    }

    if (_state.queue.isEmpty) {
      _emit(_state.copyWith(status: PlaybackStatus.completed));
      return;
    }

    final len = _state.queue.length;
    final current = _state.queueIndex.clamp(0, len - 1);
    var nextIndex = (current + 1) % len;
    if (_state.loopMode == LoopMode.shuffle && len > 1) {
      nextIndex = _random.nextInt(len);
      if (nextIndex == current) nextIndex = (current + 1) % len;
    }

    await _runSession(
      queue: _state.queue,
      startIndex: nextIndex,
      quality: _state.quality,
      initialPosition: Duration.zero,
      autoPlay: true,
      allowSkipOnFail: true,
      resetSkipBudget: true,
    );
  }

  void _schedulePrefetch(
    int sessionId,
    List<TrackRef> queue,
    int currentIndex,
  ) {
    _prefetchTimer?.cancel();
    // 随机模式下一首不确定，跳过预取避免无效 playurl 请求。
    if (_state.loopMode == LoopMode.shuffle) return;
    if (queue.length < 2) return;
    final nextIdx = (currentIndex + 1) % queue.length;
    final candidate = queue[nextIdx];
    final cid = candidate.cid;
    if (cid == null || cid <= 0) return; // 预取只打 playurl，不额外打 view。

    final quality = _state.quality;
    final dedupeKey = '${candidate.key}|${quality.name}';
    if (_prefetchTriedKeys.contains(dedupeKey)) return;

    _prefetchTimer = Timer(prefetchDelay, () async {
      if (sessionId != _epoch ||
          _disposed ||
          _state.status != PlaybackStatus.playing ||
          _state.loopMode == LoopMode.shuffle) {
        return;
      }
      _prefetchTriedKeys.add(dedupeKey);
      try {
        final pr = await _content.playUrl(candidate.bvid, cid);
        final stream = _content.buildStreamInfo(pr, quality);
        if (sessionId == _epoch && !_disposed) {
          _prefetchCache = (
            trackKey: candidate.key,
            quality: quality,
            stream: stream,
          );
        }
      } catch (_) {
        // AGENTS 铁律：预取失败静默放弃，不重试、不弹错。
      }
    });
  }

  void _ensureNotDisposed() {
    if (_disposed) {
      throw StateError('PlaybackService has been disposed');
    }
  }

  @override
  Future<void> stop() async {
    if (_disposed) return;
    ++_epoch;
    _sessionLoopRunning = false;
    _prefetchTimer?.cancel();
    _prefetchTimer = null;
    _prefetchCache = null;
    _prefetchTriedKeys.clear();
    _activeStream = null;
    _loadedTrackKey = null;
    await _engine.stop();
    _emit(
      PlaybackState(
        status: PlaybackStatus.idle,
        quality: _state.quality,
        loopMode: _state.loopMode,
        volume: _state.volume,
      ),
    );
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    ++_epoch;
    _sessionLoopRunning = false;
    _prefetchTimer?.cancel();
    _prefetchTimer = null;
    await _engineSub?.cancel();
    _engineSub = null;
    await _engine.dispose();
    await _stateController.close();
  }
}
