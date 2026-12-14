import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moto_companion/ble/telemetry.dart';
import 'package:moto_companion/simulator/simulated_vehicle_link.dart';

void main() {
  test('simulator: scan → connect → live data → disconnect', () {
    fakeAsync((clock) {
      final link = SimulatedVehicleLink();
      final statuses = <LinkStatus>[];
      final samples = <VehicleTelemetry>[];
      link.status.listen(statuses.add);
      link.telemetry.listen(samples.add);

      List<DiscoveredVehicle>? found;
      link.scan().listen((d) => found = d);
      clock.elapse(const Duration(seconds: 1));
      expect(found!.single.name, 'XSR155 Simulator');
      // Scan must not leave the link "busy" (that disabled Connect).
      expect(link.currentStatus.isBusy, isFalse);

      link.connect(found!.single);
      clock.elapse(const Duration(seconds: 2));
      expect(link.currentStatus, LinkStatus.connected);
      expect(statuses, containsAllInOrder([
        LinkStatus.scanning,
        LinkStatus.disconnected,
        LinkStatus.connecting,
        LinkStatus.negotiating,
        LinkStatus.connected,
      ]));
      expect(samples.length, greaterThan(10)); // live data is flowing

      link.disconnect();
      clock.flushMicrotasks();
      expect(link.currentStatus, LinkStatus.disconnected);
      link.dispose();
    });
  });
}
