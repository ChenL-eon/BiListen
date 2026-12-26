/// 应用基础信息。
///
/// 阶段 1 不引入 package_info_plus，手动与 pubspec.yaml 的 version 保持一致；
/// 阶段 5（设置/关于页）接入自动读取版本号后再移除硬编码。
abstract final class AppInfo {
  static const String appName = 'BiTing';
  static const String version = '0.1.0';
  static const String buildNumber = '1';
  static const String fullVersion = '$version ($buildNumber)';
}
