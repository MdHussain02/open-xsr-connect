import 'package:flutter_test/flutter_test.dart';
import 'package:moto_companion/ble/ble_log.dart';
import 'package:moto_companion/ble/motocon_codec.dart';

void main() {
  test('frames split into groups keyed start·id', () {
    final f = MotoConCodec.frame(0x6B, [
      MotoConCodec.group(0x0101, [0x0F, 0xA0, 0x64]),
      MotoConCodec.group(0x0002, [7]),
    ], 0);
    final g = BleLog.split(f);
    expect(g.map((e) => e.$1), ['6B·0101', '6B·0002']);
    expect(g.first.$2, [0x0F, 0xA0, 0x64]);
    // Bad checksum: kept whole under the start byte.
    expect(BleLog.split([0x6B, 0x00, 0x99, 0x00]).single.$1, '6B');
  });

  test('stats track changing bytes and ranges; recording gates the log', () {
    final log = BleLog.instance..clear();
    List<int> fr(int v) => MotoConCodec.frame(0x6B, [
      MotoConCodec.group(0x0101, [1, v]),
    ], 0);
    log.inbound(fr(10));
    expect(log.entries, isEmpty); // not recording: stats only
    log.setRecording(true);
    log.inbound(fr(30));
    log.inbound(fr(20));
    final s = log.stats['6B·0101']!;
    expect(s.count, 3);
    expect(s.changes, [0, 2]);
    expect(s.lo[1], 10);
    expect(s.hi[1], 30);
    log.marker('idle');
    expect(log.entries.where((e) => e.dir == BleDir.inbound).length, 2);
    expect(log.entries.last.note, 'idle');
    log.setRecording(false);
  });
}
