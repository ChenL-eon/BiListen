import 'dart:async';

import 'package:just_audio/just_audio.dart' as ja;

import '../audio_engine.dart';

/// Android 端基于 just_audio 的底层音频引擎实现。
///
/// 注意（已核对 just_audio 0.10.6 源码）：
/// - `AudioPlayer.play()` 返回的 Future 要等到本次播放结束/暂停才 complete，
///   因此 [play] 内部必须非阻塞触发（unawaited + catchError 转 events），绝不 await；
/// - headers 通过 `setUrl(..., headers: ...)` 传入 ExoPlayer DefaultHttpDataSource，
///   包含协议层给出的桌面 UA / Referer / Origin / Cookie，用于绕过 CDN 防盗链。
class JustAudioEngine implements AudioEngine {
  JustAudioEngine() {
    _subscriptions.addAll([
      _player.playerStateStream.listen((ps) {
        if (ps.processingState == ja.ProcessingState.completed) {
          // 自然播完统一只发 completed，由业务层按循环模式处理，避免先闪一下暂停态。
          _emit(EngineEvent.completed());
          return;
        }
        final buffering =
            ps.processingState == ja.ProcessingState.buffering ||
            ps.processingState == ja.ProcessingState.loading;
        // 关键：ExoPlayer 在缓冲期间（含暂停态 seek 重缓冲）isPlaying 也会暂时变 false，
        // 若此时上报 playingChanged(false) 会被上层误判为用户暂停；只在非缓冲态才上报停止。
        if (ps.playing || !buffering) {
          _emit(EngineEvent.playingChanged(ps.playing));
        }
        _emit(EngineEvent.buffering(buffering));
      }),
      _player.positionStream.listen((p) => _emit(EngineEvent.position(p))),
      _player.durationStream.listen((d) => _emit(EngineEvent.duration(d))),
    ]);
  }

  final ja.AudioPlayer _player = ja.AudioPlayer();
  final StreamController<EngineEvent> _controller =
      StreamController<EngineEvent>.broadcast();
  final List<StreamSubscription<dynamic>> _subscriptions =
      <StreamSubscription<dynamic>>[];

  bool _disposed = false;
  bool _playRequested = false;

  void _emit(EngineEvent e) {
    if (_disposed || _controller.isClosed) return;
    _controller.add(e);
  }

  @override
  Stream<EngineEvent> get events => _controller.stream;

  @override
  Future<void> load({
    required String url,
    required Map<String, String> headers,
    required Duration initialPosition,
    required String tag,
  }) async {
    _playRequested = false;
    await _player.setUrl(
      url,
      headers: headers,
      initialPosition: initialPosition,
      tag: tag,
    );
  }

  @override
  Future<void> play() async {
    if (_disposed) return;
    _playRequested = true;
    unawaited(
      _player.play().catchError((Object e, StackTrace st) {
        // 仅在本次播放请求仍有效时上报异步播放错误。
        if (_playRequested && !_disposed) {
          _emit(EngineEvent.error(e.toString()));
        }
      }),
    );
  }

  @override
  Future<void> pause() async {
    _playRequested = false;
    await _player.pause();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);

  @override
  Future<void> stop() async {
    _playRequested = false;
    await _player.stop();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _playRequested = false;
    for (final s in _subscriptions) {
      await s.cancel();
    }
    _subscriptions.clear();
    await _player.dispose();
    await _controller.close();
  }
}
