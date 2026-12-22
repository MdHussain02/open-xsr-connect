import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../data/ride.dart';
import '../../state/providers.dart';
import 'cost_card.dart';
import 'fuel_cost.dart';
import 'fuel_stats.dart';
import 'fuel_tank.dart';
import 'petrol_price.dart';
import 'tank_card.dart';

enum _Metric { cost, litres, kmPerL }

/// Fuel consumption: fuel used per day / week / month / year with a date
/// picker, a chart, mileage and more.
class FuelScreen extends ConsumerStatefulWidget {
  const FuelScreen({super.key});

  @override
  ConsumerState<FuelScreen> createState() => _FuelScreenState();
}

class _FuelScreenState extends ConsumerState<FuelScreen> {
  FuelPeriod _period = FuelPeriod.week;
  DateTime _anchor = DateTime.now();
  _Metric _metric = _Metric.cost;

  @override
  void initState() {
    super.initState();
    ref.read(petrolPriceProvider.notifier).refresh();
  }

  bool get _atLatest => !FuelCalendar.spanOf(
    _period,
    _anchor,
  ).end.isBefore(DateTime.now().add(const Duration(seconds: 1)));

  void _step(int n) {
    HapticFeedback.selectionClick();
    setState(() => _anchor = FuelCalendar.shift(_period, _anchor, n));
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    DateTime? picked;
    if (_period == FuelPeriod.year) {
      picked = await showDialog<DateTime>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Choose a year'),
          content: SizedBox(
            width: 300,
            height: 300,
            child: YearPicker(
              firstDate: DateTime(2015),
              lastDate: now,
              selectedDate: _anchor,
              onChanged: (d) => Navigator.pop(context, d),
            ),
          ),
        ),
      );
    } else {
      picked = await showDatePicker(
        context: context,
        initialDate: _anchor.isAfter(now) ? now : _anchor,
        firstDate: DateTime(2015),
        lastDate: now,
        helpText: switch (_period) {
          FuelPeriod.day => 'Choose a day',
          FuelPeriod.week => 'Choose any day in the week',
          FuelPeriod.month => 'Choose any day in the month',
          FuelPeriod.year => '',
        },
      );
    }
    if (picked != null && mounted) setState(() => _anchor = picked!);
  }

  @override
  Widget build(BuildContext context) {
    final rides = ref.watch(ridesProvider).value ?? const <Ride>[];
    final costs = ref.watch(fuelCostsProvider);

    final span = FuelCalendar.spanOf(_period, _anchor);
    final inPeriod = FuelCalendar.ridesIn(rides, span);
    final sum = FuelSummary(inPeriod);
    final prevSpan = FuelCalendar.spanOf(
      _period,
      FuelCalendar.shift(_period, _anchor, -1),
    );
    final prev = FuelSummary(FuelCalendar.ridesIn(rides, prevSpan));
    final buckets = FuelCalendar.buckets(_period, _anchor);
    FuelCalendar.fill(buckets, inPeriod);
    for (final r in inPeriod) {
      for (final b in buckets) {
        if (b.span.contains(r.startedAt)) b.cost += costs.of(r) ?? 0;
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fuel consumption'),
        actions: [
          IconButton(
            tooltip: 'Petrol price and mileage',
            icon: const Icon(Icons.tune_rounded),
            onPressed: _editPrice,
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.xxl + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          SegmentedButton<FuelPeriod>(
            showSelectedIcon: false,
            segments: [
              for (final p in FuelPeriod.values)
                ButtonSegment(value: p, label: Text(p.label)),
            ],
            selected: {_period},
            onSelectionChanged: (s) => setState(() => _period = s.first),
          ),
          const SizedBox(height: AppSpacing.md),
          // Period navigator; tap the title for a date picker.
          Row(
            children: [
              IconButton(
                tooltip: 'Previous ${_period.label.toLowerCase()}',
                onPressed: () => _step(-1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: InkWell(
                  borderRadius: AppSpacing.brLg,
                  onTap: _pickDate,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.calendar_month_rounded, size: 18),
                        const SizedBox(width: AppSpacing.sm),
                        Flexible(
                          child: Text(
                            FuelCalendar.title(_period, _anchor),
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next ${_period.label.toLowerCase()}',
                onPressed: _atLatest ? null : () => _step(1),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          CostCard(
            costs: costs,
            rides: rides,
            period: _period,
            anchor: _anchor,
            onPeriod: (p) => setState(() {
              _period = p;
              _anchor = DateTime.now();
            }),
            onEdit: _editPrice,
          ),
          const SizedBox(height: AppSpacing.lg),
          const TankCard(),
          const SizedBox(height: AppSpacing.lg),
          _Headline(sum: sum, prev: prev, period: _period),
          const SizedBox(height: AppSpacing.lg),
          _ChartCard(
            buckets: buckets,
            metric: _metric,
            onMetric: (m) => setState(() => _metric = m),
            symbol: costs.prices.symbol,
            hasData: _metric == _Metric.cost
                ? buckets.any((b) => b.cost > 0)
                : sum.hasData,
          ),
          const SizedBox(height: AppSpacing.lg),
          _StatsGrid(sum: sum, costs: costs),
          if (inPeriod.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xl),
            Text('Rides', style: Theme.of(context).textTheme.labelSmall),
            const SizedBox(height: AppSpacing.sm),
            for (final r in inPeriod) _RideRow(ride: r, costs: costs),
          ],
        ],
      ),
    );
  }

  Future<void> _editPrice() async {
    final prices = ref.read(petrolPriceProvider);
    final rides = ref.read(ridesProvider).value ?? const <Ride>[];
    final c = await showDialog<PriceChoice>(
      context: context,
      builder: (_) => PriceDialog(
        prices: prices,
        mileage: Mileage.of(
          rides,
          null,
          pump: ref.read(fuelTankProvider).kmPerL,
        ),
      ),
    );
    if (c == null || !mounted) return;
    await ref
        .read(petrolPriceProvider.notifier)
        .update(
          pumpPrice: c.price,
          symbol: c.symbol,
          city: c.city,
          follow: c.follow,
          kmPerL: c.kmPerL,
        );
  }
}

String _fmt(double? v, int digits) =>
    v == null ? '—' : v.toStringAsFixed(digits);

/// Big numbers for the period: fuel used, mileage, change vs previous.
class _Headline extends StatelessWidget {
  const _Headline({
    required this.sum,
    required this.prev,
    required this.period,
  });
  final FuelSummary sum;
  final FuelSummary prev;
  final FuelPeriod period;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    String? change;
    if (sum.hasData && prev.hasData) {
      final pct = (sum.litres - prev.litres) / prev.litres * 100;
      change =
          '${pct >= 0 ? '▲' : '▼'} ${pct.abs().toStringAsFixed(0)}% '
          'vs last ${period.label.toLowerCase()}';
    }
    TextStyle big(double size) =>
        AppTypography.readout(AppColors.textMid, size: size);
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Fuel used', style: t.labelSmall),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          _fmt(sum.hasData ? sum.litres : null, 2),
                          style: AppTypography.figure(
                            AppColors.textHigh,
                            size: 38,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text('L', style: big(16)),
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                width: 1,
                height: 56,
                color: AppColors.surfaceLine,
                margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Average mileage', style: t.labelSmall),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          _fmt(sum.kmPerL, 1),
                          style: AppTypography.figure(
                            AppColors.textHigh,
                            size: 38,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text('km/L', style: big(16)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: 4,
            children: [
              Text(
                '${sum.km.toStringAsFixed(1)} km ridden',
                style: t.bodyMedium,
              ),
              if (change != null)
                Text(
                  change,
                  style: t.bodyMedium?.copyWith(color: AppColors.textHigh),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.buckets,
    required this.metric,
    required this.onMetric,
    required this.symbol,
    required this.hasData,
  });
  final List<FuelBucket> buckets;
  final _Metric metric;
  final ValueChanged<_Metric> onMetric;
  final String symbol;
  final bool hasData;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final values = [
      for (final b in buckets)
        switch (metric) {
          _Metric.cost => b.cost,
          _Metric.litres => b.litres,
          _Metric.kmPerL => b.kmPerL ?? 0,
        },
    ];
    final maxV = values.fold<double>(0, (a, b) => b > a ? b : a);
    final top = maxV <= 0 ? 1.0 : maxV * 1.2;
    final barW = (240 / buckets.length).clamp(4.0, 22.0);

    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppSpacing.brXl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.sm),
            child: Row(
              children: [
                Expanded(
                  child: Text(switch (metric) {
                    _Metric.cost => 'Cost ($symbol)',
                    _Metric.litres => 'Fuel (L)',
                    _Metric.kmPerL => 'Mileage',
                  }, style: t.titleMedium),
                ),
                _MetricChip(
                  label: symbol,
                  selected: metric == _Metric.cost,
                  onTap: () => onMetric(_Metric.cost),
                ),
                const SizedBox(width: 6),
                _MetricChip(
                  label: 'Litres',
                  selected: metric == _Metric.litres,
                  onTap: () => onMetric(_Metric.litres),
                ),
                const SizedBox(width: 6),
                _MetricChip(
                  label: 'km/L',
                  selected: metric == _Metric.kmPerL,
                  onTap: () => onMetric(_Metric.kmPerL),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            height: 200,
            child: Stack(
              children: [
                BarChart(
                  // New chart per period: fl_chart can't animate between
                  // bar sets of different lengths.
                  key: ValueKey(
                    '${buckets.first.span.start}-${buckets.length}-$metric',
                  ),
                  BarChartData(
                    maxY: top,
                    minY: 0,
                    alignment: BarChartAlignment.spaceAround,
                    borderData: FlBorderData(show: false),
                    gridData: FlGridData(
                      drawVerticalLine: false,
                      horizontalInterval: top / 4,
                      getDrawingHorizontalLine: (_) => const FlLine(
                        color: AppColors.surfaceLine,
                        strokeWidth: 1,
                        dashArray: [4, 4],
                      ),
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(),
                      rightTitles: const AxisTitles(),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 40,
                          interval: top / 4,
                          getTitlesWidget: (v, meta) {
                            if (v == meta.max) return const SizedBox();
                            return Text(
                              v >= 10
                                  ? v.toStringAsFixed(0)
                                  : v.toStringAsFixed(1),
                              style: t.labelSmall,
                            );
                          },
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 26,
                          getTitlesWidget: (v, meta) {
                            final i = v.toInt();
                            if (i < 0 || i >= buckets.length) {
                              return const SizedBox();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                buckets[i].label,
                                style: t.labelSmall,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barTouchData: BarTouchData(
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => AppColors.surfaceHigh,
                        getTooltipItem: (group, _, rod, __) {
                          final b = buckets[group.x];
                          final when = _tooltipWhen(b);
                          return BarTooltipItem(
                            '$when\n',
                            t.labelSmall!,
                            children: [
                              TextSpan(
                                text: switch (metric) {
                                  _Metric.cost =>
                                    '$symbol${rod.toY.toStringAsFixed(2)}',
                                  _Metric.litres =>
                                    '${rod.toY.toStringAsFixed(2)} L',
                                  _Metric.kmPerL =>
                                    '${rod.toY.toStringAsFixed(1)} km/L',
                                },
                                style: t.labelLarge,
                              ),
                              if (b.km > 0)
                                TextSpan(
                                  text: '\n${b.km.toStringAsFixed(1)} km',
                                  style: t.labelSmall,
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                    barGroups: [
                      for (var i = 0; i < buckets.length; i++)
                        BarChartGroupData(
                          x: i,
                          barRods: [
                            BarChartRodData(
                              toY: values[i],
                              width: barW,
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(barW / 3),
                              ),
                              gradient: const LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [Color(0xFF6E6E6E), Colors.white],
                              ),
                              backDrawRodData: BackgroundBarChartRodData(
                                show: true,
                                toY: top,
                                color: AppColors.surfaceHigh,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                if (!hasData)
                  Center(
                    child: Text(
                      'No fuel data in this period',
                      style: t.bodyMedium,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _tooltipWhen(FuelBucket b) {
    final s = b.span.start;
    final hours = b.span.end.difference(s).inHours;
    if (hours <= 1) return DateFormat('HH:00').format(s);
    if (hours <= 25) return DateFormat('EEE d MMM').format(s);
    return DateFormat('MMMM').format(s);
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? Colors.white : AppColors.surfaceLine,
            ),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: selected ? Colors.black : AppColors.textMid),
          ),
        ),
      ),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.sum, required this.costs});
  final FuelSummary sum;
  final FuelCosts costs;

  @override
  Widget build(BuildContext context) {
    final best = sum.best?.fuelEfficiencyKmL;
    final worst = sum.worst?.fuelEfficiencyKmL;
    final per100 = costs.trip(100);
    final tiles = <(IconData, String, String, String?)>[
      (Icons.speed_rounded, 'Consumption', _fmt(sum.lPer100km, 2), 'L/100km'),
      (Icons.route_rounded, 'Distance', sum.km.toStringAsFixed(1), 'km'),
      (Icons.water_drop_outlined, 'Per ride', _fmt(sum.litresPerRide, 2), 'L'),
      (
        Icons.timer_outlined,
        'Per riding hour',
        _fmt(sum.litresPerHour, 2),
        'L/h',
      ),
      (Icons.trending_up_rounded, 'Best ride', _fmt(best, 1), 'km/L'),
      (Icons.trending_down_rounded, 'Worst ride', _fmt(worst, 1), 'km/L'),
      (
        Icons.eco_outlined,
        'ECO points',
        sum.hasData ? '${sum.eco}' : '—',
        null,
      ),
      (
        Icons.payments_outlined,
        'Petrol for 100 km',
        per100 == null ? '—' : costs.prices.money(per100),
        null,
      ),
    ];
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: AppSpacing.md,
      crossAxisSpacing: AppSpacing.md,
      childAspectRatio: 1.9,
      children: [
        for (final (icon, label, value, unit) in tiles)
          _Tile(icon: icon, label: label, value: value, unit: unit),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.label,
    required this.value,
    this.unit,
  });
  final IconData icon;
  final String label;
  final String value;
  final String? unit;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppSpacing.brLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppColors.textMid),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.labelSmall,
                ),
              ),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  value,
                  style: AppTypography.figure(AppColors.textHigh, size: 24),
                ),
                if (unit != null) ...[
                  const SizedBox(width: 4),
                  Text(unit!, style: t.labelMedium),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RideRow extends StatelessWidget {
  const _RideRow({required this.ride, required this.costs});
  final Ride ride;
  final FuelCosts costs;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cost = costs.of(ride);
    final about = FuelCosts.measured(ride) ? '' : 'about ';
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: ListTile(
        onTap: () => context.push('/rides/detail', extra: ride),
        title: Text(
          ride.title ?? DateFormat('EEE d MMM · HH:mm').format(ride.startedAt),
        ),
        subtitle: Text(
          '${ride.distanceKm.toStringAsFixed(1)} km, '
          '$about${costs.litres(ride).toStringAsFixed(2)} L',
        ),
        trailing: Text(
          cost == null ? '—' : costs.prices.money(cost),
          style: t.titleMedium,
        ),
      ),
    );
  }
}
