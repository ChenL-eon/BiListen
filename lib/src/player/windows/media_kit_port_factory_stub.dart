import 'media_kit_player_port.dart';

/// 非 IO 平台的占位工厂（条件导入默认分支），不会被实际实例化。
MediaKitPlayerPort createMediaKitPlayerPort() {
  throw UnsupportedError(
    'media_kit player port is only available on IO platforms',
  );
}
