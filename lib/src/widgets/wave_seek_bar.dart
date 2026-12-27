import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme/tokens.dart';

/// 参考稿同款正弦波浪进度条：已播段深墨黑波浪 + 白边黑圆手柄，未播段浅灰波浪。
///
/// 手势语义与 Slider 一致：拖动过程回调 [onChanged] 更新本地显示，
/// 松手回调 [onChangeEnd] 才真正执行 `seekTo`，避免拖动中频繁重定位音频。
class WaveSeekBar extends StatelessWidget {
  const WaveSeekBar({
    required this.value,
    required this.max,
    this.onChanged,
    this.onChangeEnd,
    this.height = 40,
    super.key,
  });

  /// 当前值（秒）。
  final double value;

  /// 最大值（秒），<=0 时禁用交互。
  final double max;

  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;
  final double height;

  bool get _enabled => max > 0 && onChanged != null && onChangeEnd != null;

  double _valueFromDx(double dx, double width) {
    if (width <= 0) return 0;
    return (dx / width).clamp(0.0, 1.0) * max;
  }

  @override
  Widget build(BuildContext context) {
    final progress = max > 0 ? (value / max).clamp(0.0, 1.0) : 0.0;

    return MouseRegion(
      cursor: _enabled ? SystemMouseCursors.click : MouseCursor.defer,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: _enabled
            ? (d) {
                final box = context.findRenderObject() as RenderBox?;
                if (box == null) return;
                final v = _valueFromDx(d.localPosition.dx, box.size.width);
                onChanged!(v);
                onChangeEnd!(v);
              }
            : null,
        onHorizontalDragStart: _enabled
            ? (d) {
                final box = context.findRenderObject() as RenderBox?;
                if (box == null) return;
                onChanged!(_valueFromDx(d.localPosition.dx, box.size.width));
              }
            : null,
        onHorizontalDragUpdate: _enabled
            ? (d) {
                final box = context.findRenderObject() as RenderBox?;
                if (box == null) return;
                onChanged!(_valueFromDx(d.localPosition.dx, box.size.width));
              }
            : null,
        onHorizontalDragEnd: _enabled ? (_) => onChangeEnd!(value) : null,
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(painter: _WaveSeekPainter(progress: progress)),
        ),
      ),
    );
  }
}

class _WaveSeekPainter extends CustomPainter {
  _WaveSeekPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final handleRadius = 7.5;
    final leftPad = handleRadius + 2;
    final rightPad = size.width - handleRadius - 2;
    final usable = (rightPad - leftPad).clamp(1.0, double.infinity);
    final progressX = leftPad + usable * progress;

    const wavelength = 24.0;
    const amplitude = 5.8;
    const step = 1.5;

    double waveY(double x) =>
        cy + amplitude * math.sin((x / wavelength) * 2 * math.pi);

    // 1. 未播放浅灰波浪底（整条先铺一层）。
    final basePath = Path();
    for (double x = leftPad; x <= rightPad; x += step) {
      if (x == leftPad) {
        basePath.moveTo(x, waveY(x));
      } else {
        basePath.lineTo(x, waveY(x));
      }
    }
    basePath.lineTo(rightPad, waveY(rightPad));
    canvas.drawPath(
      basePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = AppTokens.waveInactive,
    );

    // 2. 已播放深墨黑波浪覆盖。
    if (progressX > leftPad) {
      final activePath = Path()..moveTo(leftPad, waveY(leftPad));
      for (double x = leftPad + step; x < progressX; x += step) {
        activePath.lineTo(x, waveY(x));
      }
      activePath.lineTo(progressX, waveY(progressX));
      canvas.drawPath(
        activePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.4
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = AppTokens.inkBlack,
      );
    }

    // 3. 白边黑圆手柄游标（参考稿标志细节）。
    final handleCenter = Offset(progressX, waveY(progressX));
    canvas.drawCircle(
      handleCenter,
      handleRadius + 2.5,
      Paint()..color = AppTokens.cardWhite,
    );
    canvas.drawCircle(
      handleCenter,
      handleRadius,
      Paint()..color = AppTokens.inkBlack,
    );
  }

  @override
  bool shouldRepaint(covariant _WaveSeekPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
