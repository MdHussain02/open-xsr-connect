import 'package:flutter_test/flutter_test.dart';
import 'package:moto_companion/ble/motocon_codec.dart';
import 'package:moto_companion/ble/telemetry.dart';
import 'package:moto_companion/ble/telemetry_map.dart';

void main() {
  // Same shape as Yamaha's MappingFile_<model>.json.
  const json = '''
  { "FormatVersion": 2,
    "DataGroup": {
      "LocalRecord": [
        {"ServiceID":"0x02000001","StartByte":"6B","ID":"0101","Length":16,
         "IdBytePosition":2,"StartBit":0,"Format":"UI16",
         "FactorTop":1,"FactorBottom":1,"Offset":0},
        {"ServiceID":"0x02000002","StartByte":"0x6B","ID":"0x101","Length":8,
         "IdBytePosition":3,"StartBit":0,"Format":"UI8",
         "FactorTop":1,"FactorBottom":1,"Offset":0},
        {"ServiceID":"0x02000005","StartByte":"6B","ID":"0102","Length":8,
         "IdBytePosition":1,"StartBit":0,"Format":"SI8",
         "FactorTop":1,"FactorBottom":1,"Offset":-40},
        {"ServiceID":"0x02000004","StartByte":"6B","ID":"0102","Length":12,
         "StartBit":12,"Format":"D",
         "FactorTop":1,"FactorBottom":10,"Offset":0}
      ],
      "CAN": [
        {"ServiceID":"0x0300000E","StartByte":"6C","ID":"0210","Length":16,
         "IdBytePosition":2,"StartBit":0,"Format":"D",
         "FactorTop":1,"FactorBottom":1000,"Offset":0}
      ] } }''';

  final map = TelemetryMap.parse(json);

  test('worked example from the protocol notes', () {
    final f = [0x6B, 0x01, 0x01, 0x01, 0x03, 0x0F, 0xA0, 0x64, 0x00, 0x7C];
    expect(MotoConCodec.checksumOk(f), isTrue);
    final v = map.decode(f);
    expect(v['0x02000001'], 4000);
    expect(v['0x02000002'], 100);
  });

  test('offsets, signed bytes and StartBit mode', () {
    // Group 0102: byte1 = 0x1E (30 → 30−40 = −10 °C as SI8),
    // StartBit 12 → bits from byte index 1 (high nibble) then byte 0:
    // data = [0x1E, 0x25, 0x80] → raw = (0x1E << 4) | (0x25 >> 4) = 482.
    final f = MotoConCodec.frame(0x6B, [
      MotoConCodec.group(0x0102, [0x1E, 0x25, 0x80]),
    ], 3);
    final v = map.decode(f);
    expect(v['0x02000005'], -10);
    expect(v['0x02000004'], closeTo(48.2, 1e-9));
  });

  test('CAN group of all FE is invalid; other frames are ignored', () {
    final bad = MotoConCodec.frame(0x6C, [
      MotoConCodec.group(0x0210, [0xFE, 0xFE]),
    ], 0);
    expect(map.decode(bad), isEmpty);
    final ok = MotoConCodec.frame(0x6C, [
      MotoConCodec.group(0x0210, [0x01, 0xF4]),
    ], 0);
    expect(map.decode(ok)['0x0300000E'], closeTo(0.5, 1e-9));
    final corrupt = [...ok]..[4] ^= 1;
    expect(map.decode(corrupt), isEmpty); // checksum fails
  });

  test('decoded values land in VehicleTelemetry', () {
    final t = TelemetryKeys.apply(const VehicleTelemetry(), {
      '0x02000001': 4000,
      '0x02000002': 62,
      '0x0300000E': 0.5,
    });
    expect(t.rpm, 4000);
    expect(t.speedKmh, 62);
    expect(t.engineOn, isTrue);
    expect(t.fuelRateLph, closeTo(1.8, 1e-9));
  });

  test('SCCU1 frames (0x55 local, 0x56 CAN) decode the same way', () {
    final m = TelemetryMap.parse('''[
      {"ServiceID":"0x02000001","StartByte":"55","ID":"0101","Length":16,
       "IdBytePosition":2,"StartBit":0,"Format":"UI16"},
      {"ServiceID":"0x0300000E","StartByte":"56","ID":"0210","Length":8,
       "IdBytePosition":1,"StartBit":0,"Format":"D"}]''');
    final f = MotoConCodec.frame(0x55, [MotoConCodec.group(0x0101, [0x1F, 0x40])], 0);
    expect(m.decode(f)['0x02000001'], 8000);
    final can = MotoConCodec.frame(0x56, [MotoConCodec.group(0x0210, [0xFE])], 0);
    expect(m.decode(can), isEmpty);
    expect(TelemetryMap.dataStarts, containsAll([0x55, 0x56, 0x5B]));
  });
}
