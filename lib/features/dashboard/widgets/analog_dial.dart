import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_typography.dart';

/// A car-cluster style analog dial: chrome bezel, dark face, major/minor
/// ticks with numerals, an optional red zone, and a tapered glowing needle.
///
/// [value] is in dial units (e.g. ×1000 rpm or km/h). The needle eases to it
/// so jumpy telemetry still sweeps smoothly.
class AnalogDial extends StatelessWidget {
  const AnalogDial({
    super.key,
    required this.value,
    required this.max,
    required this.majorStep,
    this.minorPerMajor = 5,
    this.redFrom,
    this.label = '',
    this.unit = '',
    this.readout,
    this.center,
    this.labelEvery = 1,
  });

  final double value;
  final double max;

  /// Units between numbered ticks.
  final double majorStep;
  final int minorPerMajor;

  /// Red zone start (dial units), or null.
  final double? redFrom;

  /// Small caption on the face (e.g. "×1000 r/min").
  final String label;
  final String unit;

  /// Digital readout under the hub, if any.
  final String? readout;

  /// Extra widget on the lower face (e.g. the VVA lamp).
  final Widget? center;

  /// Number every n-th major tick (for dense scales).
  final int labelEvery;

  /// The sweep: 250° clockwise starting at the lower left.
  static const double startAngle = math.pi * 0.75 - 0.087; // ≈130°
  static const double sweep = math.pi * 1.5 + 0.174; // ≈280°

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, c) {
          final size = c.biggest.shortestSide;
          final r = size / 2;
          return TweenAnimationBuilder<double>(
            tween: Tween(end: value.clamp(0, max).toDouble()),
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            builder: (context, v, _) => Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: Size.square(size),
                  painter: _FacePainter(
                    max: max,
                    majorStep: majorStep,
                    minorPerMajor: minorPerMajor,
                    redFrom: redFrom,
                    labelEvery: labelEvery,
                    numeralStyle:
                        AppTypography.readout(
                          Colors.white,
                          size: r * 0.13,
                        ).copyWith(
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                // Caption above the hub.
                Positioned(
                  top: r * 0.50,
                  child: Text(
                    label,
                    style: AppTypography.readout(
                      const Color(0xFF9A9A9A),
                      size: r * 0.075,
                    ).copyWith(letterSpacing: 1.2, fontWeight: FontWeight.w600),
                  ),
                ),
                // Digital readout + extra widget below the hub.
                Positioned(
                  top: r * 1.28,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (readout != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              readout!,
                              style:
                                  AppTypography.readout(
                                    Colors.white,
                                    size: r * 0.20,
                                  ).copyWith(
                                    fontStyle: FontStyle.italic,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                            if (unit.isNotEmpty) ...[
                              SizedBox(width: r * 0.03),
                              Text(
                                unit,
                                style: AppTypography.readout(
                                  const Color(0xFFB0B0B0),
                                  size: r * 0.08,
                                ),
                              ),
                            ],
                          ],
                        ),
                      if (center != null) ...[
                        SizedBox(height: r * 0.04),
                        center!,
                      ],
                    ],
                  ),
                ),
                CustomPaint(
                  size: Size.square(size),
                  painter: _NeedlePainter(fraction: v / max),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _FacePainter extends CustomPainter {
  _FacePainter({
    required this.max,
    required this.majorStep,
    required this.minorPerMajor,
    required this.redFrom,
    required this.labelEvery,
    required this.numeralStyle,
  });

  final double max;
  final double majorStep;
  final int minorPerMajor;
  final double? redFrom;
  final int labelEvery;
  final TextStyle numeralStyle;

  static const red = Color(0xFFE0301E);

  double _angle(double v) =>
      AnalogDial.startAngle + AnalogDial.sweep * (v / max);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;

    // Chrome bezel: a sweep gradient fakes the light catching a metal ring.
    final bezel = Paint()
      ..shader = const SweepGradient(
        colors: [
          Color(0xFF5A5A5A),
          Color(0xFFE6E6E6),
          Color(0xFF3A3A3A),
          Color(0xFFBDBDBD),
          Color(0xFF2E2E2E),
          Color(0xFFD9D9D9),
          Color(0xFF5A5A5A),
        ],
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r, bezel);
    canvas.drawCircle(c, r * 0.955, Paint()..color = const Color(0xFF050505));

    // Face: deep, slightly lit from the top.
    final face = Paint()
      ..shader = const RadialGradient(
        center: Alignment(0, -0.35),
        radius: 1.0,
        colors: [Color(0xFF1E1F22), Color(0xFF0B0B0C), Color(0xFF030303)],
        stops: [0, 0.65, 1],
      ).createShader(Rect.fromCircle(center: c, radius: r * 0.94));
    canvas.drawCircle(c, r * 0.94, face);

    // Thin inner ring.
    canvas.drawCircle(
      c,
      r * 0.90,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.006
        ..color = const Color(0x33FFFFFF),
    );

    // Red zone band.
    if (redFrom != null && redFrom! < max) {
      final band = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.06
        ..strokeCap = StrokeCap.butt
        ..color = red.withValues(alpha: 0.9);
      final a0 = _angle(redFrom!);
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r * 0.835),
        a0,
        _angle(max) - a0,
        false,
        band,
      );
    }

    // Ticks.
    final majors = (max / majorStep).round();
    final minorStep = majorStep / minorPerMajor;
    final total = (max / minorStep).round();
    for (var i = 0; i <= total; i++) {
      final v = i * minorStep;
      final major = i % minorPerMajor == 0;
      final mid =
          !major && minorPerMajor.isEven && i % (minorPerMajor ~/ 2) == 0;
      final a = _angle(v);
      final dir = Offset(math.cos(a), math.sin(a));
      final outer = r * 0.89;
      final inner = r * (major ? 0.76 : (mid ? 0.81 : 0.84));
      final inRed = redFrom != null && v >= redFrom! - 1e-6;
      canvas.drawLine(
        c + dir * inner,
        c + dir * outer,
        Paint()
          ..strokeWidth = r * (major ? 0.022 : 0.009)
          ..strokeCap = StrokeCap.round
          ..color = inRed
              ? red
              : (major ? Colors.white : const Color(0xFFA8A8A8)),
      );
    }

    // Numerals.
    for (var m = 0; m <= majors; m++) {
      if (m % labelEvery != 0) continue;
      final v = m * majorStep;
      final a = _angle(v);
      final p = c + Offset(math.cos(a), math.sin(a)) * r * 0.62;
      final inRed = redFrom != null && v >= redFrom! - 1e-6;
      final tp = TextPainter(
        text: TextSpan(
          text: _fmt(v),
          style: numeralStyle.copyWith(color: inRed ? red : Colors.white),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
    }
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

  @override
  bool shouldRepaint(_FacePainter old) =>
      old.max != max ||
      old.redFrom != redFrom ||
      old.majorStep != majorStep ||
      old.numeralStyle != numeralStyle;
}

class _NeedlePainter extends CustomPainter {
  _NeedlePainter({required this.fraction});
  final double fraction;

  static const needleColor = Color(0xFFFF4A2E);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final a = AnalogDial.startAngle + AnalogDial.sweep * fraction.clamp(0, 1);

    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(a);

    // Tapered blade from a short tail through the hub to the tip.
    final tip = r * 0.86;
    final tail = -r * 0.16;
    final blade = Path()
      ..moveTo(tail, -r * 0.022)
      ..lineTo(tip, -r * 0.006)
      ..lineTo(tip, r * 0.006)
      ..lineTo(tail, r * 0.022)
      ..close();

    // Glow.
    canvas.drawPath(
      blade,
      Paint()
        ..color = needleColor.withValues(alpha: 0.55)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.03),
    );
    canvas.drawPath(
      blade,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF8A1A0C), needleColor, Color(0xFFFFB199)],
          stops: [0, 0.55, 1],
        ).createShader(Rect.fromLTRB(tail, -r * 0.03, tip, r * 0.03)),
    );
    canvas.restore();

    // Hub cap.
    canvas.drawCircle(
      c,
      r * 0.075,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.4),
          colors: [Color(0xFF6A6A6A), Color(0xFF141414)],
        ).createShader(Rect.fromCircle(center: c, radius: r * 0.075)),
    );
    canvas.drawCircle(
      c,
      r * 0.075,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.008
        ..color = const Color(0x55FFFFFF),
    );
  }

  @override
  bool shouldRepaint(_NeedlePainter old) => old.fraction != fraction;
}
