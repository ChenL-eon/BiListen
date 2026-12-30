import 'dart:async';

import '../../player/playback_service.dart';
import 'smtc_bridge.dart';

/// 阶段 9B：SMTC 与播放服务 / 全局热键互斥之间的纯 Dart 策略协调器。
///
/// 核心设计原则：
/// 1. **绝不错误停用物理媒体键热键**：只有收到原生 `initResult` 且 `value == 0`（SMTC 在
///    本窗口 HWND 上真正初始化成功）后才回调 [onSmtcActiveChanged](true) 通知桌面壳停用
///    物理媒体键热键（保留 Ctrl+Alt 备用键）；若 SMTC 初始化失败或超时未确认，始终保留
///    原物理媒体键热键，保证键盘按键控制绝不失效。
/// 2. **下行推送节流**：`playback.stateStream` 在播放中每秒推送进度，只在「曲目身份变化 /
///    播放状态变化 / 真实时长值变化（如首帧整稿时长修正为分集时长）/ 进度偏差超过 1.2s」时写原生
///    时间线，避免每秒高频刷 WinRT；SMTC 在 Playing 状态下会自行按系统时钟推进进度条。
/// 3. **无孤儿资源**：`stop` / `dispose` / 关闭开关时同步取消全部 Timer 与 Stream 订阅、
///    调用 `bridge.stop()` 原生 join 工作线程，并通过 [onSmtcActiveChanged](false) 恢复热键。
class SmtcController {
  SmtcController({
    required this.playback,
    required this.bridge,
    required this.hwndProvider,
    this.onSmtcActiveChanged,
    this.coverFileLoader,
    this.pollInterval = const Duration(milliseconds: 200),
    this.initTimeout = const Duration(milliseconds: 1800),
  });

  final PlaybackService playback;
  final SmtcBridge bridge;

  /// 主窗口 Win32 HWND 获取器（为 null 或 <=0 时无法绑定 SMTC，直接放弃启用）。
  final int? Function() hwndProvider;

  /// SMTC 就绪接管媒体键状态变化回调（true = SMTC 已接管物理媒体键；false = 恢复 App 热键）。
  void Function(bool active)? onSmtcActiveChanged;

  /// Dart 主动拉取 SMTC 事件间隔（默认 200ms，按键响应延迟人耳无感）。
  final Duration pollInterval;

  /// 原生初始化结果等待超时（超时仍未收到成功回调则不接管物理媒体键）。
  final Duration initTimeout;

  /// 封面本地缓存加载器（注入便于单测；生产环境为 `SmtcCoverCache.instance.load`）。
  /// 下载完成后补发一次纯元数据 `setMetadata(coverPath: ...)`，绝不触碰时间线。
  final Future<String?> Function(String coverUrl)? coverFileLoader;

  /// 已下载好的封面内存索引（url -> 本地路径），避免每次状态流刷新都重查缓存。
  final Map<String, String> _coverPathIndex = <String, String>{};

  /// 单调递增封面请求序号，切换曲目/关闭时自增使未完成的旧请求作废。
  int _coverRequestSeq = 0;

  bool _enabled = false;
  bool _smtcConfirmed = false;
  bool _notifiedActive = false;
  bool _disposed = false;

  Timer? _pollTimer;
  Timer? _initTimer;
  StreamSubscription<PlaybackState>? _playbackSub;

  String? _lastTrackKey;
  int? _lastStatusCode;
  int _lastSentPositionMs = 0;
  int _lastSentDurationMs = -1;
  final Stopwatch _clock = Stopwatch()..start();

  bool get isEnabled => _enabled;

  /// 是否已被原生确认就绪并正在接管物理媒体键（桌面壳据此决定是否停用媒体键热键）。
  bool get isSmtcConfirmed => _smtcConfirmed;

  /// 按持久化偏好初始化启动（幂等）。
  void start({required bool enabled}) {
    if (_disposed) return;
    setEnabled(enabled);
  }

  /// 开启或关闭 SMTC（同步非阻塞）。
  void setEnabled(bool enabled) {
    if (_disposed) return;
    if (enabled) {
      if (_enabled) return;
      final hwnd = hwndProvider();
      if (hwnd == null || hwnd <= 0) return;

      _enabled = true;
      _smtcConfirmed = false;
      _resetPushCache();

      _playbackSub = playback.stateStream.listen(
        _onPlaybackState,
        onError: (Object _) {},
      );
      _pollTimer = Timer.periodic(pollInterval, (_) => pollOnce());
      _initTimer = Timer(initTimeout, _onInitTimeout);

      final started = bridge.start(hwnd);
      if (!started) {
        // DLL 启动失败：立即清理并确保热键未被改动。
        _teardownInternal(notify: false);
        return;
      }
      bridge.setEnabled(true);
      // 立即推送一次当前播放状态（原生侧任务在工作线程初始化完成后按序执行，不会丢失）。
      _pushState(playback.currentState, force: true);
    } else {
      if (!_enabled) return;
      _teardownInternal(notify: true);
    }
  }

