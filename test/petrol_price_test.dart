import 'package:flutter_test/flutter_test.dart';
import 'package:moto_companion/data/ride.dart';
import 'package:moto_companion/features/fuel/fuel_cost.dart';
import 'package:moto_companion/features/fuel/fuel_stats.dart';
import 'package:moto_companion/features/fuel/petrol_price.dart';
import 'package:shared_preferences/shared_preferences.dart';

Ride _ride(DateTime at, double km, [double? litres]) => Ride(
  id: '$at',
  startedAt: at,
  endedAt: at,
  distanceKm: km,
  maxSpeedKmh: 0,
  avgSpeedKmh: 0,
  durationSec: 600,
  points: const [],
  fuelUsedL: litres,
);

void main() {
  const official = {
    '2026-12-01': 107.0,
    '2026-12-10': 108.0,
    '2026-12-20': 109.5,
  };

  test('follows official changes from the price at the pump', () {
    const p = PetrolPrices(official: official, pump: {'2026-12-10': 114.6});
    expect(p.on(DateTime(2026, 12, 10)), closeTo(114.6, 0.001));
    expect(p.on(DateTime(2026, 12, 22)), closeTo(116.1, 0.001));
    expect(p.on(DateTime(2026, 12, 3)), closeTo(113.6, 0.001));
  });

  test('works with only official prices, only a pump price, or nothing', () {
    expect(
      const PetrolPrices(official: official).on(DateTime(2026, 12, 15)),
      108,
    );
    expect(
      const PetrolPrices(pump: {'2026-12-10': 114.6})
          .on(DateTime(2026, 12, 22)),
      114.6,
    );
    expect(
      const PetrolPrices(
        official: official,
        pump: {'2026-12-10': 114.6},
        follow: false,
      ).on(DateTime(2026, 12, 22)),
      114.6,
    );
    expect(const PetrolPrices().today, isNull);
  });

  test('reads the service\'s answer and drops impossible prices', () {
    final got = parseOfficialPrices({
      'data': [
        {
          'date': '2026-12-21',
          'petrol': {'chennai': 107.77},
        },
        {
          'date': '2026-12-22',
          'petrol': {'chennai': 0},
        },
      ],
    }, PriceCity.chennai);
    expect(got, {'2026-12-21': 107.77});
  });

  test('picks the closest city', () {
    expect(PriceCity.nearest(10.5, 76.2), PriceCity.chennai);
    expect(PriceCity.nearest(18.5, 73.9), PriceCity.mumbai);
  });

  test('each ride costs the price of its own day', () {
    const costs = FuelCosts(
      PetrolPrices(official: official),
      Mileage(50, MileageSource.rider),
    );
    final rides = [
      _ride(DateTime(2026, 12, 1, 9), 40, 1), // 1 L from the bike
      _ride(DateTime(2026, 12, 20, 9), 100), // 2 L from the distance
    ];
    expect(costs.sum(rides), closeTo(107 + 2 * 109.5, 0.001));
  });

  test('uses the real mileage once there is enough riding', () {
    final day = DateTime(2026, 12, 1);
    expect(Mileage.of([], null).source, MileageSource.typical);
    expect(Mileage.of([_ride(day, 5, 0.1)], null).kmPerL, kTypicalKmPerL);
    expect(Mileage.of([_ride(day, 100, 2)], null).kmPerL, 50);
    expect(Mileage.of([_ride(day, 100, 0.1)], null).kmPerL, kTypicalKmPerL);
    expect(Mileage.of([_ride(day, 100, 2)], 42).kmPerL, 42);
  });

  test('forecasts a running month but not a finished one', () {
    const c = FuelCosts(PetrolPrices(), Mileage(45, MileageSource.typical));
    final dec = FuelCalendar.spanOf(FuelPeriod.month, DateTime(2026, 12, 1));
    expect(c.forecast(310, dec, DateTime(2026, 12, 16, 12)), closeTo(620, 1));
    expect(c.forecast(310, dec, DateTime(2027, 1, 5)), isNull);
    expect(c.forecast(310, dec, DateTime(2026, 12, 2)), isNull);
  });

  test('keeps the old price setting and fetches once a day', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({'fuel_price_per_l': 114.6});
    var calls = 0;
    final c = PetrolPriceController(
      fetch: (city, from, to) async {
        calls++;
        return {dayKey(DateTime.now()): 107.77};
      },
    );
    await c.refresh();
    await c.refresh();
    expect(calls, 1);
    expect(c.state.today, closeTo(114.6, 0.001));
    c.dispose();
  });
}
