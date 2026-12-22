import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moto_companion/ble/auto_logger.dart';
import 'package:moto_companion/ble/auto_markers.dart';
import 'package:moto_companion/ble/ble_log.dart';
import 'package:moto_companion/ble/motocon_codec.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('markers follow the engine and the speed', () {
    final m = AutoMarkers();
    final out = <String>[];
    var t = DateTime(2026);
    void rpm(int v, int seconds) {
      for (var i = 0; i < seconds * 10; i++) {
        out.addAll(m.rpm(v, t));
        t = t.add(const Duration(milliseconds: 100));
      }
    }

    void kmh(double v) {
      final s = m.speed(v);
      if (s != null) out.add(s);
    }

    rpm(0, 2);
    rpm(1500, 5);
    rpm(3100, 1);
    rpm(2900, 1); // small dip: not a new rev
    rpm(6200, 1);
    rpm(1500, 5);
    kmh(5); // GPS jitter
    kmh(30);
    rpm(6500, 2); // riding: no rev markers
    kmh(0);
    rpm(0, 1);
    expect(out, [
      'Ignition on',
      'Engine started',
      'Engine idle',
      'Rev 3000',
      'Rev 6000',
      'Engine idle',
      'Riding',
      'Stopped',
      'Engine off',
    ]);
  });

  test('log lines leave out the pairing key and the VIN', () {
    final auth = MotoConCodec.authentication(
      ccuid: '00000000000000',
      passKey: 'SECRET',
      phoneUuid: '0' * 32,
      newBonding: false,
      counter: 0,
    );
    final out = BleLogEntry(DateTime(2026), BleDir.outbound, auth).line;
    expect(out, endsWith('AA (auth, hidden)'));

    final info = MotoConCodec.frame(0x5B, [
      MotoConCodec.group(0xF190, List.filled(17, 0x41)),
      MotoConCodec.group(0xF1A2, [0x04, 0xA0]),
    ], 0);
    final line = BleLogEntry(DateTime(2026), BleDir.inbound, info).line;
    expect(line, isNot(contains('41 41')));
    final bytes = [
      for (final b in line.split('\t').last.split(' '))
        int.parse(b, radix: 16),
    ];
    expect(MotoConCodec.checksumOk(bytes), isTrue);
    expect(BleLog.split(bytes).last.$2, [0x04, 0xA0]);
  });

  test('a session is saved by itself, survives a failed write, and a quick '
      'reconnect uses the same file', () async {
    final files = <String, String>{};
    var fail = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('xsr/phone'), (c) async {
          if (fail) throw PlatformException(code: 'log', message: 'full');
          if (c.method == 'logCreate') {
            // Like Android: a second file of the same name gets a new uri.
            final uri = '${c.arguments}#${files.length}';
            files[uri] = '';
            return uri;
          }
          final a = c.arguments as Map;
          files[a['uri'] as String] = files[a['uri']]! + (a['text'] as String);
          return null;
        });
    final log = BleLog.instance..clear();
    final auto = AutoLogger.instance;

    log.event('connected BIKE');
    auto.connected();
    expect(log.recording, isTrue);
    auto.reading(rpm: 0, speedKmh: 0);
    await auto.flush();
    expect(files, hasLength(1));
    expect(auto.error, isNull);

    fail = true;
    log.inbound([1, 2, 3]);
    await auto.flush();
    expect(auto.error, 'full');
    auto.dropped();
    await auto.flush();
    fail = false;
    await auto.flush(); // nothing new, but the failed text is retried
    expect(files.values.join(), contains('Bike disconnected'));
    auto.connected();
    log.event('again');
    await auto.flush();
    expect(auto.error, isNull);

    final all = files.values.join();
    for (final s in [
      'connected BIKE',
      'Ignition on',
      '01 02 03',
      'Bike disconnected',
      'again',
    ]) {
      expect(s.allMatches(all), hasLength(1), reason: s);
    }
    auto.dropped();
    log.setRecording(false);
  });
}
