import 'package:material_ui/material_ui.dart';

/// Design Tokens —— 阶段 6 视觉唯一来源。
///
/// 视觉权威参照：用户提供的音乐 App 风格参考稿（6 页手机稿，极光绿紫渐变顶 +
/// 深翡翠绿主色 + 薄荷绿光环 + 黑胶露出封面 + 珊瑚红爱心，原图归档于 .refs/design/）。
/// Windows 宽屏桌面端由 AI 按同一视觉语言适配（用户已授权）。
///
/// 铁律（AGENTS.md 第 4 节铁律 11）：
/// - 页面与组件禁止硬编码颜色、圆角、间距，统一从这里或 Theme 取值。
abstract final class AppTokens {
  // ---- 品牌与主色 ----
  static const Color seedColor = Color(0xFF0E6B4F);
  static const Brightness defaultBrightness = Brightness.light;

  /// 深翡翠绿（主色：深绿圆底图标、主按钮、选中态）。
  static const Color emerald = Color(0xFF0E6B4F);
  static const Color emeraldDeep = Color(0xFF084C37);
  static const Color emeraldSoft = Color(0xFFE2F3EB);
  static const Color emeraldSoftAlt = Color(0xFFD2EDE0);

  /// 荧光薄荷绿（中央播放球发光圆环、播放指示、点缀光斑）。
  static const Color mintGlow = Color(0xFF3DF2A8);
  static const Color mintGlowSoft = Color(0xFFA4F5D2);

  /// 珊瑚红（收藏爱心点缀色，参考稿唯一暖色焦点）。
  static const Color coralRed = Color(0xFFF65D61);
  static const Color coralRedSoft = Color(0xFFFFECEC);

  /// 墨色文字与主播放圆钮。
  static const Color textPrimary = Color(0xFF171A18);
  static const Color inkBlack = Color(0xFF222624);
  static const Color textSecondary = Color(0xFF6D756F);
  static const Color textMuted = Color(0xFFA1A8A2);
  static const Color iconTertiary = Color(0xFF8B938D);

  /// 背景、卡片与线条。
  static const Color canvasBg = Color(0xFFF6F8F4);
  static const Color cardWhite = Color(0xFFFFFFFF);
  static const Color surfaceSoft = Color(0xFFEFF3EE);
  static const Color surfaceMuted = Color(0xFFF3F5F1);
  static const Color hairline = Color(0xFFE7ECE6);
  static const Color chipBorder = Color(0xFFE3E9E2);
  static const Color transparent = Color(0x00000000);

  /// 黑胶唱片配色。
  static const Color vinylBlack = Color(0xFF1B1D1C);
  static const Color vinylGroove = Color(0xFF303532);
  static const Color vinylSheen = Color(0x12FFFFFF);
  static const Color vinylLabelMint = Color(0xFFBFEFD8);
  static const Color vinylLabelCream = Color(0xFFF3ECE0);

  /// 波浪进度条未播段。
  static const Color waveInactive = Color(0xFFD9E0DA);

  // ---- 极光弥散渐变色板（参考稿顶部薄荷绿 → 淡紫 → 浅青蓝） ----
  static const Color auroraMint = Color(0xFF9DF0CA);
  static const Color auroraTeal = Color(0xFF9EECE5);
  static const Color auroraLavender = Color(0xFFD4BEFA);
  static const Color auroraPurpleSoft = Color(0xFFE2D5FC);
  static const Color auroraSky = Color(0xFFADDFFF);

  static List<Color> get auroraBarGradient => [
    auroraMint.withValues(alpha: 0.92),
    auroraLavender.withValues(alpha: 0.78),
    auroraSky.withValues(alpha: 0.85),
  ];

  // ---- 「我的」页三个渐变叠图卡配色 ----
  static const Color gradCardMintStart = Color(0xFFCDF3E2);
  static const Color gradCardMintEnd = Color(0xFFB5E8D2);
  static const Color gradCardLavenderStart = Color(0xFFE3DAFF);
  static const Color gradCardLavenderEnd = Color(0xFFD6E3FF);
  static const Color gradCardSkyStart = Color(0xFFD2F2F5);
  static const Color gradCardSkyEnd = Color(0xFFC2E8F2);

  // ---- 圆角 ----
  static const double radiusXs = 8;
  static const double radiusSm = 8;
  static const double radiusSmPlus = 10;
  static const double radiusMd = 14;
  static const double radiusLg = 20;
  static const double radiusXl = 24;
  static const double radiusXxl = 28;
  static const double radiusCover = 18;
  static const double radiusPill = 999;

  // ---- 间距 ----
  static const double spaceXxs = 2;
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 16;
  static const double spaceLg = 24;
  static const double spaceXl = 32;
  static const double spaceXxl = 40;

  // ---- 阴影 ----
  static List<BoxShadow> get cardShadow => [
    BoxShadow(
      color: textPrimary.withValues(alpha: 0.045),
      blurRadius: 20,
      offset: const Offset(0, 6),
    ),
  ];

