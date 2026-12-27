import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme/tokens.dart';

/// 阶段 6 标志性正弦波浪进度条。
///
/// 已播部分为较密高的正弦波、未播部分为低平浅波，播放头为黑胶小圆环，下方可选时间刻度；
/// 支持点按与横向拖动跳转（不依赖 Slider 高度限制，便于做大幅波形视觉）。
class WaveSeekBar extends StatefulWidget {
  const WaveSeekBar({
    required this.value,
    required this.max,
    this.onChanged,
    this.onChangeEnd,
    this.onChangeCancel,
    this.height = 76,
    super.key,
  });

  /// 当前播放位置（秒）。
  final double value;

  /// 总时长（秒）。
  final double max;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;

  /// 手势被取消（如来电/系统手势抢占）时回调，用于父组件复位拖拽态且**不**执行 seek。
  final VoidCallback? onChangeCancel;
  final double height;

  @override
  State<WaveSeekBar> createState() => _WaveSeekBarState();
}

class _WaveSeekBarState extends State<WaveSeekBar> {
  /// 当前手势过程中最新算出的目标秒数：松手时回调它，避免读 build 前的旧 widget.value。
  double? _activeDragValue;

  /// 本次指针交互是否已被系统取消（来电/弹窗抢占）：用于跳过后续识别器派发的 dragEnd 防误 seek。
  bool _cancelled = false;

  double _resolveValue(double dx, double width) {
    if (width <= 0) return widget.value;
    final fraction = (dx / width).clamp(0.0, 1.0);
    final max = widget.max > 0 ? widget.max : 1;
    return (fraction * max).clamp(0.0, max).toDouble();
  }

  void _updateDrag(double dx, double width) {
    final v = _resolveValue(dx, width);
    _activeDragValue = v;
    widget.onChanged?.call(v);
  }

  void _handleCancel() {
    if (_cancelled) return;
    _cancelled = true;
    _activeDragValue = null;
    widget.onChangeCancel?.call();
  }

  @override
  Widget build(BuildContext context) {
    final fraction = widget.max > 0
        ? (widget.value / widget.max).clamp(0.0, 1.0).toDouble()
        : 0.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        // 外层 Listener 在指针路由层捕获 PointerCancelEvent：手势一旦进入拖拽态后，
        // 框架会把后续的 PointerCancel 当作 onHorizontalDragEnd 分发，若无标记会把取消误当松手 seek。
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (_) => _cancelled = false,
          onPointerCancel: (_) => _handleCancel(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) {
              final v = _resolveValue(details.localPosition.dx, width);
              _activeDragValue = null;
              widget.onChanged?.call(v);
              widget.onChangeEnd?.call(v);
            },
            onHorizontalDragStart: (details) {
              _cancelled = false;
              _updateDrag(details.localPosition.dx, width);
            },
            onHorizontalDragUpdate: (details) {
              _updateDrag(details.localPosition.dx, width);
            },
            onHorizontalDragEnd: (_) {
              if (_cancelled) {
                _activeDragValue = null;
                return;
              }
              final v = _activeDragValue ?? widget.value;
              _activeDragValue = null;
              widget.onChangeEnd?.call(v);
            },
            onHorizontalDragCancel: _handleCancel,
            child: SizedBox(
              height: widget.height,
              width: width,
              child: CustomPaint(
                painter: _WaveSeekPainter(
                  fraction: fraction,
                  waveColor: AppTokens.emerald,
                  remainingColor: AppTokens.waveInactive,
                  headColor: AppTokens.vinylBlack,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _WaveSeekPainter extends CustomPainter {
  const _WaveSeekPainter({
    required this.fraction,
    required this.waveColor,
    required this.remainingColor,
    required this.headColor,
  });

  final double fraction;
  final Color waveColor;
  final Color remainingColor;
  final Color headColor;

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height * 0.40;
    final progressX = size.width * fraction;

    final playedPaint = Paint()
      ..color = waveColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;

    final restPaint = Paint()
      ..color = remainingColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;

    final waveCount = math.max(26, (size.width / 9).floor());
    final stepX = size.width / waveCount;

    for (int i = 0; i <= waveCount; i++) {
      final x = i * stepX;
      final played = x <= progressX;
      final baseAmp = played ? 15.0 : 6.5;
      // 平滑过渡振幅，避免分界点突变
      final envelope = math.exp(-math.pow((x - progressX) / 48.0, 2));
      final amplitude =
          (baseAmp * 0.65 + baseAmp * 0.35 * envelope) *
          (0.72 + 0.28 * math.sin(i * 1.7).abs());
      final top = centerY - amplitude;
      final bottom = centerY + amplitude;
      canvas.drawLine(
        Offset(x, top),
        Offset(x, bottom),
        played ? playedPaint : restPaint,
      );
    }

    // 播放头：黑胶小圆盘（白描边 + 深墨黑胶芯）
    final headPaint = Paint()..color = headColor;
    canvas.drawCircle(Offset(progressX, centerY), 10, headPaint);
    canvas.drawCircle(
      Offset(progressX, centerY),
      6.5,
      Paint()..color = AppTokens.emeraldSoft,
    );
    canvas.drawCircle(Offset(progressX, centerY), 3.0, headPaint);
  }

  @override
  bool shouldRepaint(covariant _WaveSeekPainter oldDelegate) {
    return oldDelegate.fraction != fraction ||
        oldDelegate.waveColor != waveColor ||
        oldDelegate.remainingColor != remainingColor ||
        oldDelegate.headColor != headColor;
  }
}
