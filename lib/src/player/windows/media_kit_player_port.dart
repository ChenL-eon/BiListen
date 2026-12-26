/// `media_kit` 底层播放器的纯 Dart 端口接口（不 import package:media_kit/*）。
///
/// 用途：把 Windows 引擎适配层 [MediaKitAudioEngine] 与 mpv 原生库解耦，
/// 使所有加载/音量换算/播完去抖/事件映射逻辑均可在无 mpv 原生库的环境下完整单元测试。
abstract interface class MediaKitPlayerPort {
  Stream<Duration> get positionStream;
  Stream<Duration> get durationStream;
  Stream<bool> get playingStream;
  Stream<bool> get bufferingStream;
  Stream<bool> get completedStream;

  /// 底层播放错误消息流（对应 media_kit `player.stream.error`，类型为 String）。
  Stream<String> get errorStream;

  /// 打开单个网络音频 URL（引擎底层 playlist 每次只放 1 首，队列由业务层统一管理）。
  ///
  /// [play] 为 false 时保持暂停待命（对应 `AudioEngine.load` 不自动播放契约）；
  /// [start] 非空且大于 0 时指定从该进度起播；
  /// [headers] 为协议层提供的桌面 UA / Referer / Origin / Cookie 防盗链头。
  Future<void> openUrl({
    required String url,
    required Map<String, String> headers,
    Duration? start,
    required bool play,
  });

  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);

  /// 设置 mpv 音量（**量程 0~100**，由调用方把业务层 0~1 乘 100 后传入）。
  Future<void> setVolume(double volume0To100);

  Future<void> stop();
  Future<void> dispose();
}
