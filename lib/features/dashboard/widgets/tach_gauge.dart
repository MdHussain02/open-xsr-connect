import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';

/// Tachometer-style gauge (×1000 RPM, 0–13) with numbered scale, redline zone
/// and a short sweeping needle; speed + gear in the centre, and a VVA
/// (Variable Valve Actuation) indicator that lights from [vvaRpm].
///
/// Geometry is proportional to the ring radius `r` and was measured from the
/// reference mockup: the scale sweeps 225° (0 at 157.5°, 10 at 22.5°), the
/// ring is open at the bottom, and the centre stack sits at fixed fractions
/// of `r` so it scales identically on every screen width.
class TachGauge extends StatelessWidget {
  const TachGauge({
    super.key,
    required this.rpm,
    required this.speedKmh,
    required this.gearLabel,
    this.maxRpmThousands = 13,
    this.redlineThousands = 11,
    this.vvaRpm = 7000,
    this.unit = 'km/h',
  });

  final int rpm;
  final double speedKmh;
  final String gearLabel;
  final int maxRpmThousands;
  final int redlineThousands;

  /// RPM at which the VVA indicator lights (the high-lift cam engages).
  final int vvaRpm;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final target = (rpm / (maxRpmThousands * 1000)).clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final r = w / 2 - 4;
        final h = r * 1.70 + 8;
        final center = Offset(w / 2, r + 4);

        Widget at(double dy, Widget child) => Positioned(
          left: 0,
          right: 0,
          top: center.dy + dy * r,
          child: FractionalTranslation(
            translation: const Offset(0, -0.5),
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: 1,
              child: child,
            ),
          ),
        );

        return SizedBox(
          width: w,
          height: h,
          child: TweenAnimationBuilder<double>(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            tween: Tween(begin: 0, end: target),
            builder: (context, value, _) {
              return CustomPaint(
                painter: _TachPainter(
                  value: value,
                  center: center,
                  radius: r,
                  maxThousands: maxRpmThousands,
                  redlineThousands: redlineThousands,
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    at(
                      -0.54,
                      Text(
                        '×1000 RPM',
                        style:
                            AppTypography.readout(
                              AppColors.textMid,
                              size: r * 0.095,
                            ).copyWith(
                              fontStyle: FontStyle.italic,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0.5,
                            ),
                      ),
                    ),
                    // Speed: shrinks to stay clear of the scale numerals
                    // at three digits.
                    at(
                      -0.12,
                      SizedBox(
                        width: r * 1.04,
                        height: r * 0.62,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            speedKmh.round().toString(),
                            style:
                                AppTypography.readout(
                                  AppColors.textHigh,
                                  size: r * 0.62,
                                ).copyWith(
                                  fontStyle: FontStyle.italic,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ),
                      ),
                    ),
                    at(
                      0.18,
                      Text(
                        unit,
                        style: AppTypography.readout(
                          AppColors.textMid,
                          size: r * 0.12,
                        ).copyWith(fontWeight: FontWeight.w500),
                      ),
                    ),
                    at(
                      0.29,
                      Container(
                        width: r * 0.95,
                        height: 1,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Color(0x00FFFFFF),
                              Color(0x55FFFFFF),
                              Color(0x00FFFFFF),
                            ],
                          ),
                        ),
                      ),
                    ),
                    at(0.44, _GearBox(label: gearLabel, r: r)),
                    // VVA lamp, right of the gear box (clear of the scale).
                    Positioned(
                      left: center.dx + r * 0.27,
                      top: center.dy + r * 0.44,
                      child: FractionalTranslation(
                        translation: const Offset(0, -0.5),
                        child: VvaLamp(on: rpm >= vvaRpm, width: r * 0.36),
                      ),
                    ),
                    at(
                      0.61,
                      Text(
                        'GEAR',
                        style:
                            AppTypography.readout(
                              AppColors.textMid,
                              size: r * 0.085,
                            ).copyWith(
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1,
                            ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

/// The VVA indicator: the traced lettering, faint when off, bright white
/// with a soft glow when on.
/// The VVA indicator lamp (lit from 7,000 rpm), shared by both dashboards.
class VvaLamp extends StatelessWidget {
  const VvaLamp({super.key, required this.on, required this.width});
  final bool on;
  final double width;

  static const _asset = 'assets/icons/vva.svg';

  Widget _mark(Color color) => SvgPicture.asset(
    _asset,
    width: width,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: on ? 'VVA active' : 'VVA inactive',
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: on ? 1 : 0),
        duration: Duration(milliseconds: on ? 90 : 260),
        curve: Curves.easeOut,
        builder: (context, t, _) => Stack(
          clipBehavior: Clip.none,
          children: [
            // Glow.
            if (t > 0)
              Opacity(
                opacity: t * 0.85,
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: width * 0.06,
                    sigmaY: width * 0.06,
                  ),
                  child: _mark(Colors.white),
                ),
              ),
            _mark(Color.lerp(const Color(0x26FFFFFF), Colors.white, t)!),
          ],
        ),
      ),
    );
  }
}

