import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../ble/telemetry.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/link_icon.dart';
import '../../state/providers.dart';
import '../fuel/fuel_cost.dart';
import '../splash/brand_mark.dart';
import 'landscape_cluster.dart';
import 'widgets/ignition.dart';
import 'widgets/ride_console.dart';
import 'widgets/ride_info.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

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
    final status =
        ref.watch(linkStatusProvider).value ?? LinkStatus.disconnected;
    final recording = ref.watch(rideRecorderProvider);

    return Ignition(
      builder: (context, intro) => Scaffold(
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
                _DashHeader(intro: intro),
                const SizedBox(height: 12),
                RideConsole(
                  tele: tele,
                  status: status,
                  onConnect: () => context.push('/connect'),
                  intro: intro,
                ),
                const SizedBox(height: 28),
                RideInfo(
                  tele: status.isConnected ? tele : null,
                  fuelLeftL: ref.watch(fuelLeftProvider),
                  intro: intro,
                ),
                const SizedBox(height: AppSpacing.xl),
                Arrive(
                  intro: intro,
                  atMs: 2100,
                  from: const Offset(0, 24),
                  child: _RecordButton(recording: recording),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Top bar: menu (drawer), Yamaha emblem and bike connection.
class _DashHeader extends ConsumerWidget {
  const _DashHeader({required this.intro});
  final Animation<double> intro;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status =
        ref.watch(linkStatusProvider).value ?? LinkStatus.disconnected;
    return SizedBox(
      height: 72,
      // A stack, so the emblem is centered on the screen whatever the width
      // of the buttons beside it.
      child: Stack(
        alignment: Alignment.center,
        children: [
          Arrive(
            intro: intro,
            atMs: 0,
            forMs: 600,
            scale: 0.4,
            child: Image.asset(
              'assets/brand/logo_emblem.png',
              height: 38,
              filterQuality: FilterQuality.medium,
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Arrive(
              intro: intro,
              atMs: 350,
              from: const Offset(-40, 0),
              child: Builder(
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
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Arrive(
              intro: intro,
              atMs: 450,
              from: const Offset(40, 0),
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () => context.push('/connect'),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: LinkIcon(status: status),
                ),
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
              leading: const Icon(Icons.link_rounded),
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
            ListTile(
              leading: const Icon(Icons.explore_outlined),
              title: const Text('App tour'),
              onTap: () {
                Navigator.pop(context);
                context.push('/tour');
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
                _mini(context, 'Time', '$mins:$secs'),
                _mini(context, 'Distance', '${r.distanceKm.toStringAsFixed(1)} km'),
                _mini(context, 'Top speed', '${r.maxSpeedKmh.round()} km/h'),
                _mini(context, 'GPS', r.gpsActive ? 'On' : 'Off'),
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
