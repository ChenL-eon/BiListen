/// 播放层统一抽象（纯 Dart 契约，禁止在此 import just_audio / media_kit / audio_service）。
///
/// 设计约束（见 AGENTS.md）：
/// - UI 与业务层只依赖 [PlaybackService] 接口，不感知底层播放器；
/// - 上层传 [TrackRef]（bvid/cid），实现层通过协议层实时解析音频直链，URL 不长期保存；
/// - Android 实现（阶段 3，just_audio + audio_service）与 Windows 实现（阶段 4，media_kit）
///   必须保持状态语义一致。
library;

/// 音质偏好。
///
/// 实际可播档位由 playurl 返回的 `dash.audio` 决定：先按偏好匹配档位 id，
/// 匹配不到时按码率就近降级；[auto] 表示取当前账号可用的最高码率。
enum AudioQuality {
  auto('自动最高'),
  k64('流畅 64K'),
  k132('标准 132K'),
  k192('较高 192K'),
  flac('无损 FLAC'),
  hiRes('Hi-Res');

  const AudioQuality(this.label);

  final String label;
}

/// 循环模式（PRD 3.1：顺序列表循环 / 单曲循环 / 随机播放）。
enum LoopMode {
  list('列表循环'),
  single('单曲循环'),
  shuffle('随机播放');

  const LoopMode(this.label);

  final String label;
}

/// 一首待播稿件（或稿件中的某一 P）。
///
/// 注意：音频区（au 号）接口已于 2026-11 停运，所有条目均走稿件链路 bvid + cid。
class TrackRef {
  const TrackRef({
    required this.bvid,
    this.cid,
    required this.title,
    this.partTitle,
    this.upName,
    this.coverUrl,
    this.durationSec = 0,
  });

  final String bvid;

  /// 分 P cid；为 null 或 <=0 时由播放前通过详情接口补齐当前稿件自身首集 cid。
  final int? cid;

  /// 稿件主标题（保留完整主标题用于检索/归属展示）。
  final String title;

  /// 分集/单 P 标题（如「丁世光-《Simon》」）；多集时 UI 优先展示它避免标题同质化。
  final String? partTitle;
  final String? upName;
  final String? coverUrl;
  final int durationSec;

  /// 面向用户的曲目主标题：有分集名优先展示分集名，否则回落稿件主标题。
  String get displayTitle {
    final p = partTitle?.trim();
    if (p != null && p.isNotEmpty) return p;
    return title;
  }

  /// 队列/收藏去重 key：cid 已知时精确到分 P。
  String get key => '$bvid:${cid ?? 0}';
}

/// 协议层解析出的一次性音频流信息。
///
/// 只缓存在内存里（有效期通常约 2 小时），禁止落数据库当长期直链。
class StreamInfo {
  const StreamInfo({
    required this.url,
    required this.headers,
    required this.expiresAt,
    this.qualityId = 0,
    this.bandwidth = 0,
    this.mimeType = '',
  });

  final String url;

  /// 音频 CDN 请求必须携带的请求头（桌面 UA、Referer、Origin、可选 Cookie）。
  final Map<String, String> headers;
  final DateTime expiresAt;
  final int qualityId;
  final int bandwidth;
  final String mimeType;

  /// 带安全余量的过期判断，避免即将过期时才开始请求 CDN。
  bool isExpiredAt(
    DateTime now, {
    Duration safetyMargin = const Duration(minutes: 5),
  }) {
    return !now.add(safetyMargin).isBefore(expiresAt);
  }
}

enum PlaybackStatus { idle, loading, playing, paused, completed, error }

class PlaybackState {
  const PlaybackState({
    required this.status,
    this.currentTrack,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.queue = const <TrackRef>[],
    this.queueIndex = -1,
    this.quality = AudioQuality.auto,
    this.loopMode = LoopMode.list,
    this.volume = 1.0,
    this.errorMessage,
  });

  factory PlaybackState.initial() =>
      const PlaybackState(status: PlaybackStatus.idle);

  final PlaybackStatus status;
  final TrackRef? currentTrack;
  final Duration position;
  final Duration duration;
  final List<TrackRef> queue;
  final int queueIndex;
  final AudioQuality quality;
  final LoopMode loopMode;
  final double volume;
  final String? errorMessage;