class _GearBox extends StatelessWidget {
  const _GearBox({required this.label, required this.r});
  final String label;
  final double r;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: r * 0.30,
      height: r * 0.19,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(r * 0.03),
        border: Border.all(color: const Color(0xFF8A8A8A), width: 1.5),
      ),
      child: Text(
        label,
        style: AppTypography.readout(
          AppColors.textHigh,
          size: r * 0.15,
        ).copyWith(fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _TachPainter extends CustomPainter {
  _TachPainter({
    required this.value,
    required this.center,
    required this.radius,
    required this.maxThousands,
    required this.redlineThousands,
  });

  final double value; // 0..1
  final Offset center;
  final double radius;
  final int maxThousands;
  final int redlineThousands;

  // Measured from the mockup: 0 at 157.5°, max at 22.5° (through the top).
  static const double _start = math.pi * 7 / 8; // 157.5°
  static const double _sweep = math.pi * 5 / 4; // 225°

  Offset _p(double angle, double dist) =>
      center + Offset(math.cos(angle), math.sin(angle)) * dist;

  @override
  void paint(Canvas canvas, Size size) {
    final r = radius;

    // Thin bright outer ring, open at the bottom (extends ~10° past the scale).
    const ext = math.pi / 18;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r),
      _start - ext,
      _sweep + ext * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFD9D9D9),
    );

    // Redline band — segmented gray blocks hugging the ring.
    final redFrom = (redlineThousands - 0.4) / maxThousands;
    final redPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.075
      ..strokeCap = StrokeCap.butt
      ..color = value >= redFrom
          ? const Color(0xFFFF3B22)
          : const Color(0xFF8E2418);
    final redRect = Rect.fromCircle(center: center, radius: r * 0.93);
    const segs = 10;
    for (var i = 0; i < segs; i++) {
      final f0 = redFrom + (1 - redFrom) * (i / segs);
      final f1 = redFrom + (1 - redFrom) * ((i + 0.62) / segs);
      canvas.drawArc(
        redRect,
        _start + _sweep * f0,
        _sweep * (f1 - f0),
        false,
        redPaint,
      );
    }

    // Ticks (major at integers, minor at halves) + numeric labels.
    final majorTick = Paint()
      ..color = AppColors.textHigh
      ..strokeWidth = math.max(3.0, r * 0.018)
      ..strokeCap = StrokeCap.round;
    final minorTick = Paint()
      ..color = const Color(0xFF8A8A8A)
      ..strokeWidth = math.max(1.5, r * 0.008)
      ..strokeCap = StrokeCap.round;

    final steps = maxThousands * 2;
    for (var i = 0; i <= steps; i++) {
      final a = _start + _sweep * (i / steps);
      final isMajor = i.isEven;
      canvas.drawLine(
        _p(a, r * (isMajor ? 0.885 : 0.925)),
        _p(a, r * 0.965),
        isMajor ? majorTick : minorTick,
      );

      if (isMajor) {
        final n = i ~/ 2;
        final tp = TextPainter(
          text: TextSpan(
            text: '$n',
            style: AppTypography.readout(AppColors.textHigh, size: r * 0.135)
                .copyWith(
                  fontStyle: FontStyle.italic,
                  fontWeight: FontWeight.w600,
                ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, _p(a, r * 0.76) - Offset(tp.width / 2, tp.height / 2));
      }
    }

    // Needle — short white pointer just inside the ring. With the engine off
    // it rests on a stop pin ~10° below "0" (as in the mockup); from ~500 rpm
    // up it tracks the scale exactly.
    final settle = (value * 20).clamp(0.0, 1.0);
    final a = _start + _sweep * value - ext * (1 - settle);

    // Lit trail just inside the ring, from 0 up to the needle.
    if (value > 0.002) {
      final trailRect = Rect.fromCircle(center: center, radius: r * 0.985);
      canvas.drawArc(
        trailRect,
        _start,
        _sweep * value,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.03
          ..strokeCap = StrokeCap.butt
          // Rotated so the gradient runs 0 → max along the scale.
          ..shader = SweepGradient(
            endAngle: _sweep,
            colors: const [
              Color(0x55FFFFFF),
              Color(0xDDFFFFFF),
              Color(0xFFFF3B22),
            ],
            stops: [0, redFrom * 0.95, 1],
            transform: const GradientRotation(_start),
          ).createShader(trailRect),
      );
    }

    // Needle: rides the tick band, outside the numerals, so it never
    // covers a number.
    final inRed = value >= redFrom;
    final needleColor = inRed ? const Color(0xFFFF3B22) : AppColors.textHigh;
    canvas.drawLine(
      _p(a, r * 0.86),
      _p(a, r * 1.02),
      Paint()
        ..color = needleColor.withValues(alpha: 0.5)
        ..strokeWidth = math.max(6.0, r * 0.04)
        ..strokeCap = StrokeCap.round
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.02),
    );
    canvas.drawLine(
      _p(a, r * 0.86),
      _p(a, r * 1.02),
      Paint()
        ..color = needleColor
        ..strokeWidth = math.max(4.0, r * 0.028)
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_TachPainter old) =>
      old.value != value ||
      old.center != center ||
      old.radius != radius ||
      old.maxThousands != maxThousands ||
      old.redlineThousands != redlineThousands;
}
