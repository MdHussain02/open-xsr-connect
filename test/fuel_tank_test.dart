import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moto_companion/ble/telemetry.dart';
import 'package:moto_companion/data/ride.dart';
import 'package:moto_companion/features/fuel/fuel_cost.dart';
import 'package:moto_companion/features/fuel/fuel_tank.dart';
import 'package:moto_companion/features/fuel/petrol_price.dart';
import 'package:moto_companion/features/fuel/tank_card.dart';
import 'package:moto_companion/state/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _day = DateTime(2026, 12, 20, 9);

Ride _ride(int hours, double km, [double? litres]) => Ride(
  id: '$hours',
  startedAt: _day.add(Duration(hours: hours)),
  endedAt: _day.add(Duration(hours: hours + 1)),
  distanceKm: km,
  maxSpeedKmh: 0,
  avgSpeedKmh: 0,
  durationSec: 3600,
  points: const [],
  fuelUsedL: litres,
);

FillUp _fill(double? odo, {double? litres, bool full = true, int days = 0}) =>
    FillUp(
      at: _day.add(Duration(days: days)),
      full: full,
      levelL: kTankLitres,
      litres: litres,
      odoKm: odo,
    );

FuelCosts _costs(MileageSource s) =>
    FuelCosts(const PetrolPrices(), Mileage(50, s));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('subtracts rides since the fill-up, not the ones before', () {
    final tank = FuelTank(fills: [_fill(null)]);
    final rides = [_ride(-5, 500), _ride(1, 50), _ride(5, 40, 1)];
    // 1 L from the distance and 1 L from the bike.
    expect(
      fuelLeft(tank, rides, _costs(MileageSource.typical)),
      closeTo(8.4, 0.001),
    );
    // A measured mileage beats the bike's unconfirmed fuel data.
    expect(
      fuelLeft(tank, rides, _costs(MileageSource.fillUps)),
      closeTo(8.6, 0.001),
    );
  });

  test('counts odometer kilometres that were not recorded, once', () {
    final tank = FuelTank(fills: [_fill(4900)], odoKm: 5000);
    final c = _costs(MileageSource.typical);
    expect(fuelLeft(tank, [], c), closeTo(8.4, 0.001));
    expect(fuelLeft(tank, [_ride(1, 60)], c), closeTo(8.4, 0.001));
  });

  test('never goes below empty, and knows nothing without a fill-up', () {
    final c = _costs(MileageSource.typical);
    expect(fuelLeft(FuelTank(fills: [_fill(0.1)], odoKm: 9000), [], c), 0);
    expect(fuelLeft(const FuelTank(odoKm: 9000), [], c), isNull);
  });

  test('works out mileage from full tank to full tank', () {
    final fills = [
      _fill(1000),
      _fill(1200, litres: 3, full: false, days: 3),
      _fill(1400, litres: 5, days: 6),
    ];
    expect(FuelTank(fills: fills).kmPerL, 50);
    // Unknown litres in between: no answer rather than a wrong one.
    fills[1] = _fill(1200, full: false, days: 3);
    expect(FuelTank(fills: fills).kmPerL, isNull);
    expect(FuelTank(fills: [_fill(1000)]).kmPerL, isNull);
  });

  test('takes the odometer from the bike and keeps everything', () async {
    SharedPreferences.setMockInitialValues({});
    final c = FuelTankController();
    await c.fill(full: true);
    await c.sawOdometer(0);
    expect(c.state.odoKm, isNull);
    await c.sawOdometer(4885.3);
    expect(c.state.last!.odoKm, 4885.3);
    await c.sawOdometer(4950);
    expect(c.state.last!.odoKm, 4885.3);
    await c.fill(full: false, litres: 2, leftL: 3);
    expect(c.state.last!.levelL, 5);
    c.dispose();

    final again = FuelTankController();
    await again.undoFill();
    await Future<void>.delayed(Duration.zero);
    expect(again.state.odoKm, 4950);
    expect(again.state.fills, isNotEmpty);
    again.dispose();
  });

  testWidgets('filling up shows a full tank, and Undo takes it back', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ridesProvider.overrideWith((_) => Stream.value(const <Ride>[])),
          telemetryProvider.overrideWith(
            (_) => const Stream<VehicleTelemetry>.empty(),
          ),
          linkStatusProvider.overrideWith((_) => const Stream.empty()),
        ],
        child: const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: TankCard())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('10.4'), findsNothing);
    await tester.tap(find.text('Filled up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'abc');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter kilometres, like 4885'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '4885');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('10.4'), findsOneWidget);
    expect(find.text('468'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('10.4'), findsNothing);
  });
}
