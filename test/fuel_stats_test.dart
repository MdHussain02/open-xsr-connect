import 'package:flutter_test/flutter_test.dart';
import 'package:moto_companion/data/ride.dart';
import 'package:moto_companion/features/fuel/fuel_stats.dart';

Ride _ride(DateTime at, double km, double? litres, {int eco = 0}) => Ride(
  id: at.toIso8601String(),
  startedAt: at,
  endedAt: at.add(const Duration(minutes: 30)),
  distanceKm: km,
  maxSpeedKmh: 80,
  avgSpeedKmh: 40,
  durationSec: 1800,
  points: const [],
  fuelUsedL: litres,
  ecoPoints: eco,
);

void main() {
  test('periods: week starts Monday, month/year boundaries', () {
    final wed = DateTime(2026, 12, 16, 15);
    final w = FuelCalendar.spanOf(FuelPeriod.week, wed);
    expect(w.start, DateTime(2026, 12, 14));
    expect(w.end, DateTime(2026, 12, 21));
    expect(FuelCalendar.spanOf(FuelPeriod.month, wed).end, DateTime(2027, 1));
    expect(FuelCalendar.spanOf(FuelPeriod.year, wed).start, DateTime(2026));
    expect(
      FuelCalendar.shift(FuelPeriod.month, DateTime(2026, 1, 31), 1),
      DateTime(2026, 2),
    );
    expect(
      FuelCalendar.buckets(FuelPeriod.month, DateTime(2026, 2, 10)).length,
      28,
    );
    expect(FuelCalendar.buckets(FuelPeriod.day, wed).length, 24);
    expect(FuelCalendar.buckets(FuelPeriod.year, wed).length, 12);
  });

  test('summary: mileage uses only rides with fuel data', () {
    final rides = [
      _ride(DateTime(2026, 12, 14, 8), 20, 0.4, eco: 100),
      _ride(DateTime(2026, 12, 15, 9), 30, 0.75, eco: 50),
      _ride(DateTime(2026, 12, 15, 18), 12, null), // GPS-only ride
    ];
    final s = FuelSummary(rides);
    expect(s.litres, closeTo(1.15, 1e-9));
    expect(s.km, 50);
    expect(s.kmAll, 62);
    expect(s.kmPerL, closeTo(50 / 1.15, 1e-9));
    expect(s.lPer100km, closeTo(2.3, 1e-9));
    expect(s.best!.distanceKm, 20); // 50 km/L
    expect(s.worst!.distanceKm, 30); // 40 km/L
    expect(s.eco, 150);
    expect(s.fuelRides.length, 2);
  });

  test('buckets: rides land in the bar of their start time', () {
    final anchor = DateTime(2026, 12, 15);
    final b = FuelCalendar.buckets(FuelPeriod.week, anchor);
    FuelCalendar.fill(b, [
      _ride(DateTime(2026, 12, 14, 8), 20, 0.4),
      _ride(DateTime(2026, 12, 15, 9), 30, 0.75),
      _ride(DateTime(2026, 12, 15, 23, 59), 10, 0.2),
    ]);
    expect(b[0].litres, closeTo(0.4, 1e-9));
    expect(b[1].litres, closeTo(0.95, 1e-9));
    expect(b[1].kmPerL, closeTo(40 / 0.95, 1e-9));
    expect(b[2].litres, 0);
  });
}
