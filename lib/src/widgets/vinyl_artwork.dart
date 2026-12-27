import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme/tokens.dart';
import 'bili_cover_image.dart';

/// 黑胶唱片圆盘（CustomPaint 绘制同心沟槽、高光扇面与中心标签）。
class VinylDisc extends StatelessWidget {
  const VinylDisc({
    required this.size,
    this.labelColor = AppTokens.vinylLabelMint,
    this.centerChild,
    this.showLabel = true,
    super.key,
  });

  final double size;
  final Color labelColor;

  /// 圆盘中心圆形内容（例如当前播放封面缩略图），传入时替代纯标签色。
  final Widget? centerChild;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _VinylDiscPainter(
          labelColor: centerChild != null || showLabel
              ? labelColor
              : AppTokens.vinylBlack,
        ),
        child: centerChild != null
            ? Center(
                child: SizedBox(
                  width: size * 0.54,
                  height: size * 0.54,
                  child: ClipOval(child: centerChild),
                ),
              )
            : null,
      ),
    );
  }
}

class _VinylDiscPainter extends CustomPainter {
  _VinylDiscPainter({required this.labelColor});

  final Color labelColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;

    // 外圈盘面底色。
    canvas.drawCircle(center, radius, Paint()..color = AppTokens.vinylBlack);

    // 斜向高光扇面（黑胶标志性反光弧带）。
    final sheenPaint = Paint()
      ..color = AppTokens.vinylSheen
      ..style = PaintingStyle.fill;
    for (final startAngle in [-0.75, 2.25]) {
      final path = Path()
        ..moveTo(center.dx, center.dy)
        ..arcTo(
          Rect.fromCircle(center: center, radius: radius * 0.96),
          startAngle,
          0.55,
          false,
        )
        ..close();
      canvas.drawPath(path, sheenPaint);
    }

    // 同心沟槽纹理。
    final groovePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.7, radius * 0.012)
      ..color = AppTokens.vinylGroove;
    for (var i = 0; i < 12; i++) {
      final r = radius * (0.40 + i * 0.048);
      canvas.drawCircle(center, r, groovePaint);
    }

    // 外缘亮边。
    canvas.drawCircle(
      center,
      radius - 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = AppTokens.vinylGroove,
    );

    // 中心标签圆与细环。
    canvas.drawCircle(center, radius * 0.33, Paint()..color = labelColor);
    canvas.drawCircle(
      center,
      radius * 0.33,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = AppTokens.inkBlack.withValues(alpha: 0.2),
    );

    // 中心轴孔。
    canvas.drawCircle(
      center,
      radius * 0.055,
      Paint()..color = AppTokens.canvasBg,
    );
  }

  @override
  bool shouldRepaint(covariant _VinylDiscPainter oldDelegate) =>
      oldDelegate.labelColor != labelColor;
}

/// 招牌「封面方卡 + 右侧露出半截黑胶」横向小卡（参考稿「编辑甄选」同款）。
///
/// 整张卡片点击与右下角深绿 ▶ 小圆钮均回调真实起播/详情动作，绝不摆放假歌名或死按钮。
class VinylCoverCard extends StatelessWidget {
  const VinylCoverCard({
    required this.title,
    required this.coverUrl,
    this.subtitle,
    this.onTap,
    this.onPlayTap,
    this.width = 182,
    super.key,
  });

  final String title;
  final String? coverUrl;
  final String? subtitle;
  final VoidCallback? onTap;
  final VoidCallback? onPlayTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final coverSize = width * 0.74;
    final discSize = width * 0.72;
    final artHeight = math.max(coverSize, discSize) + 4;

    return SizedBox(
      width: width,
      child: Material(
        color: AppTokens.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTokens.radiusCover),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppTokens.spaceXs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: width,
                  height: artHeight,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        right: 0,
                        top: (artHeight - discSize) / 2,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: AppTokens.cardShadow,
                          ),
                          child: VinylDisc(
                            size: discSize,
                            labelColor: AppTokens.vinylLabelMint,
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        top: (artHeight - coverSize) / 2,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusCover,
                            ),
                            boxShadow: AppTokens.coverShadow,
                          ),
                          child: BiliCoverImage(
                            url: coverUrl,
                            width: coverSize,
                            height: coverSize,
                            borderRadius: AppTokens.radiusCover,
                            iconSize: 36,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppTokens.spaceSm),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppTokens.textPrimary,
                            ),
                          ),
                          if (subtitle != null && subtitle!.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppTokens.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (onPlayTap != null) ...[
                      const SizedBox(width: AppTokens.spaceXs),
                      Material(
                        color: AppTokens.emerald,
                        shape: const CircleBorder(),
                        child: InkWell(
                          onTap: onPlayTap,
                          customBorder: const CircleBorder(),
                          child: const SizedBox(
                            width: 30,
                            height: 30,
                            child: Icon(
                              Icons.play_arrow_rounded,
                              color: AppTokens.cardWhite,
                              size: 18,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 播放页大幅「封面 + 右侧探出大半张黑胶」组合图（参考稿 DUMO 封面构图）。
class VinylHeroArtwork extends StatelessWidget {
  const VinylHeroArtwork({
    required this.coverUrl,
    required this.coverSize,
    this.exposeRatio = 0.42,
    super.key,
  });

  final String? coverUrl;
  final double coverSize;

  /// 黑胶从封面右侧露出的比例（相对黑胶直径）。
  final double exposeRatio;

  @override
  Widget build(BuildContext context) {
    final discSize = coverSize * 0.96;
    final discLeft = coverSize - discSize * (1 - exposeRatio);
    final totalWidth = discLeft + discSize;
    final topOffset = coverSize * 0.04;

    return SizedBox(
      width: totalWidth,
      height: coverSize + topOffset,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: discLeft,
            top: topOffset,
            child: VinylDisc(
              size: discSize,
              labelColor: AppTokens.vinylLabelMint,
            ),
          ),
          Positioned(
            left: 0,
            top: topOffset,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppTokens.radiusXl),
                boxShadow: AppTokens.coverShadow,
              ),
              child: BiliCoverImage(
                url: coverUrl,
                width: coverSize,
                height: coverSize,
                borderRadius: AppTokens.radiusXl,
                iconSize: 64,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
