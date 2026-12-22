import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/mono_tiles.dart';
import '../../core/widgets/stat_tile.dart';
import '../../data/ride.dart';

class RideDetailScreen extends StatelessWidget {
  const RideDetailScreen({super.key, required this.ride});
  final Ride ride;

  @override
  Widget build(BuildContext context) {
    final pts = ride.points.map((p) => p.latLng).toList();
    final date = DateFormat('EEEE d MMMM yyyy · HH:mm').format(ride.startedAt);

    return Scaffold(
      appBar: AppBar(
        title: Text('${ride.distanceKm.toStringAsFixed(1)} km ride'),
      ),
      body: ListView(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        children: [
          SizedBox(
            height: 260,
            child: pts.length < 2
                ? _NoRoute()
                : FlutterMap(
                    options: MapOptions(
                      initialCenter: pts.first,
                      initialZoom: 13,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                      ),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName:
                            'com.motocompanion.moto_companion',
                        tileBuilder: monoTile,
                      ),
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: pts,
                            strokeWidth: 5,
                            color: AppColors.accent,
                          ),
                        ],
                      ),
                      MarkerLayer(
                        markers: [
                          _pin(pts.first, AppColors.success, Icons.trip_origin),
                          _pin(pts.last, AppColors.danger, Icons.flag_rounded),
                        ],
                      ),
                    ],
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(date, style: Theme.of(context).textTheme.bodyMedium),
                const SizedBox(height: AppSpacing.lg),
                _RideData(ride: ride),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Marker _pin(LatLng at, Color color, IconData icon) => Marker(
    point: at,
    width: 36,
    height: 36,
    child: Icon(icon, color: color, size: 28),
  );
}

/// The ride's data grid: headline figures, a divider, then the details.
class _RideData extends StatelessWidget {
  const _RideData({required this.ride});
  final Ride ride;

  static const _dash = '—';

  @override
  Widget build(BuildContext context) {
    final r = ride;
    final eff = r.fuelEfficiencyKmL;
    final num0 = NumberFormat('#,##0');

    Widget grid(List<Widget> tiles) => GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 0.92,
      children: tiles,
    );

    Widget tile(String label, String value, String unit, IconData icon,
            {Color? accent}) =>
        StatTile(
          label: label,
          value: value,
          unit: unit,
          icon: icon,
          accent: accent,
          valueSize: 26,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Data', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: AppSpacing.md),
        grid([
          tile('Avg speed', r.avgSpeedKmh.toStringAsFixed(1), 'km/h',
              Icons.speed_rounded),
          tile('Distance', r.distanceKm.toStringAsFixed(1), 'km',
              Icons.place_rounded),
          tile('Fuel efficiency', eff == null ? _dash : eff.toStringAsFixed(1),
              'km/L', Icons.local_gas_station_rounded),
        ]),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
          child: Divider(height: 1, thickness: 1.5),
        ),
        grid([
          tile('Riding time', '${r.duration.inMinutes}', 'min',
              Icons.timer_rounded),
          tile('Max speed', r.maxSpeedKmh.toStringAsFixed(1), 'km/h',
              Icons.bolt_rounded,
              accent: AppColors.speed),
          tile('Fuel used',
              r.fuelUsedL == null ? _dash : r.fuelUsedL!.toStringAsFixed(2),
              'L', Icons.local_gas_station_outlined),
          tile('Avg engine', r.avgRpm == null ? _dash : num0.format(r.avgRpm),
              'rpm', Icons.settings_rounded),
          tile('ECO points',
              r.ecoPoints == null ? _dash : num0.format(r.ecoPoints), 'pts',
              Icons.eco_rounded,
              accent: AppColors.success),
          tile(
              'Avg throttle',
              r.avgThrottleDeg == null
                  ? _dash
                  : r.avgThrottleDeg!.round().toString(),
              'deg',
              Icons.tune_rounded),
        ]),
        if (r.avgRpm == null) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            'Fuel, engine and ECO figures are recorded while the app is '
            'connected to the bike.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}

class _NoRoute extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.map_outlined, color: AppColors.textLow, size: 40),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'No GPS route recorded',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}
