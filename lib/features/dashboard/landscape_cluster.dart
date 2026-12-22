import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../ble/telemetry.dart';
import '../../core/theme/app_typography.dart';
import '../../state/providers.dart';
import 'widgets/analog_dial.dart';
import 'widgets/tach_gauge.dart' show VvaLamp;

/// Landscape dashboard laid out like a car instrument cluster: analog
/// tachometer left, analog speedometer right, gear / VVA / vitals between.
/// On first show the needles do an "ignition" sweep to full scale and back.
class LandscapeCluster extends ConsumerStatefulWidget {
  const LandscapeCluster({super.key});

  static const double maxRpmK = 13;
  static const double redlineK = 11;
  static const double maxKmh = 160;
  static const int vvaRpm = 7000;

  @override
  ConsumerState<LandscapeCluster> createState() => _LandscapeClusterState();
}

class _LandscapeClusterState extends ConsumerState<LandscapeCluster>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  )..forward();

  late Timer _clock;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _sweep.dispose();
    _clock.cancel();
    super.dispose();
  }

  /// 0 → 1 (hold) → 0 over the sweep, eased; null once it's finished.
  double? get _sweepLevel {
    if (_sweep.isCompleted) return null;
    final t = _sweep.value;
    if (t < 0.45) return Curves.easeOutCubic.transform(t / 0.45);
    if (t < 0.55) return 1;
    return 1 - Curves.easeInOutCubic.transform((t - 0.55) / 0.45);
  }

  @override
  Widget build(BuildContext context) {
    final tele = ref.watch(telemetryProvider).value ?? VehicleTelemetry.zero;
    final connected =
        (ref.watch(linkStatusProvider).value ?? LinkStatus.disconnected)
            .isConnected;

    return SizedBox.expand(
      child: ColoredBox(
        color: Colors.black,
        child: SafeArea(
          // The dock floats over the bottom; let the dials use the full height.
          bottom: false,
          child: AnimatedBuilder(
            animation: _sweep,
            builder: (context, _) {
              final s = _sweepLevel;
              final rpmK = s != null
                  ? s * LandscapeCluster.maxRpmK
                  : tele.rpm / 1000;
              final kmh = s != null
                  ? s * LandscapeCluster.maxKmh
                  : tele.speedKmh;
              final vvaOn = s != null
                  ? s > 0.55
                  : tele.rpm >= LandscapeCluster.vvaRpm;

              return _analog(rpmK, kmh, vvaOn, tele, connected, s);
            },
          ),
        ),
      ),
    );
  }

  Widget _analog(
    double rpmK,
    double kmh,
    bool vvaOn,
    VehicleTelemetry tele,
    bool connected,
    double? s,
  ) {
    return LayoutBuilder(
      builder: (context, c) {
        // Two dials and a centre column across the width.
        final dial = math.min(c.maxHeight * 0.94, c.maxWidth * 0.37);
        final mid = math.max(140.0, c.maxWidth - dial * 2 - 24);
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox.square(
              dimension: dial,
              child: AnalogDial(
                value: rpmK,
                max: LandscapeCluster.maxRpmK,
                majorStep: 1,
                minorPerMajor: 4,
                redFrom: LandscapeCluster.redlineK,
                label: '×1000 r/min',
                center: VvaLamp(on: vvaOn, width: dial * 0.17),
              ),
            ),
            SizedBox(
              width: mid,
              height: dial,
              child: _CentreStack(
                tele: tele,
                gear: s != null ? '' : tele.gearLabel,
                now: _now,
                connected: connected,
              ),
            ),
            SizedBox.square(
              dimension: dial,
              child: AnalogDial(
                value: kmh,
                max: LandscapeCluster.maxKmh,
                majorStep: 20,
                minorPerMajor: 4,
                label: 'km/h',
                readout: kmh.round().toString(),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CentreStack extends StatelessWidget {
  const _CentreStack({
    required this.tele,
    required this.gear,
    required this.now,
    required this.connected,
  });

  final VehicleTelemetry tele;
  final String gear;
  final DateTime now;
  final bool connected;

  @override
  Widget build(BuildContext context) {
    const dim = Color(0xFF8C8C8C);
    TextStyle small(double size, [Color c = dim]) => AppTypography.readout(
      c,
      size: size,
    ).copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.6);

    return LayoutBuilder(
      builder: (context, c) {
        final h = c.maxHeight;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.bluetooth_rounded,
                  size: h * 0.05,
                  color: connected ? Colors.white : const Color(0xFF4A4A4A),
                ),
                SizedBox(width: h * 0.02),
                Text(
                  DateFormat('HH:mm').format(now),
                  style: small(h * 0.06, Colors.white),
                ),
              ],
            ),
            SizedBox(height: h * 0.04),
            Image.asset(
              'assets/brand/logo_banner.png',
              height: h * 0.08,
              filterQuality: FilterQuality.medium,
            ),
            SizedBox(height: h * 0.05),
            // Gear indicator.
            Container(
              width: h * 0.26,
              height: h * 0.26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(h * 0.04),
                border: Border.all(color: const Color(0xFF6A6A6A), width: 1.5),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF1A1A1A), Color(0xFF070707)],
                ),
              ),
              child: Text(
                gear,
                style: AppTypography.readout(
                  Colors.white,
                  size: h * 0.19,
                ).copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            SizedBox(height: h * 0.012),
            Text('GEAR', style: small(h * 0.035)),
            SizedBox(height: h * 0.05),
            _Bar(
              icon: Icons.local_gas_station_rounded,
              fraction: (tele.fuelPercent ?? 0) / 100,
              text: tele.fuelPercent == null
                  ? '–'
                  : '${tele.fuelPercent!.round()}%',
              height: h,
            ),
            SizedBox(height: h * 0.025),
            _Bar(
              icon: Icons.thermostat_rounded,
              fraction: (tele.coolantTempC / 130).clamp(0, 1),
              text: '${tele.coolantTempC.round()}°',
              height: h,
              warnFrom: 105 / 130,
            ),
            SizedBox(height: h * 0.05),
            Text(
              'TRIP ${tele.tripKm.toStringAsFixed(1)}   ODO ${NumberFormat('#,##0').format(tele.odometerKm.round())}',
              style: small(h * 0.04),
            ),
            SizedBox(height: h * 0.012),
            Text(
              '${tele.ambientTempC.round()}°C   ${tele.batteryVolts?.toStringAsFixed(1) ?? '–'} V',
              style: small(h * 0.04),
            ),
          ],
        );
      },
    );
  }
}

/// A slim fuel / temperature bar with an icon and value.
class _Bar extends StatelessWidget {
  const _Bar({
    required this.icon,
    required this.fraction,
    required this.text,
    required this.height,
    this.warnFrom,
  });

  final IconData icon;
  final double fraction;
  final String text;
  final double height;
  final double? warnFrom;

  @override
  Widget build(BuildContext context) {
    final f = fraction.clamp(0.0, 1.0);
    final hot = warnFrom != null && f >= warnFrom!;
    return Row(
      children: [
        Icon(icon, size: height * 0.05, color: Colors.white),
        SizedBox(width: height * 0.02),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: height * 0.022,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: Color(0xFF262626)),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: f,
                    child: ColoredBox(
                      color: hot ? const Color(0xFFE0301E) : Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(width: height * 0.02),
        SizedBox(
          width: height * 0.13,
          child: Text(
            text,
            textAlign: TextAlign.right,
            style: AppTypography.readout(Colors.white, size: height * 0.042),
          ),
        ),
      ],
    );
  }
}
