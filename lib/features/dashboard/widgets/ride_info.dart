import 'package:flutter/material.dart';

import '../../../ble/telemetry.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import 'ignition.dart';

/// One reading: its icon, name, value (null when unknown) and unit.
typedef Reading = (IconData, String, String?, String);

/// The bike's readings besides speed and revs. Fuel and battery only appear
/// once known: the bike doesn't report its fuel level, so [fuelLeftL] is the
/// estimate since the last fill-up. [t] is null while no bike is connected.
List<Reading> readingsOf(VehicleTelemetry? t, {double? fuelLeftL}) {
  final fuel = t?.fuelPercent;
  final volts = t?.batteryVolts;
  return [
    (Icons.route_rounded, 'Trip', t?.tripKm.toStringAsFixed(1), 'km'),
    (
      Icons.two_wheeler_rounded,
      'Odometer',
      t?.odometerKm.round().toString(),
      'km',
    ),
    (
      Icons.thermostat_rounded,
      'Engine coolant',
      t?.coolantTempC.round().toString(),
      '°C',
    ),
    (Icons.air_rounded, 'Intake air', t?.ambientTempC.round().toString(), '°C'),
    if (fuel != null)
      (Icons.local_gas_station_rounded, 'Fuel', '${fuel.round()}', '%')
    else if (fuelLeftL != null)
      (
        Icons.local_gas_station_rounded,
        'Fuel left, about',
        fuelLeftL.toStringAsFixed(1),
        'L',
      ),
    if (volts != null)
      (
        Icons.battery_charging_full_rounded,
        'Battery',
        volts.toStringAsFixed(1),
        'V',
      ),
  ];
}

/// The readings in one panel, two per row.
class RideInfo extends StatelessWidget {
  const RideInfo({
    super.key,
    required this.tele,
    this.fuelLeftL,
    this.intro = kAlwaysCompleteAnimation,
  });
  final VehicleTelemetry? tele;
  final double? fuelLeftL;
  final Animation<double> intro;

  @override
  Widget build(BuildContext context) {
    final items = readingsOf(tele, fuelLeftL: fuelLeftL);
    return Arrive(
      intro: intro,
      atMs: 1600,
      from: const Offset(0, 40),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppSpacing.brXl,
        ),
        child: Column(
          children: [
            for (var i = 0; i < items.length; i += 2) ...[
              if (i > 0) const Divider(height: 1, indent: 20, endIndent: 20),
              Row(
                children: [
                  for (final (k, item) in items.skip(i).take(2).indexed)
                    Expanded(
                      child: Arrive(
                        intro: intro,
                        atMs: readingAtMs(i + k),
                        from: const Offset(0, 18),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
                          child: ReadingView(item),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// When the nth reading arrives in the opening.
int readingAtMs(int n) => 1700 + n.clamp(0, 5) * 90;

class ReadingView extends StatelessWidget {
  const ReadingView(this.reading, {super.key});
  final Reading reading;

  @override
  Widget build(BuildContext context) {
    final (icon, name, value, unit) = reading;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: AppColors.textMid),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                name,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: AppColors.textMid),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value ?? '–',
                style: AppTypography.figure(
                  value == null ? AppColors.textLow : AppColors.textHigh,
                  size: 28,
                ),
              ),
              if (value != null) ...[
                const SizedBox(width: 6),
                Text(
                  unit,
                  style: AppTypography.readout(AppColors.textMid, size: 14),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
