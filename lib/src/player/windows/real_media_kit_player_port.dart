import 'dart:async';

import 'package:media_kit/media_kit.dart' as mk;

import 'media_kit_player_port.dart';

/// `MediaKitPlayerPort` 的真实实现：封装 `media_kit`（libmpv）原生播放器。
///
/// 仅允许在 Windows 桌面分支实例化（由 `media_kit_port_factory_io.dart` 经条件导入提供）。
/// 以下细节均已核对 media_kit 1.2.6 源码：
/// - [mk.MediaKit.ensureInitialized] 是同步 void 方法且内部单次去重，不可在非支持平台调用；
/// - 音量属性 `volume` 直接传给 mpv，量程为 0~100；
/// - [mk.Media] 的 `httpHeaders` 会写入 mpv `http-header-fields`（桌面 UA/Referer/Origin/Cookie 有效），
///   `start` 会在文件 `start-file` 时设为 mpv `start` 属性（从指定秒数起播，无需手动再 seek）；
/// - `PlaylistMode.none` 对应 `loop-file=no` 与 `loop-playlist=no`，确保引擎层绝不自行循环，
///   单曲/列表/随机循环统一由上层 `BiListenPlaybackService` 处理。
class RealMediaKitPlayerPort implements MediaKitPlayerPort {
  RealMediaKitPlayerPort() {
    _initFuture = _init();
  }

  mk.Player? _player;
  Future<void>? _initFuture;

  final StreamController<Duration> _posC =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _durC =
      StreamController<Duration>.broadcast();
  final StreamController<bool> _playingC = StreamController<bool>.broadcast();
  final StreamController<bool> _bufferingC = StreamController<bool>.broadcast();
  final StreamController<bool> _completedC = StreamController<bool>.broadcast();
  final StreamController<String> _errorC = StreamController<String>.broadcast();

  final List<StreamSubscription<dynamic>> _subs =
      <StreamSubscription<dynamic>>[];
  bool _disposed = false;

  Future<void> _init() async {
    // 仅 Windows 桌面分支会走到此处；内部加载 libmpv 原生库。
    mk.MediaKit.ensureInitialized();
    final player = mk.Player(
      configuration: const mk.PlayerConfiguration(
        // Windows 系统音量合成器中显示的应用名称。
        title: 'BiListen',
        // 纯音频模式：无视频输出、关闭 mpv 屏幕控制条与字幕渲染（红线：不做视频画面）。
        vo: 'null',
        osc: false,
        libass: false,
      ),
    );
    _player = player;

    // 先订阅原生事件流再返回，避免初始化阶段漏事件；同步转发到本端口广播流。
    _subs.addAll(<StreamSubscription<dynamic>>[
      player.stream.position.listen((v) => _safeAdd(_posC, v)),
      player.stream.duration.listen((v) => _safeAdd(_durC, v)),
      player.stream.playing.listen((v) => _safeAdd(_playingC, v)),
      player.stream.buffering.listen((v) => _safeAdd(_bufferingC, v)),
      player.stream.completed.listen((v) => _safeAdd(_completedC, v)),
      player.stream.error.listen((v) => _safeAdd(_errorC, v)),
    ]);

    // 关闭引擎层循环，统一交给 BiListenPlaybackService。
    await player.setPlaylistMode(mk.PlaylistMode.none);
  }

  void _safeAdd<T>(StreamController<T> c, T value) {
    if (!_disposed && !c.isClosed) c.add(value);
  }

  Future<mk.Player> _ready() async {
    await _initFuture;
    final p = _player;
    if (p == null || _disposed) {
      throw StateError('MediaKitPlayerPort 已释放或不可用');
    }
    return p;
  }

  @override
  Stream<Duration> get positionStream => _posC.stream;

  @override
  Stream<Duration> get durationStream => _durC.stream;

  @override
  Stream<bool> get playingStream => _playingC.stream;

  @override
  Stream<bool> get bufferingStream => _bufferingC.stream;

  @override
  Stream<bool> get completedStream => _completedC.stream;

  @override
  Stream<String> get errorStream => _errorC.stream;

  @override
  Future<void> openUrl({
    required String url,
    required Map<String, String> headers,
    Duration? start,
    required bool play,
  }) async {
    final p = await _ready();
    await p.open(
      mk.Media(
        url,
        httpHeaders: headers,
        start: start != null && start > Duration.zero ? start : null,
      ),
      play: play,
    );
  }

  @override
  Future<void> play() async {
    final p = await _ready();
    await p.play();
  }

  @override
  Future<void> pause() async {
    final p = await _ready();
    await p.pause();
  }

  @override
  Future<void> seek(Duration position) async {
    final p = await _ready();
    await p.seek(position);
  }

  @override
  Future<void> setVolume(double volume0To100) async {
    final p = await _ready();
    await p.setVolume(volume0To100.clamp(0.0, 100.0));
  }

  @override
  Future<void> stop() async {
    final p = await _ready();
    await p.stop();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    // 若 mpv 初始化尚未完成，等待完成后释放 player，防悬挂句柄。
    try {
      await _initFuture;
    } catch (_) {
      // 初始化失败时直接清理控制器。
    }
    final p = _player;
    _player = null;
    if (p != null) {
      await p.dispose();
    }
    await _posC.close();
    await _durC.close();
    await _playingC.close();
    await _bufferingC.close();
    await _completedC.close();
    await _errorC.close();
  }
}
