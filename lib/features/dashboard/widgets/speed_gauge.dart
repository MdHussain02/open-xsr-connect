import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';

/// A circular speedometer with a sweeping arc and a large tabular readout.
class SpeedGauge extends StatelessWidget {
  const SpeedGauge({
    super.key,
    required this.speedKmh,
    required this.gearLabel,
    this.maxKmh = 180,
    this.unit = 'km/h',
  });

  final double speedKmh;
  final String gearLabel;
  final double maxKmh;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final t = (speedKmh / maxKmh).clamp(0.0, 1.0);
    return AspectRatio(
      aspectRatio: 1,
      child: TweenAnimationBuilder<double>(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
        tween: Tween(begin: 0, end: t),
        builder: (context, value, _) {
          return CustomPaint(
            painter: _GaugePainter(value),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.accentGlow,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      gearLabel,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(color: AppColors.accent),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    speedKmh.round().toString(),
                    style: AppTypography.readout(AppColors.textHigh, size: 76),
                  ),
                  Text(unit, style: Theme.of(context).textTheme.labelMedium),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(this.t);
  final double t; // 0..1

  // Arc spans 270°, starting bottom-left.
  static const double _start = math.pi * 0.75;
  static const double _sweep = math.pi * 1.5;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 14;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Track.
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round
      ..color = AppColors.surfaceLine;
    canvas.drawArc(rect, _start, _sweep, false, track);

    // Tick marks.
    final tick = Paint()
      ..color = AppColors.textLow
      ..strokeWidth = 2;
    const ticks = 12;
    for (var i = 0; i <= ticks; i++) {
      final a = _start + _sweep * (i / ticks);
      final outer = center + Offset(math.cos(a), math.sin(a)) * (radius + 8);
      final inner = center + Offset(math.cos(a), math.sin(a)) * (radius + 2);
      canvas.drawLine(inner, outer, tick);
    }

    // Progress arc with gradient.
    final progress = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: _start,
        endAngle: _start + _sweep,
        colors: t > 0.82 ? AppColors.dangerGradient : AppColors.gaugeGradient,
        transform: const GradientRotation(_start),
      ).createShader(rect);
    canvas.drawArc(rect, _start, _sweep * t, false, progress);

    // Needle tip glow.
    final a = _start + _sweep * t;
    final tip = center + Offset(math.cos(a), math.sin(a)) * radius;
    canvas.drawCircle(
      tip,
      7,
      Paint()
        ..color = (t > 0.82 ? AppColors.danger : AppColors.accent)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawCircle(tip, 5, Paint()..color = AppColors.textHigh);
  }

  @override
  bool shouldRepaint(_GaugePainter old) => old.t != t;
}
