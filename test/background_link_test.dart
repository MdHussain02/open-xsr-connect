import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moto_companion/ble/telemetry.dart';
import 'package:moto_companion/ble/vehicle_link.dart';
import 'package:moto_companion/phone/background_link.dart';

class _Link implements VehicleLink {
  final states = StreamController<LinkStatus>.broadcast(sync: true);
  final connects = <String>[];
  @override
  LinkStatus currentStatus = LinkStatus.disconnected;
  @override
  String? get connectedName => 'YCCU_TEST';
  @override
  Stream<LinkStatus> get status => states.stream;
  @override
  Future<void> connect(DiscoveredVehicle v) async => connects.add(v.id);
  void now(LinkStatus s) => states.add(currentStatus = s);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('xsr/background');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const bike = {'id': 'AA:BB', 'name': 'YCCU_TEST', 'rssi': -60};

  Future<void> fromAndroid(String method, [Object? args]) =>
      messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(MethodCall(method, args)),
        (_) {},
      );

  test('wakes, connects once, and reports the link', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c);
      return c.method == 'start' ? bike : null;
    });
    final link = _Link();
    var shown = 0;
    final woke = await BackgroundLink.instance.start(
      link: link,
      ccuid: 'TEST',
      showDashboard: () => shown++,
    );
    expect(woke?.id, 'AA:BB');
    expect(calls.first.arguments, 'TEST');

    await fromAndroid('bikeSeen', bike);
    expect(link.connects, ['AA:BB']);

    link
      ..now(LinkStatus.connecting)
      ..now(LinkStatus.negotiating);
    await fromAndroid('bikeSeen', bike); // already busy with it
    expect(link.connects, hasLength(1));
    link
      ..now(LinkStatus.connected)
      ..now(LinkStatus.disconnected);
    await pumpEventQueue();
    expect(
      [
        for (final c in calls)
          if (c.method == 'link') (c.arguments as Map)['state'],
      ],
      ['idle', 'connecting', 'connected', 'idle'],
    );

    await fromAndroid('showDashboard');
    expect(shown, 1);
  });
}
