import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/ride.dart';
import '../../state/providers.dart';

class RidesScreen extends ConsumerWidget {
  const RidesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rides = ref.watch(ridesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Rides')),
      body: rides.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (list) {
          if (list.isEmpty) return const _Empty();
          final totalKm = list.fold<double>(0, (s, r) => s + r.distanceKm);
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.lg).copyWith(
              bottom: AppSpacing.lg + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              _Summary(count: list.length, totalKm: totalKm),
              const SizedBox(height: AppSpacing.lg),
              for (final r in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: _RideCard(ride: r),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.count, required this.totalKm});
  final int count;
  final double totalKm;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$count', style: t.displayMedium),
                  Text('Rides', style: t.labelSmall),
                ],
              ),
            ),
            Container(width: 1, height: 48, color: AppColors.surfaceLine),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(totalKm.toStringAsFixed(0), style: t.displayMedium),
                  Text('Total km', style: t.labelSmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RideCard extends StatelessWidget {
  const _RideCard({required this.ride});
  final Ride ride;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final date = DateFormat('EEE d MMM · HH:mm').format(ride.startedAt);
    final mins = ride.duration.inMinutes;
    return Card(
      child: InkWell(
        borderRadius: AppSpacing.brXl,
        onTap: () => context.push('/rides/detail', extra: ride),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: const BoxDecoration(
                  color: AppColors.accentGlow,
                  borderRadius: AppSpacing.brMd,
                ),
                child: const Icon(Icons.route_rounded, color: AppColors.accent),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${ride.distanceKm.toStringAsFixed(1)} km',
                      style: t.titleLarge,
                    ),
                    const SizedBox(height: 2),
                    Text(date, style: t.bodyMedium),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('$mins min', style: t.labelLarge),
                  Text('Top ${ride.maxSpeedKmh.round()} km/h', style: t.labelSmall),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.route_rounded, size: 56, color: AppColors.textLow),
            const SizedBox(height: AppSpacing.lg),
            Text('No rides yet', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Start recording from the dashboard to log distance, speed and '
              'your route.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