  static List<BoxShadow> get coverShadow => [
    BoxShadow(
      color: textPrimary.withValues(alpha: 0.13),
      blurRadius: 24,
      offset: const Offset(0, 10),
    ),
  ];

  static List<BoxShadow> get playDiscShadow => [
    BoxShadow(
      color: emerald.withValues(alpha: 0.16),
      blurRadius: 24,
      offset: const Offset(0, 8),
    ),
  ];

  static List<BoxShadow> get mintGlowShadows => [
    BoxShadow(
      color: mintGlow.withValues(alpha: 0.55),
      blurRadius: 18,
      spreadRadius: 2,
    ),
  ];

  // ---- 模糊与背景 ----
  static const double coverBlurSigma = 28;
  static const double auroraTopHeightMobile = 430;
  static const double auroraTopHeightDesktop = 380;

  // ---- 响应式断点（测试默认 800 宽走紧凑布局；Windows 桌面窗口 ≥900 走宽屏桌面布局） ----
  static const double desktopBreakpoint = 900;
  static const double tabletBreakpoint = 620;
  static const double contentMaxWidth = 1120;

  static ThemeData lightTheme() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: seedColor,
          brightness: defaultBrightness,
        ).copyWith(
          primary: emerald,
          onPrimary: cardWhite,
          primaryContainer: emeraldSoft,
          onPrimaryContainer: emeraldDeep,
          secondary: emerald,
          onSecondary: cardWhite,
          secondaryContainer: emeraldSoft,
          onSecondaryContainer: emeraldDeep,
          surface: canvasBg,
          onSurface: textPrimary,
          surfaceContainerLow: cardWhite,
          surfaceContainer: cardWhite,
          surfaceContainerHigh: surfaceSoft,
          surfaceContainerHighest: surfaceSoft,
          onSurfaceVariant: textSecondary,
          outline: textMuted,
          outlineVariant: hairline,
          error: coralRed,
        );

    final baseText = Typography.material2021().black.apply(
      bodyColor: textPrimary,
      displayColor: textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: canvasBg,
      textTheme: baseText.copyWith(
        headlineSmall: baseText.headlineSmall?.copyWith(
          fontWeight: FontWeight.w800,
          fontSize: 26,
          letterSpacing: -0.4,
        ),
        titleLarge: baseText.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 20,
        ),
        titleMedium: baseText.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 16,
        ),
        titleSmall: baseText.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
        bodyMedium: baseText.bodyMedium?.copyWith(fontSize: 14),
        bodySmall: baseText.bodySmall?.copyWith(
          fontSize: 12,
          color: textSecondary,
        ),
      ),
      iconTheme: const IconThemeData(color: textPrimary, size: 22),
      appBarTheme: const AppBarTheme(
        backgroundColor: canvasBg,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
        iconTheme: IconThemeData(color: textPrimary, size: 22),
      ),
      cardTheme: CardThemeData(
        color: cardWhite,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLg),
          side: const BorderSide(color: hairline),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: cardWhite,
        selectedColor: emerald,
        disabledColor: surfaceSoft,
        labelStyle: const TextStyle(
          color: textPrimary,
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
        ),
        secondaryLabelStyle: const TextStyle(
          color: cardWhite,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
        side: const BorderSide(color: chipBorder),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusPill),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: spaceSm,
          vertical: spaceXxs,
        ),
        showCheckmark: false,
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: emerald,
        unselectedLabelColor: textSecondary,
        labelStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        unselectedLabelStyle: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        indicatorColor: emerald,
        dividerColor: hairline,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardWhite,
        surfaceTintColor: transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusXl),
          side: const BorderSide(color: hairline),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: cardWhite,
        surfaceTintColor: transparent,
        elevation: 0,
        showDragHandle: false,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radiusXxl)),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: hairline,
        thickness: 1,
        space: 1,
      ),
      // 页面转场更跟手（收敛 Flutter 3.50 默认 450ms 至 260ms，避免底层路由迟迟不隐藏）。
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _SmoothPageTransitionsBuilder(),
          TargetPlatform.iOS: _SmoothPageTransitionsBuilder(),
          TargetPlatform.windows: _SmoothPageTransitionsBuilder(),
          TargetPlatform.macOS: _SmoothPageTransitionsBuilder(),
          TargetPlatform.linux: _SmoothPageTransitionsBuilder(),
        },
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: inkBlack,
        contentTextStyle: const TextStyle(color: cardWhite, fontSize: 13.5),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMd),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: emerald,
        inactiveTrackColor: waveInactive,
        thumbColor: inkBlack,
        overlayColor: emerald.withValues(alpha: 0.12),
        trackHeight: 3,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: emerald),
    );
  }
}

/// 保留 M3 FadeForwards 过渡视觉，仅收敛时长使页面进出更利落。
class _SmoothPageTransitionsBuilder extends FadeForwardsPageTransitionsBuilder {
  const _SmoothPageTransitionsBuilder();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 260);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 220);
}
