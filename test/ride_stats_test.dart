import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moto_companion/ble/telemetry.dart';
import 'package:moto_companion/simulator/simulated_vehicle_link.dart';

void main() {
  for (final seed in [1, 2, 3, 4, 5, 6, 7, 8]) {
    test('simulator gives realistic ride stats (seed $seed)', () {
      fakeAsync((clock) {
        final link = SimulatedVehicleLink(random: Random(seed));
        final samples = <VehicleTelemetry>[];
        link.telemetry.listen(samples.add);
        link.scan().listen((d) => link.connect(d.single));
        clock.elapse(const Duration(minutes: 10));

        const dt = 0.05; // simulator tick
        var km = 0.0, fuel = 0.0, rpm = 0.0, thr = 0.0;
        var nRpm = 0, nThr = 0;
        for (final t in samples) {
          km += t.speedKmh * dt / 3600;
          fuel += (t.fuelRateLph ?? 0) * dt / 3600;
          if (t.rpm > 0) {
            rpm += t.rpm;
            nRpm++;
          }
          if (t.speedKmh > 1) {
            thr += t.throttleDeg ?? 0;
            nThr++;
          }
        }
        final kmL = km / fuel;
        // ignore: avoid_print
        print(
          'km=${km.toStringAsFixed(2)} fuel=${fuel.toStringAsFixed(3)}L '
          'kmL=${kmL.toStringAsFixed(1)} avgRpm=${(rpm / nRpm).round()} '
          'avgThr=${(thr / nThr).toStringAsFixed(1)}°',
        );
        expect(kmL, inInclusiveRange(30, 75));
        expect(thr / nThr, inInclusiveRange(5, 60));
        link.disconnect();
        clock.flushMicrotasks();
        link.dispose();
      });
    });
  }
}
