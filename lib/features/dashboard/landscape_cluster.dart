import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../ble/telemetry.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/link_icon.dart';
import '../../state/providers.dart';
import '../fuel/fuel_cost.dart';
import 'widgets/ignition.dart';
import 'widgets/ride_console.dart';
import 'widgets/ride_info.dart';

/// The dashboard for a phone mounted sideways: the console fills the height,
/// with the readings split to its left and right.
class LandscapeCluster extends ConsumerStatefulWidget {
  const LandscapeCluster({super.key});

  @override
  ConsumerState<LandscapeCluster> createState() => _LandscapeClusterState();
}

class _LandscapeClusterState extends ConsumerState<LandscapeCluster> {
  late final Timer _clock;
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
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tele = ref.watch(telemetryProvider).value ?? VehicleTelemetry.zero;
    final status =
        ref.watch(linkStatusProvider).value ?? LinkStatus.disconnected;
    final readings = readingsOf(
      status.isConnected ? tele : null,
      fuelLeftL: ref.watch(fuelLeftProvider),
    );
    final half = (readings.length / 2).ceil();
    void connect() => context.push('/connect');

    return Ignition(
      builder: (context, intro) => SafeArea(
        // The menu floats over the bottom, so use the full height.
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: LayoutBuilder(
            builder: (context, c) {
              // Leaves at least 150 on each side for the readings.
              final width = math.min(c.maxHeight / 0.86, c.maxWidth - 300);
              return Row(
                children: [
                  Expanded(
                    child: _Side(
                      intro: intro,
                      from: const Offset(-40, 0),
                      top: Row(
                        children: [
                          Image.asset(
                            'assets/brand/logo_emblem.png',
                            height: 34,
                            filterQuality: FilterQuality.medium,
                          ),
                          const SizedBox(width: 14),
                          Text(
                            DateFormat('HH:mm').format(_now),
                            style: AppTypography.figure(
                              AppColors.textHigh,
                              size: 22,
                            ),
                          ),
                        ],
                      ),
                      readings: readings.take(half).toList(),
                      firstIndex: 0,
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: RideConsole(
                      tele: tele,
                      status: status,
                      onConnect: connect,
                      intro: intro,
                    ),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    child: _Side(
                      intro: intro,
                      from: const Offset(40, 0),
                      top: Align(
                        alignment: Alignment.centerRight,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: connect,
                          child: LinkIcon(status: status, size: 22),
                        ),
                      ),
                      readings: readings.skip(half).toList(),
                      firstIndex: half,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Side extends StatelessWidget {
  const _Side({
    required this.intro,
    required this.from,
    required this.top,
    required this.readings,
    required this.firstIndex,
  });
  final Animation<double> intro;
  final Offset from;
  final Widget top;
  final List<Reading> readings;
  final int firstIndex;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        height: 44,
        child: Arrive(intro: intro, atMs: 350, from: from, child: top),
      ),
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, r) in readings.indexed)
              Flexible(
                child: Arrive(
                  intro: intro,
                  atMs: readingAtMs(firstIndex + i),
                  from: from / 2,
                  child: ReadingView(r),
                ),
              ),
          ],
        ),
      ),
    ],
  );
}