  /// 从原生队列拉取并处理 SMTC 事件（公开供单测同步驱动）。
  void pollOnce() {
    if (_disposed || !_enabled) return;
    List<SmtcEvent> events;
    try {
      events = bridge.pollEvents();
    } on Object {
      return;
    }

    for (final event in events) {
      if (!_enabled || _disposed) return;
      switch (event.type) {
        case SmtcEventType.play:
          _safeInvoke(playback.play);
        case SmtcEventType.pause:
          _safeInvoke(playback.pause);
        case SmtcEventType.next:
          _safeInvoke(playback.next);
        case SmtcEventType.previous:
          _safeInvoke(playback.previous);
        case SmtcEventType.stop:
          _safeInvoke(playback.stop);
        case SmtcEventType.seek:
          final posMs = event.value < 0 ? 0 : event.value;
          final s = playback.currentState;
          try {
            bridge.setPlayback(
              statusCode: mapStatusCode(s.status),
              positionMs: posMs,
              durationMs: _durationMsOf(s),
            );
          } on Object {
            // 忽略回写异常。
          }
          _safeInvoke(() => playback.seekTo(Duration(milliseconds: posMs)));
        case SmtcEventType.initResult:
          _handleInitResult(event.value);
      }
    }
  }

  /// 把播放状态映射为 SMTC 协议状态码：1 = Playing，2 = Paused（loading 归入暂停态防误按播放），0 = Stopped。
  static int mapStatusCode(PlaybackStatus status) {
    return switch (status) {
      PlaybackStatus.playing => 1,
      PlaybackStatus.paused || PlaybackStatus.loading => 2,
      PlaybackStatus.idle ||
      PlaybackStatus.completed ||
      PlaybackStatus.error => 0,
    };
  }

  void _handleInitResult(int value) {
    if (value == 0) {
      if (_smtcConfirmed) return;
      _smtcConfirmed = true;
      _notifiedActive = true;
      _initTimer?.cancel();
      _initTimer = null;
      onSmtcActiveChanged?.call(true);
      _pushState(playback.currentState, force: true);
    } else {
      // SMTC 初始化失败（如 GetForWindow 失败）：彻底关闭 SMTC 并恢复全量热键，优雅降级。
      _teardownInternal(notify: true);
    }
  }

  void _onInitTimeout() {
    _initTimer = null;
    if (_disposed || !_enabled || _smtcConfirmed) return;
    // 超时仍未确认 SMTC 就绪：保留 SMTC 继续工作（元数据可能晚到），但绝不关闭物理媒体键热键，
    // 确保键盘媒体键仍可正常使用。
    _smtcConfirmed = false;
  }

  void _onPlaybackState(PlaybackState state) {
    if (_disposed || !_enabled) return;
    _pushState(state);
  }

  void _pushMetadata({
    required TrackRef track,
    required int durationMs,
    required String trackKey,
    String? coverPath,
  }) {
    final title = track.displayTitle;
    final artist = (track.upName != null && track.upName!.trim().isNotEmpty)
        ? track.upName!.trim()
        : 'BiListen';

    try {
      bridge.setMetadata(
        title: title,
        artist: artist,
        coverUrl: track.coverUrl,
        coverPath: coverPath,
        durationMs: durationMs,
        canNext: true,
        canPrevious: true,
      );
    } on Object {
      // 忽略元数据写入异常。
    }

    if (coverPath != null && coverPath.isNotEmpty) return;
    final coverUrl = track.coverUrl?.trim();
    if (coverUrl == null || coverUrl.isEmpty || coverFileLoader == null) return;

    final seq = ++_coverRequestSeq;
    final loader = coverFileLoader!;
    unawaited(
      loader(coverUrl).then((localPath) {
        if (localPath == null || localPath.isEmpty) return;
        _coverPathIndex[coverUrl] = localPath;
        if (_coverPathIndex.length > 32) {
          _coverPathIndex.remove(_coverPathIndex.keys.first);
        }
        // 严格校验：仍是启用状态且请求序号与当前曲目未变，绝不把上一首封面写到新曲上！
        if (_disposed || !_enabled || seq != _coverRequestSeq) return;
        final curTrack = playback.currentState.currentTrack;
        if (curTrack == null) return;
        if ('${curTrack.bvid}:${curTrack.cid ?? 0}' != trackKey) return;
        try {
          final curDurMs = playback.currentState.duration.inMilliseconds;
          bridge.setMetadata(
            title: title,
            artist: artist,
            coverUrl: track.coverUrl,
            coverPath: localPath,
            durationMs: curDurMs > 0 ? curDurMs : durationMs,
            canNext: true,
            canPrevious: true,
          );
        } on Object {
          // 忽略补发异常。
        }
      }, onError: (Object _) {}),
    );
  }

