import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../data/ride.dart';
import 'fuel_cost.dart';
import 'fuel_stats.dart';
import 'petrol_price.dart';

/// What petrol costs: the chosen period in large, and today, this week, this
/// month and this year at a glance.
class CostCard extends StatelessWidget {
  const CostCard({
    super.key,
    required this.costs,
    required this.rides,
    required this.period,
    required this.anchor,
    required this.onPeriod,
    required this.onEdit,
  });
  final FuelCosts costs;
  final List<Ride> rides;
  final FuelPeriod period;
  final DateTime anchor;
  final ValueChanged<FuelPeriod> onPeriod;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = costs.prices;
    final now = DateTime.now();
    final span = FuelCalendar.spanOf(period, anchor);
    final inPeriod = FuelCalendar.ridesIn(rides, span);
    final cost = costs.sum(inPeriod);
    final km = inPeriod.fold<double>(0, (a, r) => a + r.distanceKm);
    final ahead = costs.forecast(cost, span, now);
    final estimated = inPeriod.where((r) => !FuelCosts.measured(r)).length;
    final price = p.today;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: const BoxDecoration(
        borderRadius: AppSpacing.brXl,
        color: AppColors.surface,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Petrol cost', style: t.titleMedium)),
              TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.local_gas_station_rounded, size: 18),
                label: Text(
                  price == null
                      ? 'Set price'
                      : '${p.symbol}${price.toStringAsFixed(2)} / L',
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              cost == null ? '—' : p.money(cost),
              style: AppTypography.figure(AppColors.textHigh, size: 46),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            km < 0.05
                ? 'No rides in this period'
                : '${km.toStringAsFixed(1)} km'
                      '${cost == null ? '' : ', ${p.money(cost / km)} per km'}',
            style: t.bodyMedium,
          ),
          if (ahead != null)
            Text(
              'About ${p.money(ahead)} by the end of the '
              '${period.label.toLowerCase()} at this pace',
              style: t.bodyMedium,
            ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (f, name) in const [
                (FuelPeriod.day, 'Today'),
                (FuelPeriod.week, 'This week'),
                (FuelPeriod.month, 'This month'),
                (FuelPeriod.year, 'This year'),
              ])
                Expanded(child: _total(t, f, name, now)),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(_priceNote(p), style: t.bodySmall),
          if (estimated > 0 && cost != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${estimated == 1 ? '1 ride' : '$estimated rides'} without '
                'fuel data from the bike: estimated with '
                '${costs.mileage.source.label}, '
                '${costs.mileage.kmPerL.toStringAsFixed(0)} km/L.',
                style: t.bodySmall,
              ),
            ),
        ],
      ),
    );
  }

  Widget _total(TextTheme t, FuelPeriod f, String name, DateTime now) {
    final v = costs.sum(
      FuelCalendar.ridesIn(rides, FuelCalendar.spanOf(f, now)),
    );
    return InkWell(
      borderRadius: AppSpacing.brLg,
      onTap: () => onPeriod(f),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, style: t.labelSmall, maxLines: 1),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  v == null ? '—' : costs.prices.money(v),
                  style: AppTypography.figure(AppColors.textHigh, size: 18),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _priceNote(PetrolPrices p) {
    if (p.today == null) {
      return 'Connect to the internet to get the petrol price, or set it '
          'yourself.';
    }
    if (!p.following) return 'Using the price you entered.';
    final day = DateFormat('d MMM').format(DateTime.parse(p.latestDay!));
    final what = p.pump.isEmpty
        ? 'This is the official price in ${p.city.label}. Tap it to enter '
              'the price at your pump.'
        : 'Your pump\'s price, following official changes in '
              '${p.city.label}.';
    return '$what Updated $day. Source: PPAC, Government of India.';
  }
}

/// Price, currency, price updates and mileage.
class PriceDialog extends StatefulWidget {
  const PriceDialog({super.key, required this.prices, required this.mileage});
  final PetrolPrices prices;

  /// What is used while the rider sets no mileage.
  final Mileage mileage;

  @override
  State<PriceDialog> createState() => _PriceDialogState();
}

class PriceChoice {
  const PriceChoice(
    this.price,
    this.symbol,
    this.city,
    this.follow,
    this.kmPerL,
  );
  final double? price;
  final String symbol;
  final PriceCity city;
  final bool follow;
  final double? kmPerL;
}

class _PriceDialogState extends State<PriceDialog> {
  late final _price = TextEditingController(
    text: widget.prices.today?.toStringAsFixed(2) ?? '',
  );
  late final _symbol = TextEditingController(text: widget.prices.symbol);
  late final _mileage = TextEditingController(
    text: widget.prices.kmPerL?.toStringAsFixed(1) ?? '',
  );
  late PriceCity _city = widget.prices.city;
  late bool _follow = widget.prices.follow;
  String? _priceError, _mileageError;

  @override
  void dispose() {
    _price.dispose();
    _symbol.dispose();
    _mileage.dispose();
    super.dispose();
  }

  static double? _number(String s) =>
      double.tryParse(s.trim().replaceAll(',', '.'));

  void _save() {
    final price = _number(_price.text), km = _number(_mileage.text);
    setState(() {
      _priceError =
          _price.text.trim().isNotEmpty && (price == null || price <= 0)
          ? 'Enter a price like 114.60'
          : null;
      _mileageError =
          _mileage.text.trim().isNotEmpty && (km == null || km < 5 || km > 150)
          ? 'Enter a number from 5 to 150'
          : null;
    });
    if (_priceError != null || _mileageError != null) return;
    final symbol = _symbol.text.trim();
    // Left as it was, an official price isn't the rider's own price.
    final shown = widget.prices.today?.toStringAsFixed(2);
    final untouched = widget.prices.pump.isEmpty && _price.text.trim() == shown;
    Navigator.pop(
      context,
      PriceChoice(
        untouched ? null : price,
        symbol.isEmpty ? '₹' : symbol,
        _city,
        _follow,
        km,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Petrol price and mileage'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 76,
              child: TextField(
                controller: _symbol,
                decoration: const InputDecoration(labelText: 'Currency'),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: TextField(
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Price at your pump',
                  suffixText: '/ L',
                  errorText: _priceError,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Update every day'),
          subtitle: const Text('Follows India\'s official price changes'),
          value: _follow,
          onChanged: (v) => setState(() => _follow = v),
        ),
        if (_follow)
          DropdownButtonFormField<PriceCity>(
            initialValue: _city,
            decoration: const InputDecoration(labelText: 'Nearest city'),
            items: [
              for (final c in PriceCity.values)
                DropdownMenuItem(value: c, child: Text(c.label)),
            ],
            onChanged: (c) => setState(() => _city = c ?? _city),
          ),
        const SizedBox(height: AppSpacing.lg),
        TextField(
          controller: _mileage,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Mileage',
            floatingLabelBehavior: FloatingLabelBehavior.always,
            hintText: 'Automatic (${widget.mileage.kmPerL.toStringAsFixed(0)})',
            suffixText: 'km/L',
            helperText: 'Leave empty to use your rides\' average',
            errorText: _mileageError,
          ),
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
