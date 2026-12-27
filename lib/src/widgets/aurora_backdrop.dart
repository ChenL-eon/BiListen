import 'package:material_ui/material_ui.dart';

import '../core/theme/tokens.dart';

/// 参考稿标志性的顶部极光弥散渐变背景（薄荷绿 / 淡紫 / 浅青蓝 → 米白底色无缝过渡）。
///
/// 使用多层径向渐变光斑叠加自然羽化，无需第三方模糊依赖，性能开销低。
/// 既可包整个页面 body，也可包详情底部弹窗内容。
class AuroraBackdrop extends StatelessWidget {
  const AuroraBackdrop({
    required this.child,
    this.topHeight = AppTokens.auroraTopHeightMobile,
    this.baseColor = AppTokens.canvasBg,
    super.key,
  });

  final Widget child;
  final double topHeight;
  final Color baseColor;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: baseColor,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: topHeight,
            child: IgnorePointer(child: _AuroraGlowField(baseColor: baseColor)),
          ),
          child,
        ],
      ),
    );
  }
}

class _AuroraGlowField extends StatelessWidget {
  const _AuroraGlowField({required this.baseColor});

  final Color baseColor;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            // 左上大面积薄荷青绿主光雾。
            _glowOrb(
              diameter: w * 1.05,
              color: AppTokens.auroraMint,
              opacity: 0.92,
              left: -w * 0.25,
              top: -h * 0.48,
            ),
            // 中部偏右薰衣草紫雾。
            _glowOrb(
              diameter: w * 0.9,
              color: AppTokens.auroraLavender,
              opacity: 0.88,
              left: w * 0.22,
              top: -h * 0.5,
            ),
            // 右上角浅青蓝雾。
            _glowOrb(
              diameter: w * 0.85,
              color: AppTokens.auroraSky,
              opacity: 0.78,
              right: -w * 0.28,
              top: -h * 0.38,
            ),
            // 左下补一团柔薄荷，让光雾向下铺开。
            _glowOrb(
              diameter: w * 0.72,
              color: AppTokens.auroraTeal,
              opacity: 0.5,
              left: -w * 0.18,
              top: -h * 0.05,
            ),
            // 底部向下融入米白底色的渐变遮罩，消除硬边界。
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      baseColor.withValues(alpha: 0),
                      baseColor.withValues(alpha: 0.25),
                      baseColor.withValues(alpha: 0.88),
                      baseColor,
                    ],
                    stops: const [0.0, 0.35, 0.75, 1.0],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _glowOrb({
    required double diameter,
    required Color color,
    required double opacity,
    double? left,
    double? right,
    double? top,
  }) {
    return Positioned(
      left: left,
      right: right,
      top: top,
      width: diameter,
      height: diameter,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              color.withValues(alpha: opacity),
              color.withValues(alpha: opacity * 0.6),
              color.withValues(alpha: 0),
            ],
            stops: const [0.0, 0.48, 1.0],
          ),
        ),
      ),
    );
  }
}
