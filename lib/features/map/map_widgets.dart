import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import 'directions.dart';

/// A dark panel floating over the map.
class MapPanel extends StatelessWidget {
  const MapPanel({super.key, required this.child, this.padding});
  final Widget child;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xF2121212),
    shape: RoundedRectangleBorder(
      borderRadius: AppSpacing.brXl,
      side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: padding ?? const EdgeInsets.all(AppSpacing.lg),
      child: child,
    ),
  );
}

class MapRoundButton extends StatelessWidget {
  const MapRoundButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.busy = false,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: busy ? null : onPressed,
    style: IconButton.styleFrom(
      fixedSize: const Size.square(52),
      backgroundColor: const Color(0xF2121212),
      disabledBackgroundColor: const Color(0xF2121212),
      foregroundColor: AppColors.textHigh,
      side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
    ),
    icon: busy
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(icon),
  );
}

/// The rider: a glowing arrow, or a dot while the direction is unknown.
class RiderMarker extends StatelessWidget {
  const RiderMarker({super.key, required this.heading});
  final double? heading;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: (heading ?? 0) * math.pi / 180,
    child: CustomPaint(painter: _RiderPainter(arrow: heading != null)),
  );
}

class _RiderPainter extends CustomPainter {
  _RiderPainter({required this.arrow});
  final bool arrow;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(
      c,
      r * 0.75,
      Paint()
        ..color = const Color(0x59FFFFFF)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.3),
    );
    final shape = arrow
        ? (Path()
            ..moveTo(c.dx, c.dy - r * 0.68)
            ..lineTo(c.dx + r * 0.5, c.dy + r * 0.52)
            ..lineTo(c.dx, c.dy + r * 0.26)
            ..lineTo(c.dx - r * 0.5, c.dy + r * 0.52)
            ..close())
        : (Path()..addOval(Rect.fromCircle(center: c, radius: r * 0.34)));
    canvas.drawPath(shape, Paint()..color = Colors.white);
    canvas.drawPath(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = r * 0.12
        ..color = Colors.black,
    );
  }

  @override
  bool shouldRepaint(_RiderPainter old) => old.arrow != arrow;
}

/// A round pin for the destination or the parked bike.
class MapPin extends StatelessWidget {
  const MapPin({super.key, required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white,
      boxShadow: [BoxShadow(color: Color(0x80FFFFFF), blurRadius: 16)],
    ),
    child: Icon(icon, size: 22, color: Colors.black),
  );
}

/// Speed from GPS in a small version of the console's arc.
class MapSpeed extends StatelessWidget {
  const MapSpeed({super.key, required this.kmh});

  /// Null without a GPS signal.
  final double? kmh;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 92,
    child: CustomPaint(
      painter: _SpeedPainter((kmh ?? 0) / 140),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            kmh == null ? '–' : '${kmh!.round()}',
            style: AppTypography.figure(AppColors.textHigh, size: 32),
          ),
          const SizedBox(height: 2),
          Text(
            'km/h',
            style: AppTypography.readout(AppColors.textMid, size: 12),
          ),
        ],
      ),
    ),
  );
}

class _SpeedPainter extends CustomPainter {
  _SpeedPainter(this.value);
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(c, r, Paint()..color = const Color(0xF2121212));
    final rect = Rect.fromCircle(center: c, radius: r - 7);
    const start = 150 * math.pi / 180, sweep = 240 * math.pi / 180;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5
      ..color = const Color(0xFF2C2C2C);
    canvas.drawArc(rect, start, sweep, false, p);
    final v = value.clamp(0.0, 1.0);
    if (v > 0.01) {
      canvas.drawArc(rect, start, sweep * v, false, p..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_SpeedPainter old) => old.value != value;
}

/// The next turn, large enough to read at a glance.
class TurnBanner extends StatelessWidget {
  const TurnBanner({super.key, required this.step, required this.meters});
  final RouteStep step;
  final double meters;

  @override
  Widget build(BuildContext context) => MapPanel(
    child: Row(
      children: [
        Icon(step.icon, size: 56, color: AppColors.textHigh),
        const SizedBox(width: AppSpacing.lg),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                distanceText(meters),
                style: AppTypography.figure(AppColors.textHigh, size: 34),
              ),
              const SizedBox(height: 6),
              Text(
                step.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Time, distance and arrival for a route.
class TripFigures extends StatelessWidget {
  const TripFigures({
    super.key,
    required this.seconds,
    required this.meters,
    this.cost,
  });
  final double seconds;
  final double meters;

  /// Petrol for the trip, when it should be shown.
  final String? cost;

  @override
  Widget build(BuildContext context) {
    final at = TimeOfDay.fromDateTime(
      DateTime.now().add(Duration(seconds: seconds.round())),
    );
    Widget item(String value, String name) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: AppTypography.figure(AppColors.textHigh, size: 24),
            ),
          ),
          const SizedBox(height: 4),
          Text(name, style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
    return Row(
      children: [
        item(durationText(seconds), 'Time'),
        const SizedBox(width: 12),
        item(distanceText(meters), 'Distance'),
        const SizedBox(width: 12),
        item(at.format(context), 'Arrival'),
        if (cost != null) ...[const SizedBox(width: 12), item(cost!, 'Petrol')],
      ],
    );
  }
}