  PlaybackState copyWith({
    PlaybackStatus? status,
    TrackRef? currentTrack,
    Duration? position,
    Duration? duration,
    List<TrackRef>? queue,
    int? queueIndex,
    AudioQuality? quality,
    LoopMode? loopMode,
    double? volume,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PlaybackState(
      status: status ?? this.status,
      currentTrack: currentTrack ?? this.currentTrack,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      queue: queue ?? this.queue,
      queueIndex: queueIndex ?? this.queueIndex,
      quality: quality ?? this.quality,
      loopMode: loopMode ?? this.loopMode,
      volume: volume ?? this.volume,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// 双端播放器实现必须遵守的统一接口。
abstract interface class PlaybackService {
  Stream<PlaybackState> get stateStream;
  PlaybackState get currentState;

  /// 播放指定稿件；[queue] 不为空时替换当前队列，否则在现有上下文播放。
  /// [initialPosition] 可选起始播放进度（用于本地历史「断点续播」，默认从 0 开始）。
  Future<void> playTrack(
    TrackRef track, {
    List<TrackRef>? queue,
    AudioQuality? quality,
    Duration initialPosition = Duration.zero,
  });

  Future<void> playPause();

  /// 幂等播放（已在播放时不做任何事，供通知栏/耳机按键调用）。
  Future<void> play();

  /// 幂等暂停（未在播放时不做任何事）。
  Future<void> pause();

  Future<void> next();
  Future<void> previous();
  Future<void> seekTo(Duration position);
  Future<void> setVolume(double volume);
  Future<void> setQuality(AudioQuality quality);
  Future<void> setLoopMode(LoopMode mode);

  /// 跳转播放当前队列指定下标。
  Future<void> playFromQueue(int index);

  /// 追加到当前队列末尾（阶段 4a 队列管理），**不打断当前正在播放的曲目与进度**。
  ///
  /// 边界语义：若当前处于 idle（尚未起播或已停止且队列为空），追加后将立即播放新加入的第一首；
  /// 若 [tracks] 为空则不做任何事。队列内允许存在重复曲目。
  Future<void> appendToQueue(List<TrackRef> tracks);

  /// 设为「下一首播放」：把 [track] 插到当前正在播放的曲目正后方（紧邻的下一首），不打断当前播放。
  ///
  /// 边界语义：若当前正后方紧邻项与 [track] 的 `key` 相同，则不重复插入；若插入的就是当前
  /// 正在播放的曲目本身，也不移动自己。若当前处于 idle 无活跃播放，则直接起播该曲目。
  Future<void> playNextInQueue(TrackRef track);

  /// 删除队列中下标为 [index] 的曲目。
  ///
  /// 边界语义：
  /// - 删除非当前播放项：当前曲目与播放进度保持不变，`queueIndex` 自动跟随调整；
  /// - 删除当前播放项：若删除后队列非空，自动切播补位到该位置的曲目（原下一首顺延）；
  ///   若删除后队列为空，停止播放并回到 idle。
  Future<void> removeQueueItem(int index);

  /// 拖拽/按钮移动队列项：把原下标 [oldIndex] 的曲目移动到**移动完成后的最终下标** [newIndex]。
  ///
  /// 注意：参数语义对齐 Flutter 3.41+ `ReorderableListView.onReorderItem`（newIndex 已扣除移除位移）。
  /// **绝不打断当前播放**：即使移动的是当前正在播放的那首，也只调整其队列位置和 `queueIndex`，
  /// 不重新加载、不跳进度。越界或下标相等时不做任何事。
  Future<void> moveQueueItem(int oldIndex, int newIndex);

  /// 清空队列。
  ///
  /// [keepCurrent] 为 true（默认，UI「清空待播」语义）时：若当前有正在播放/暂停的曲目，只保留该曲目
  /// 作为队列第 0 项继续播完，其余全部清除；若当前 idle 则清空全部。
  /// [keepCurrent] 为 false 时：清空全部曲目并停止播放回到 idle。
  Future<void> clearQueue({bool keepCurrent = true});

  Future<void> stop();
  Future<void> dispose();
}
