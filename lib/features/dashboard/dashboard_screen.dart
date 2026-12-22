import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../ble/telemetry.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/stat_tile.dart';
import '../../phone/phone_forwarder.dart';
import '../../state/providers.dart';
import '../splash/brand_mark.dart';
import 'landscape_cluster.dart';
import 'widgets/tach_gauge.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  static const double _gap = 12;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Landscape: full-screen car-style cluster.
    if (MediaQuery.orientationOf(context) == Orientation.landscape) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: LandscapeCluster(),
      );
    }

    final tele = ref.watch(telemetryProvider).value ?? VehicleTelemetry.zero;
    final recording = ref.watch(rideRecorderProvider);

    Widget row(double height, List<Widget> tiles) => SizedBox(
      height: height,
      child: Row(
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const SizedBox(width: _gap),
            Expanded(child: tiles[i]),
          ],
        ],
      ),
    );

    return Scaffold(
      drawer: const _DashDrawer(),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async => ref.invalidate(telemetryProvider),
          child: ListView(
            // Bottom: clear the floating nav bar (included in padding).
            padding: EdgeInsets.fromLTRB(
              12,
              0,
              12,
              AppSpacing.xl + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              const _DashHeader(),
              const _MeterBanner(),
              const SizedBox(height: 22),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: TachGauge(
                  rpm: tele.rpm,
                  speedKmh: tele.speedKmh,
                  gearLabel: tele.gearLabel,
                ),
              ),
              const SizedBox(height: 26),
              row(108, [
                StatTile(
                  label: 'Fuel',
                  value: tele.fuelPercent?.round().toString() ?? '–',
                  unit: '%',
                  icon: Icons.local_gas_station_rounded,
                  fill: (tele.fuelPercent ?? 0) / 100,
                ),
                StatTile(
                  label: 'Coolant',
                  value: tele.coolantTempC.round().toString(),
                  unit: '°C',
                  icon: Icons.thermostat_rounded,
                  fill: (tele.coolantTempC / 130).clamp(0, 1),
                ),
                StatTile(
                  label: 'Battery',
                  value: tele.batteryVolts?.toStringAsFixed(1) ?? '–',
                  unit: 'V',
                  icon: Icons.battery_charging_full_rounded,
                  fill: (((tele.batteryVolts ?? 11) - 11) / (14.4 - 11)).clamp(0, 1),
                ),
              ]),
              const SizedBox(height: _gap),
              row(92, [
                StatTile(
                  label: 'Trip',
                  value: tele.tripKm.toStringAsFixed(1),
                  unit: 'km',
                  icon: Icons.add_road_rounded,
                  valueSize: 28,
                ),
                StatTile(
                  label: 'Odo',
                  value: _thousands(tele.odometerKm.round()),
                  unit: 'km',
                  icon: Icons.speed_rounded,
                  valueSize: 28,
                ),
                StatTile(
                  label: 'Air temp',
                  value: tele.ambientTempC.round().toString(),
                  unit: '°C',
                  icon: Icons.wb_sunny_outlined,
                  valueSize: 28,
                ),
              ]),
              const SizedBox(height: AppSpacing.xl),
              _RecordButton(recording: recording),
            ],
          ),
        ),
      ),
    );
  }

  static String _thousands(int n) {
    final s = n.toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return b.toString();
  }
}

