import 'package:flutter_test/flutter_test.dart';
import 'package:moto_companion/ble/telemetry.dart';
import 'package:moto_companion/ble/telemetry_map.dart';
import 'package:moto_companion/ble/motocon_codec.dart';

List<int> _hex(String s) =>
    [for (final b in s.split(' ')) int.parse(b, radix: 16)];

/// Group data captured from the XSR155 on 2026-12-17.
void main() {
  final map = TelemetryMapStore.instance.map; // built-in by default

  List<int> local(String g0001) => MotoConCodec.frame(0x55, [
    MotoConCodec.group(0x0001, _hex(g0001)),
    MotoConCodec.group(0x0048, _hex('00 00 be d5')),
  ], 0);

  test('engine idling', () {
    final v = map.decode(local(
      '06 5d 00 05 20 00 c0 22 00 00 00 05 00 1d 58 3b 7f 00 cb 80 80 00 89 '
      '00 00 00 02 45 00 7e 85 80 80',
    ));
    final t = TelemetryKeys.apply(VehicleTelemetry.zero, v);
    expect(t.rpm, 1629);
    expect(t.engineOn, isTrue);
    expect(t.speedKmh, 0);
    expect(t.coolantTempC, 58);
    expect(t.ambientTempC, 29);
    expect(t.odometerKm, closeTo(4885.3, 1e-9));
  });

  test('ignition on, engine off', () {
    final v = map.decode(local(
      '00 00 00 00 28 00 00 23 01 00 00 10 00 1d 60 49 00 00 cb 80 80 00 8b '
      '00 00 00 00 ff 00 80 85 80 80',
    ));
    final t = TelemetryKeys.apply(VehicleTelemetry.zero, v);
    expect(t.rpm, 0);
    expect(t.engineOn, isFalse);
    expect(t.odometerKm, closeTo(4885.3, 1e-9));
  });

  test('idle fuel flow', () {
    final f = MotoConCodec.frame(0x56, [
      MotoConCodec.group(0x020A, [0, 0]),
      MotoConCodec.group(0x023E, [0, 9]),
    ], 0);
    final t = TelemetryKeys.apply(VehicleTelemetry.zero, map.decode(f));
    expect(t.fuelRateLph, closeTo(0.324, 1e-9));
  });

  test('values the bike does not send stay unknown', () {
    const t = VehicleTelemetry.zero;
    expect(t.fuelPercent, isNull);
    expect(t.batteryVolts, isNull);
    expect(t.gearLabel, '–');
  });
}
