import 'media_kit_player_port.dart';
import 'real_media_kit_player_port.dart';

/// IO 桌面分支工厂：仅在 `Platform.isWindows` 时被调用。
MediaKitPlayerPort createMediaKitPlayerPort() {
  return RealMediaKitPlayerPort();
}
