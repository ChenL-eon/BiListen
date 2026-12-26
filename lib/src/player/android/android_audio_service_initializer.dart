import 'package:audio_service/audio_service.dart' as svc;

import '../playback_service.dart';
import 'audio_handler.dart';

/// Android 媒体会话服务初始化器（保证全局只调用一次 `AudioService.init`）。
///
/// 注意：`AudioService.init` 内部断言仅允许初始化一次，因此缓存同一个 Future，
/// 防止重复触发导致二次 init 失败。
class AndroidAudioServiceInitializer {
  static Future<BitingAudioHandler>? _future;

  static Future<BitingAudioHandler> ensureInitialized(PlaybackService service) {
    return _future ??= svc.AudioService.init<BitingAudioHandler>(
      builder: () => BitingAudioHandler(service),
      config: const svc.AudioServiceConfig(
        androidNotificationChannelId: 'com.biting.app.audio.playback',
        androidNotificationChannelName: 'BiTing 音乐播放',
        androidNotificationChannelDescription: 'BiTing 后台音频播放控制通知',
        androidNotificationIcon: 'mipmap/ic_launcher',
        androidNotificationOngoing: false,
        androidStopForegroundOnPause: true,
      ),
    );
  }
}
