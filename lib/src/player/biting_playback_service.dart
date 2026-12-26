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
class BitingPlaybackService implements PlaybackService {
  BitingPlaybackService({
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

  /// 会话代数令牌：切歌/stop/dispose 自增，使旧会话循环与慢响应立即失效。
  int _epoch = 0;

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

  @override
  Future<void> playTrack(
    TrackRef track, {
    List<TrackRef>? queue,
    AudioQuality? quality,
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
      initialPosition: Duration.zero,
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
    if (_sessionLoopRunning && _state.status == PlaybackStatus.loading) {
      ++_epoch;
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

    if (_activeStream == null || _activeStream!.isExpiredAt(_clock())) {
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
    if (_disposed || queue.isEmpty) return;
    final sessionId = ++_epoch;
    _prefetchTimer?.cancel();
    _sessionLoopRunning = true;

    try {
      var index = startIndex.clamp(0, queue.length - 1);
      var pos = initialPosition;
      var streamRetries = initialStreamRetries;
      var autoSkips = initialAutoSkips;
      var currentQuality = quality;
      var usedFallback = false;

      while (true) {
        if (sessionId != _epoch || _disposed) return;

        // 内层：同一首尝试（首次 + 最多 maxStreamRetriesPerTrack 次重解析续播）。
        while (streamRetries <= maxStreamRetriesPerTrack) {
          if (sessionId != _epoch || _disposed) return;

          final rawTrack = queue[index];
          _emit(
            _state.copyWith(
              status: PlaybackStatus.loading,
              currentTrack: rawTrack,
              queue: List<TrackRef>.unmodifiable(queue),
              queueIndex: index,
              position: pos,
              duration: rawTrack.durationSec > 0
                  ? Duration(seconds: rawTrack.durationSec)
                  : _state.duration,
              quality: currentQuality,
              clearError: true,
            ),
          );

          Object? failure;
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
            try {
              await _engine.load(
                url: resolved.stream.url,
                headers: resolved.stream.headers,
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
            final updatedQueue = List<TrackRef>.of(queue)
              ..[index] = resolved.track;
            _activeStream = resolved.stream;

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
        if (!allowSkipOnFail || queue.length <= 1) {
          await _engine.pause();
          if (sessionId == _epoch && !_disposed) {
            _emit(
              _state.copyWith(
                status: PlaybackStatus.error,
                quality: currentQuality,
                errorMessage: _friendlyErrorMessage(_state.errorMessage),
              ),
            );
          }
          return;
        }

        final maxSkips = queue.length - 1 < maxAutoSkipTracks
            ? queue.length - 1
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

        // 切下一首继续外层循环（album/queue 遍历，每首独立分配新的重试额度）。
        index = (index + 1) % queue.length;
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
        s.contains('Failed host lookup');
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
      if (detail.firstCid <= 0) {
        throw const BiliApiException(-404, '未获取到可播放分集 cid');
      }
      resolvedTrack = TrackRef(
        bvid: track.bvid,
        cid: detail.firstCid,
        title: track.title.trim().isNotEmpty ? track.title : detail.title,
        upName: track.upName ?? detail.ownerName,
        coverUrl: track.coverUrl ?? detail.coverUrl,
        durationSec: track.durationSec > 0
            ? track.durationSec
            : detail.durationSec,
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
        if (event.flag &&
            _state.status != PlaybackStatus.idle &&
            _state.status != PlaybackStatus.error) {
          _emit(_state.copyWith(status: PlaybackStatus.loading));
        }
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
