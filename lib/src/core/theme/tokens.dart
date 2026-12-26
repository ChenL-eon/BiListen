import 'package:material_ui/material_ui.dart';

/// Design Tokens —— 后续以 Figma 变量/样式导出的值为准覆盖此处。
///
/// 规则（见 AGENTS.md 铁律 11）：
/// - 页面与组件禁止硬编码颜色、圆角、间距，统一从这里或 Theme 取值；
/// - Figma 改版后只改本文件（或后续按主题拆分文件），不逐页改样式。
abstract final class AppTokens {
  // ---- 品牌与主题 ----
  static const Color seedColor = Color(0xFF3B6FF5);
  static const Brightness defaultBrightness = Brightness.light;

  // ---- 圆角 ----
  static const double radiusSm = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 20;

  // ---- 间距 ----
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 16;
  static const double spaceLg = 24;
  static const double spaceXl = 32;

  // ---- 封面模糊背景（播放页用，Figma 定稿后调整） ----
  static const double coverBlurSigma = 24;

  static ThemeData lightTheme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: defaultBrightness,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
      ),
    );
  }
}