  void _pushState(PlaybackState s, {bool force = false}) {
    if (!_enabled) return;
    final track = s.currentTrack;
    final durationMs = _durationMsOf(s);
    final positionMs = s.position.inMilliseconds < 0
        ? 0
        : s.position.inMilliseconds;
    final statusCode = mapStatusCode(s.status);

    if (track == null) {
      // 无当前曲目（idle）：仅在状态变化时同步一次 Stopped，清掉上一首元数据。
      if (force || _lastStatusCode != statusCode) {
        _coverRequestSeq++;
        try {
          bridge.setMetadata(
            title: '',
            artist: '',
            coverUrl: '',
            coverPath: '',
            durationMs: 0,
            canNext: false,
            canPrevious: false,
          );
          bridge.setPlayback(statusCode: 0, positionMs: 0, durationMs: 0);
        } on Object {
          // 忽略写入异常。
        }
        _lastStatusCode = statusCode;
        _lastTrackKey = null;
        _lastSentPositionMs = 0;
        _lastSentDurationMs = 0;
      }
      return;
    }

    // 曲目唯一身份以 bvid + cid 为准：避免封面 URL/标题字段补全时被误判成「切歌」重置进度。
    final trackKey = '${track.bvid}:${track.cid ?? 0}';
    final trackChanged = trackKey != _lastTrackKey;
    final statusChanged = statusCode != _lastStatusCode;

    if (force || trackChanged) {
      final url = track.coverUrl?.trim();
      final cachedPath = (url != null && url.isNotEmpty)
          ? _coverPathIndex[url]
          : null;
      _pushMetadata(
        track: track,
        durationMs: durationMs,
        trackKey: trackKey,
        coverPath: cachedPath,
      );
    }

    // 只要真实时长发生变化（如首帧估值修正为 mpv 解析的真实分集时长）就立即刷新时间线。
    final durationChanged = durationMs != _lastSentDurationMs;

    // 计算自上次推送以来自然播放应走的进度，超出 1.2s 视为外部 seek/跳播。
    final elapsedMs = statusCode == 1
        ? _clock.elapsedMilliseconds - _lastSentAtMs
        : 0;
    final expectedPosMs = _lastSentPositionMs + elapsedMs;
    final seekDetected = (positionMs - expectedPosMs).abs() > 1200;

    if (force ||
        trackChanged ||
        statusChanged ||
        seekDetected ||
        durationChanged) {
      try {
        bridge.setPlayback(
          statusCode: statusCode,
          positionMs: positionMs,
          durationMs: durationMs,
        );
      } on Object {
        // 忽略时间线写入异常。
      }
      _lastSentPositionMs = positionMs;
      _lastSentAtMs = _clock.elapsedMilliseconds;
      _lastSentDurationMs = durationMs;
      _lastStatusCode = statusCode;
      _lastTrackKey = trackKey;
    }
  }

  int _lastSentAtMs = 0;

  int _durationMsOf(PlaybackState s) {
    // 只采用播放器解析出的真实当前媒体时长 `s.duration`；多 P 稿件的整稿 `durationSec`
    // 会远大于单 P 时长，不再用其兜底，避免 SMTC 进度条显示错误总时长。
    final d = s.duration.inMilliseconds;
    return d > 0 ? d : 0;
  }

  void _resetPushCache() {
    _lastTrackKey = null;
    _lastStatusCode = null;
    _lastSentPositionMs = 0;
    _lastSentAtMs = _clock.elapsedMilliseconds;
    _lastSentDurationMs = -1;
  }

  Future<void> _safeInvoke(Future<void> Function() action) async {
    try {
      await action();
    } on Object {
      // 播放业务异常由播放状态流呈现，不在 SMTC 回调栈中抛出。
    }
  }

  void _teardownInternal({required bool notify}) {
    final shouldNotify = notify && _notifiedActive;
    _enabled = false;
    _smtcConfirmed = false;
    _notifiedActive = false;
    _coverRequestSeq++;

    _pollTimer?.cancel();
    _pollTimer = null;
    _initTimer?.cancel();
    _initTimer = null;
    unawaited(_playbackSub?.cancel());
    _playbackSub = null;
    _resetPushCache();

    try {
      bridge.setEnabled(false);
    } on Object {
      // 忽略关闭异常。
    }
    try {
      bridge.stop();
    } on Object {
      // 忽略 stop 异常。
    }

    if (shouldNotify) {
      onSmtcActiveChanged?.call(false);
    }
  }

  /// 释放全部资源（幂等，容器销毁与桌面壳退出前调用）。
  void dispose() {
    if (_disposed) return;
    _teardownInternal(notify: true);
    _disposed = true;
    onSmtcActiveChanged = null;
  }
}
