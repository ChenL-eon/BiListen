/// 应用基础信息。
///
/// 不引入 package_info_plus（零额外原生插件），此处值须与 pubspec.yaml 的 version（x.y.z+n）一致，
/// 由 test/core/app_info_test.dart 自动断言防漂移。
abstract final class AppInfo {
  static const String appName = 'BiListen';
  static const String version = '0.1.0';
  static const String buildNumber = '1';
  static const String fullVersion = '$version ($buildNumber)';
}
