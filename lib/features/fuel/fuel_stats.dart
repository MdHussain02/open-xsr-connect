import 'package:intl/intl.dart';

import '../../data/ride.dart';

/// Period shown on the fuel page.
enum FuelPeriod {
  day('Day'),
  week('Week'),
  month('Month'),
  year('Year');

  const FuelPeriod(this.label);
  final String label;
}

/// A half-open time span [start, end).
class Span {
  const Span(this.start, this.end);
  final DateTime start;
  final DateTime end;

  bool contains(DateTime t) => !t.isBefore(start) && t.isBefore(end);
}

/// One bar on the chart.
class FuelBucket {
  FuelBucket(this.span, this.label);
  final Span span;

  /// Axis label; empty when this bar gets no label (keeps the axis tidy).
  final String label;
  double litres = 0;
  double km = 0;
  double cost = 0;

  double? get kmPerL => litres > 0.001 ? km / litres : null;
}

/// Totals for a set of rides.
class FuelSummary {
  FuelSummary(List<Ride> rides) {
    for (final r in rides) {
      ridesAll++;
      kmAll += r.distanceKm;
      final f = r.fuelUsedL;
      if (f == null || f <= 0) continue;
      fuelRides.add(r);
      litres += f;
      km += r.distanceKm;
      ridingSec += r.durationSec;
      eco += r.ecoPoints ?? 0;
      final e = r.fuelEfficiencyKmL;
      // Ignore very short rides for best / worst: idling skews them.
      if (e != null && r.distanceKm >= 1) {
        if (best == null || e > best!.fuelEfficiencyKmL!) best = r;
        if (worst == null || e < worst!.fuelEfficiencyKmL!) worst = r;
      }
    }
  }

  /// Rides that recorded fuel use.
  final List<Ride> fuelRides = [];
  int ridesAll = 0;
  double kmAll = 0;
  double litres = 0;

  /// Distance of the rides that recorded fuel (what mileage is based on).
  double km = 0;
  int ridingSec = 0;
  int eco = 0;
  Ride? best;
  Ride? worst;

  bool get hasData => litres > 0.001;
  double? get kmPerL => hasData ? km / litres : null;
  double? get lPer100km => km > 0.01 ? litres / km * 100 : null;
  double? get litresPerHour =>
      ridingSec > 60 ? litres / (ridingSec / 3600) : null;
  double? get litresPerRide =>
      fuelRides.isEmpty ? null : litres / fuelRides.length;
}

/// Calendar maths for the fuel page. Weeks start on Monday.
class FuelCalendar {
  FuelCalendar._();

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

  /// The period of kind [p] that contains [anchor].
  static Span spanOf(FuelPeriod p, DateTime anchor) {
    final d = _day(anchor);
    switch (p) {
      case FuelPeriod.day:
        return Span(d, DateTime(d.year, d.month, d.day + 1));
      case FuelPeriod.week:
        final mon = DateTime(d.year, d.month, d.day - (d.weekday - 1));
        return Span(mon, DateTime(mon.year, mon.month, mon.day + 7));
      case FuelPeriod.month:
        return Span(DateTime(d.year, d.month), DateTime(d.year, d.month + 1));
      case FuelPeriod.year:
        return Span(DateTime(d.year), DateTime(d.year + 1));
    }
  }

  /// Moves [anchor] by [steps] periods (negative = back).
  static DateTime shift(FuelPeriod p, DateTime anchor, int steps) {
    final d = _day(anchor);
    switch (p) {
      case FuelPeriod.day:
        return DateTime(d.year, d.month, d.day + steps);
      case FuelPeriod.week:
        return DateTime(d.year, d.month, d.day + 7 * steps);
      case FuelPeriod.month:
        // Day 1 so e.g. 31 Jan + 1 month doesn't overflow into March.
        return DateTime(d.year, d.month + steps);
      case FuelPeriod.year:
        return DateTime(d.year + steps);
    }
  }

  static String title(FuelPeriod p, DateTime anchor) {
    final s = spanOf(p, anchor);
    switch (p) {
      case FuelPeriod.day:
        return DateFormat('EEE, d MMM yyyy').format(s.start);
      case FuelPeriod.week:
        final last = s.end.subtract(const Duration(days: 1));
        final sameMonth = last.month == s.start.month;
        return sameMonth
            ? '${s.start.day}–${DateFormat('d MMM yyyy').format(last)}'
            : '${DateFormat('d MMM').format(s.start)} – '
                  '${DateFormat('d MMM yyyy').format(last)}';
      case FuelPeriod.month:
        return DateFormat('MMMM yyyy').format(s.start);
      case FuelPeriod.year:
        return '${s.start.year}';
    }
  }

  /// Chart bars: hours of a day, days of a week / month, months of a year.
  static List<FuelBucket> buckets(FuelPeriod p, DateTime anchor) {
    final s = spanOf(p, anchor);
    final out = <FuelBucket>[];
    switch (p) {
      case FuelPeriod.day:
        for (var h = 0; h < 24; h++) {
          final a = DateTime(s.start.year, s.start.month, s.start.day, h);
          out.add(
            FuelBucket(
              Span(a, a.add(const Duration(hours: 1))),
              h % 6 == 0 ? '${h.toString().padLeft(2, '0')}h' : '',
            ),
          );
        }
      case FuelPeriod.week:
        for (var i = 0; i < 7; i++) {
          final a = DateTime(s.start.year, s.start.month, s.start.day + i);
          out.add(
            FuelBucket(
              Span(a, DateTime(a.year, a.month, a.day + 1)),
              DateFormat('E').format(a).substring(0, 2),
            ),
          );
        }
      case FuelPeriod.month:
        var a = s.start;
        while (a.isBefore(s.end)) {
          final next = DateTime(a.year, a.month, a.day + 1);
          final label = (a.day == 1 || a.day % 5 == 0) ? '${a.day}' : '';
          out.add(FuelBucket(Span(a, next), label));
          a = next;
        }
      case FuelPeriod.year:
        for (var m = 1; m <= 12; m++) {
          final a = DateTime(s.start.year, m);
          out.add(
            FuelBucket(
              Span(a, DateTime(a.year, m + 1)),
              DateFormat('MMM').format(a).substring(0, 1),
            ),
          );
        }
    }
    return out;
  }

  /// Rides that started inside [span].
  static List<Ride> ridesIn(List<Ride> rides, Span span) =>
      rides.where((r) => span.contains(r.startedAt)).toList();

  /// Fills [buckets] with the fuel and distance of [rides] (by start time).
  static void fill(List<FuelBucket> buckets, List<Ride> rides) {
    for (final r in rides) {
      final f = r.fuelUsedL;
      if (f == null || f <= 0) continue;
      for (final b in buckets) {
        if (b.span.contains(r.startedAt)) {
          b.litres += f;
          b.km += r.distanceKm;
          break;
        }
      }
    }
  }
}