/// Top bar: menu (drawer) · brand mark + vehicle label · Bluetooth status.
class _DashHeader extends ConsumerWidget {
  const _DashHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status =
        ref.watch(linkStatusProvider).value ?? LinkStatus.disconnected;
    final connected = status.isConnected;
    return SizedBox(
      height: 96,
      child: Row(
        children: [
          Builder(
            builder: (context) => IconButton(
              iconSize: 30,
              icon: const Icon(Icons.menu_rounded),
              color: AppColors.textHigh,
              style: IconButton.styleFrom(
                overlayColor: Colors.transparent,
                highlightColor: Colors.transparent,
              ),
              onPressed: () => Scaffold.of(context).openDrawer(),
            ),
          ),
          // XSR banner only (no emblem) — assets/brand/logo_banner.png.
          Expanded(
            child: Center(
              child: Image.asset(
                'assets/brand/logo_banner.png',
                height: 46,
                filterQuality: FilterQuality.medium,
              ),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => context.push('/connect'),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    connected
                        ? Icons.bluetooth_connected_rounded
                        : Icons.bluetooth_rounded,
                    size: 28,
                    color: AppColors.textHigh,
                  ),
                  const SizedBox(width: 3),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: connected ? AppColors.textHigh : AppColors.textLow,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DashDrawer extends StatelessWidget {
  const _DashDrawer();

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: AppColors.surface,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                children: [
                  const BrandMark(size: 40),
                  const SizedBox(width: AppSpacing.md),
                  Text(
                    'XSR Connect',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.bluetooth_rounded),
              title: const Text('Connect'),
              onTap: () {
                Navigator.pop(context);
                context.push('/connect');
              },
            ),
            ListTile(
              leading: const Icon(Icons.local_gas_station_rounded),
              title: const Text('Fuel consumption'),
              subtitle: const Text('Usage, mileage & range'),
              onTap: () {
                Navigator.pop(context);
                context.push('/fuel');
              },
            ),
            const Spacer(),
            const Padding(
              padding: EdgeInsets.all(AppSpacing.lg),
              child: Text(
                'Works with Yamaha motorcycles · personal use\n'
                'Independent app — not affiliated with Yamaha',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textLow, fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecordButton extends ConsumerWidget {
  const _RecordButton({required this.recording});
  final RideRecording? recording;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = recording != null;
    if (!active) {
      return OutlinedButton.icon(
        onPressed: () => ref.read(rideRecorderProvider.notifier).start(),
        icon: const Icon(Icons.fiber_manual_record_rounded, size: 18),
        label: const Text('Record ride'),
      );
    }
    final r = recording!;
    final mins = r.elapsed.inMinutes.toString().padLeft(2, '0');
    final secs = (r.elapsed.inSeconds % 60).toString().padLeft(2, '0');
    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _mini(context, 'TIME', '$mins:$secs'),
                _mini(context, 'DIST', '${r.distanceKm.toStringAsFixed(1)} km'),
                _mini(context, 'MAX', '${r.maxSpeedKmh.round()} km/h'),
                _mini(context, 'GPS', r.gpsActive ? 'ON' : 'OFF'),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton.icon(
          onPressed: () async {
            await ref.read(rideRecorderProvider.notifier).stop();
            if (context.mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Ride saved')));
            }
          },
          icon: const Icon(Icons.stop_rounded),
          label: const Text('Stop & save'),
        ),
      ],
    );
  }

  Widget _mini(BuildContext context, String label, String value) => Column(
    children: [
      Text(label, style: Theme.of(context).textTheme.labelSmall),
      const SizedBox(height: 4),
      Text(value, style: Theme.of(context).textTheme.titleMedium),
    ],
  );
}

/// Briefly shows the latest call/message sent to the meter.
class _MeterBanner extends ConsumerStatefulWidget {
  const _MeterBanner();
  @override
  ConsumerState<_MeterBanner> createState() => _MeterBannerState();
}

class _MeterBannerState extends ConsumerState<_MeterBanner> {
  ForwardedItem? _shown;
  Timer? _hide;

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(phoneForwarderProvider, (prev, next) {
      final item = next.recent.isEmpty ? null : next.recent.first;
      final before = prev?.recent.isEmpty ?? true ? null : prev!.recent.first;
      if (item == null || identical(item, before)) return;
      setState(() => _shown = item);
      _hide?.cancel();
      _hide = Timer(const Duration(seconds: 6), () {
        if (mounted) setState(() => _shown = null);
      });
    });
    final item = _shown;
    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      child: item == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh,
                  borderRadius: AppSpacing.brLg,
                  border: Border.all(color: AppColors.surfaceLine),
                ),
                child: Row(
                  children: [
                    Icon(
                      switch (item.icon) {
                        'call' => Icons.call_rounded,
                        'missed' => Icons.call_missed_rounded,
                        'email' => Icons.mail_rounded,
                        _ => Icons.chat_bubble_rounded,
                      },
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall),
                          if (item.text.isNotEmpty)
                            Text(item.text,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      item.delivered ? 'ON METER' : 'NOT SENT',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
