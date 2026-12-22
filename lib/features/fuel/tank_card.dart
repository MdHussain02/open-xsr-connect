import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../ble/telemetry.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../state/providers.dart';
import 'fuel_cost.dart';
import 'fuel_tank.dart';

/// Fuel left and range, estimated from the last fill-up.
class TankCard extends ConsumerWidget {
  const TankCard({super.key});

  Future<void> _fill(BuildContext context, WidgetRef ref) async {
    final tank = ref.read(fuelTankProvider);
    final left = ref.read(fuelLeftProvider);
    final live = ref.read(linkStatusProvider).value?.isConnected ?? false;
    final odo = ref.read(telemetryProvider).value?.odometerKm ?? 0;
    final messenger = ScaffoldMessenger.of(context);
    final f = await showDialog<_Filled>(
      context: context,
      builder: (_) =>
          _FillDialog(tank: tank, odoKm: live && odo > 0 ? odo : null),
    );
    if (f == null) return;
    final c = ref.read(fuelTankProvider.notifier);
    await c.fill(
      full: f.full,
      litres: f.litres,
      odoKm: f.odoKm,
      leftL: left ?? 0,
    );
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Fill-up saved'),
          action: SnackBarAction(label: 'Undo', onPressed: c.undoFill),
        ),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final tank = ref.watch(fuelTankProvider);
    final left = ref.watch(fuelLeftProvider);
    final mileage = ref.watch(fuelCostsProvider).mileage;
    final last = tank.last;

    Widget figure(String name, String? value, String unit) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: t.labelSmall),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  value ?? '—',
                  style: AppTypography.figure(AppColors.textHigh, size: 32),
                ),
                if (value != null) ...[
                  const SizedBox(width: 4),
                  Text(
                    unit,
                    style: AppTypography.readout(AppColors.textMid, size: 15),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppSpacing.brXl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            left != null && left <= 1.5 ? 'Fill up soon' : 'Fuel left',
            style: t.titleMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              figure('In the tank, about', left?.toStringAsFixed(1), 'L'),
              const SizedBox(width: 12),
              figure(
                'Enough for about',
                left == null ? null : '${(left * mileage.kmPerL).round()}',
                'km',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: (left ?? 0) / kTankLitres,
              minHeight: 10,
              backgroundColor: AppColors.surfaceLine,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(_note(last, mileage), style: t.bodySmall),
          const SizedBox(height: AppSpacing.md),
          FilledButton.icon(
            onPressed: () => _fill(context, ref),
            icon: const Icon(Icons.local_gas_station_rounded),
            label: const Text('Filled up'),
          ),
        ],
      ),
    );
  }

  static String _note(FillUp? last, Mileage m) {
    if (last == null) {
      return 'Next time you fill the tank, tap Filled up. The app then '
          'estimates how much is left as you ride.';
    }
    final when = DateFormat('d MMM').format(last.at);
    final how =
        'Last filled $when. Estimated with ${m.source.label}, '
        '${m.kmPerL.toStringAsFixed(0)} km/L.';
    return last.odoKm == null
        ? '$how Only recorded rides count, because the odometer wasn\'t '
              'entered.'
        : how;
  }
}

typedef _Filled = ({bool full, double? litres, double? odoKm});

class _FillDialog extends StatefulWidget {
  const _FillDialog({required this.tank, required this.odoKm});
  final FuelTank tank;

  /// The odometer right now, if the bike is connected.
  final double? odoKm;

  @override
  State<_FillDialog> createState() => _FillDialogState();
}

class _FillDialogState extends State<_FillDialog> {
  final _litres = TextEditingController();
  late final _odo = TextEditingController(
    text: widget.odoKm?.toStringAsFixed(1) ?? '',
  );
  bool _full = true;
  String? _litresError, _odoError;

  @override
  void dispose() {
    _litres.dispose();
    _odo.dispose();
    super.dispose();
  }

  void _save() {
    double? read(TextEditingController c) =>
        double.tryParse(c.text.trim().replaceAll(',', '.'));
    final litres = read(_litres), odo = read(_odo);
    final before = widget.tank.fills.map((f) => f.odoKm).nonNulls.lastOrNull;
    setState(() {
      _litresError = _litres.text.trim().isEmpty
          ? (_full ? null : 'Enter how much you added')
          : litres == null || litres <= 0 || litres > kTankLitres + 1
          ? 'Enter litres, up to $kTankLitres'
          : null;
      _odoError = _odo.text.trim().isEmpty
          ? null
          : odo == null || odo <= 0
          ? 'Enter kilometres, like 4885'
          : before != null && odo < before
          ? 'Last time it was ${before.toStringAsFixed(0)} km'
          : null;
    });
    if (_litresError != null || _odoError != null) return;
    Navigator.pop(context, (full: _full, litres: litres, odoKm: odo));
  }

  @override
  Widget build(BuildContext context) {
    final seen = widget.tank.odoKm;
    return AlertDialog(
      title: const Text('Filled up'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Adding to an unknown level tells nothing, so start with a full
          // tank.
          if (widget.tank.fills.isNotEmpty) ...[
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: true, label: Text('Full tank')),
                ButtonSegment(value: false, label: Text('Not full')),
              ],
              selected: {_full},
              onSelectionChanged: (s) => setState(() => _full = s.first),
            ),
            const SizedBox(height: AppSpacing.md),
          ] else ...[
            const Text('Start with a full tank.'),
            const SizedBox(height: AppSpacing.md),
          ],
          TextField(
            controller: _litres,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: _full ? 'Litres added (optional)' : 'Litres added',
              suffixText: 'L',
              errorText: _litresError,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _odo,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Odometer (optional)',
              suffixText: 'km',
              helperText: widget.odoKm != null
                  ? 'Read from your bike'
                  : seen == null
                  ? 'The total on your bike\'s meter'
                  : 'Last seen: ${seen.toStringAsFixed(0)} km',
              errorText: _odoError,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Enter both each time, and from the second full tank the app knows '
            'your real mileage.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
