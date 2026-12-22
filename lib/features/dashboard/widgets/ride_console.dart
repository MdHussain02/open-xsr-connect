import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../ble/telemetry.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import 'ignition.dart';
import 'vva_lamp.dart';

const _silver = Color(0xFFC4C9CE);
const _steel = Color(0xFF4B5055);
const _red = Color(0xFFFF453A);

// The rev arc opens downwards; angles run clockwise from 3 o'clock.
const _arcStart = 150 * math.pi / 180;
const _arcSweep = 240 * math.pi / 180;
const _redFrom = RideConsole.redlineRpm / RideConsole.maxRpm;

/// The dashboard's main display: a big speed inside an open, glowing rev arc.
/// Without a bike, the space below the speed offers to connect one.
class RideConsole extends StatelessWidget {
  const RideConsole({
    super.key,
    required this.tele,
    required this.status,
    this.onConnect,
    this.intro = kAlwaysCompleteAnimation,
  });
  final VehicleTelemetry tele;
  final LinkStatus status;
  final VoidCallback? onConnect;

  /// The opening, from [Ignition]; complete when there is none.
  final Animation<double> intro;

  static const maxRpm = 13000;
  static const redlineRpm = 11000;
  static const vvaRpm = 7000;

  @override
  Widget build(BuildContext context) {
    final speed = tele.speedKmh.round();
    return AspectRatio(
      aspectRatio: 1 / 0.86,
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          final r = w * 0.455;
          final cy = w * 0.485;

          Widget at(double y, Widget child) => Positioned(
            left: 0,
            right: 0,
            top: cy + y * r,
            child: FractionalTranslation(
              translation: const Offset(0, -0.5),
              child: Center(child: child),
            ),
          );

          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: tele.rpm / maxRpm),
                    duration: const Duration(milliseconds: 120),
                    builder: (context, rpm, _) => AnimatedBuilder(
                      animation: intro,
                      builder: (context, _) {
                        // The revs run up to the top, then settle on the
                        // real value.
                        final up = introPart(
                          intro,
                          700,
                          1500,
                          Curves.easeInOutCubic,
                        );
                        final down = introPart(
                          intro,
                          1500,
                          2100,
                          Curves.easeInOutCubic,
                        );
                        return CustomPaint(
                          painter: _RevArcPainter(
                            value: up < 1 ? up : 1 + (rpm - 1) * down,
                            track: introPart(
                              intro,
                              150,
                              800,
                              Curves.easeOutCubic,
                            ),
                            passed: up,
                            shiftCue: down == 1,
                            radius: r,
                            centerY: cy,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              at(
                -0.46,
                Arrive(
                  intro: intro,
                  atMs: 1350,
                  child: VvaLamp(on: tele.rpm >= vvaRpm, width: r * 0.32),
                ),
              ),
              at(
                -0.02,
                Arrive(
                  intro: intro,
                  atMs: 900,
                  forMs: 600,
                  scale: 0.5,
                  child: Semantics(
                    label: 'Speed $speed kilometres per hour',
                    excludeSemantics: true,
                    child: SizedBox(
                      width: r * 1.25,
                      height: r * 0.7,
                      child: FittedBox(
                        child: Text(
                          '$speed',
                          // Three digits' width at most, one digit's height.
                          style: AppTypography.figure(
                            AppColors.textHigh,
                            size: r * 0.7,
                          ).copyWith(height: 1),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              at(
                0.36,
                Arrive(
                  intro: intro,
                  atMs: 1300,
                  child: Text(
                    'km/h',
                    style: AppTypography.readout(AppColors.textMid, size: 17),
                  ),
                ),
              ),
              at(
                0.66,
                Arrive(
                  intro: intro,
                  atMs: 1550,
                  from: const Offset(0, 24),
                  child: _bottom(),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _bottom() {
    if (status.isConnected) {
      final gear = tele.gear;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (gear != null) ...[
            _Figure(value: tele.gearLabel, unit: 'gear'),
            const SizedBox(width: 28),
          ],
          _Figure(value: '${tele.rpm}', unit: 'rpm'),
        ],
      );
    }
    if (status.isBusy) {
      return Text(
        status == LinkStatus.scanning
            ? 'Looking for your bike…'
            : 'Connecting…',
        style: const TextStyle(color: AppColors.textMid, fontSize: 16),
      );
    }
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        shape: const StadiumBorder(),
      ),
      onPressed: onConnect,
      icon: const Icon(Icons.link_rounded),
      label: const Text('Connect bike'),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.unit});
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      Text(value, style: AppTypography.figure(AppColors.textHigh, size: 28)),
      const SizedBox(width: 6),
      Text(unit, style: AppTypography.readout(AppColors.textMid, size: 14)),
    ],
  );
}

class _RevArcPainter extends CustomPainter {
  // The numerals use a web font: paint again once it has loaded.
  _RevArcPainter({
    required this.value,
    required this.track,
    required this.passed,
    required this.shiftCue,
    required this.radius,
    required this.centerY,
  }) : super(repaint: PaintingBinding.instance.systemFonts);

  final double value; // 0..1 of the scale
  final double track; // how much of the empty arc is drawn
  final double passed; // how far the opening sweep got, lighting the numbers
  final bool shiftCue; // off during the opening sweep
  final double radius;
  final double centerY;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, centerY);
    final rect = Rect.fromCircle(center: c, radius: radius);
    final width = radius * 0.095;
    final v = value.clamp(0.0, 1.0);

    Paint stroke(Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width
      ..color = color;

    // Track, with the red zone marked at its end.
    if (track > 0) {
      canvas.drawArc(
        rect,
        _arcStart,
        _arcSweep * track,
        false,
        stroke(const Color(0xFF1E1E1E)),
      );
    }
    if (track > _redFrom) {
      canvas.drawArc(
        rect,
        _arcStart + _arcSweep * _redFrom,
        _arcSweep * (track - _redFrom),
        false,
        stroke(const Color(0xFF5A1F1D)),
      );
    }

    if (v > 0.004) {
      // Past the redline the whole arc turns red: a shift cue you can't miss.
      final red = shiftCue && v >= _redFrom;
      final shader = SweepGradient(
        transform: const GradientRotation(_arcStart - 0.45),
        colors: red
            ? const [Color(0xFF7A1D18), _red, _red]
            : const [_steel, _silver, Colors.white],
        stops: const [0.05, 0.46, 0.74],
      ).createShader(rect);
      canvas.drawArc(
        rect,
        _arcStart,
        _arcSweep * v,
        false,
        stroke(Colors.white)
          ..shader = shader
          ..strokeWidth = width * 1.5
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, width * 0.7),
      );
      canvas.drawArc(
        rect,
        _arcStart,
        _arcSweep * v,
        false,
        stroke(Colors.white)..shader = shader,
      );
    }

    // Rev numbers, in thousands, upright so they read at a glance.
    for (var n = 0; n <= 12; n += 2) {
      // During the opening each number lights up as the sweep passes it,
      // then cools down to its normal color.
      final since = passed >= 1 ? 1.0 : (passed - n / 13) * 5;
      if (since <= 0) continue;
      final color = n * 1000 >= RideConsole.redlineRpm
          ? _red
          : AppColors.textMid;
      final a = _arcStart + _arcSweep * n / 13;
      final tp = TextPainter(
        text: TextSpan(
          text: '$n',
          style: AppTypography.readout(
            Color.lerp(Colors.white, color, since.clamp(0, 1))!,
            size: radius * 0.095,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        c +
            Offset(math.cos(a), math.sin(a)) * radius * 0.83 -
            Offset(tp.width / 2, tp.height / 2),
      );
    }
  }

  @override
  bool shouldRepaint(_RevArcPainter old) =>
      old.value != value ||
      old.track != track ||
      old.passed != passed ||
      old.shiftCue != shiftCue ||
      old.radius != radius ||
      old.centerY != centerY;
}
