import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moto_companion/ble/telemetry.dart';
import 'package:moto_companion/simulator/simulated_vehicle_link.dart';

void main() {
  test('simulated bike revs through the gears past VVA, within 13k', () {
    fakeAsync((clock) {
      final link = SimulatedVehicleLink(random: Random(7));
      final samples = <VehicleTelemetry>[];
      link.telemetry.listen(samples.add);

      List<DiscoveredVehicle>? devices;
      link.scan().first.then((d) => devices = d);
      clock.elapse(const Duration(seconds: 1));
      link.connect(devices!.first);
      clock.elapse(const Duration(minutes: 6)); // a 6-minute virtual ride
      link.disconnect();
      clock.flushMicrotasks();
      link.dispose();

      final rpms = samples.map((s) => s.rpm).toList();
      final maxRpm = rpms.reduce(max);
      final vva = rpms.where((r) => r >= 7000).length / rpms.length;
      final gears = samples.map((s) => s.gear).toSet().toList()..sort();
      final maxSpeed = samples.map((s) => s.speedKmh).reduce(max);
      var vvaOnEvents = 0;
      for (var i = 1; i < rpms.length; i++) {
        if (rpms[i - 1] < 7000 && rpms[i] >= 7000) vvaOnEvents++;
      }
      // ignore: avoid_print
      print('samples=${samples.length} maxRpm=$maxRpm '
          'vvaTime=${(vva * 100).toStringAsFixed(1)}% '
          'vvaOnEvents=$vvaOnEvents gears=$gears '
          'maxSpeed=${maxSpeed.toStringAsFixed(1)} '
          'minRunningRpm=${rpms.where((r) => r > 0).reduce(min)}');

      expect(samples.length, greaterThan(6000)); // ~20 Hz
      expect(maxRpm, lessThanOrEqualTo(13000));
      expect(maxRpm, greaterThan(10000));
      expect(vvaOnEvents, greaterThanOrEqualTo(2));
      expect(gears, containsAll([0, 1, 2, 3]));
      expect(samples.last.rpm, 0); // disconnect resets the gauge
    });
  });
}
