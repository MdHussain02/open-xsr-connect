import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ble/telemetry.dart';
import '../ble/vehicle_link.dart';

/// Talks to Android's BikeService, which waits for the bike while the app is
/// closed, wakes the app when the bike shows up, and opens the dashboard.
///
/// Android only: elsewhere every call does nothing.
class BackgroundLink {
  BackgroundLink._();
  static final instance = BackgroundLink._();

  static const _ch = MethodChannel('xsr/background');

  bool get supported => defaultTargetPlatform == TargetPlatform.android;

  StreamSubscription<LinkStatus>? _statusSub;

  Future<T?> _call<T>(String method, [Object? args]) async {
    if (!supported) return null;
    try {
      return await _ch.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null; // tests
    }
  }

  /// Hooks [link] up to the service and starts it for the bike with [ccuid].
  /// Returns the bike that woke the app, if that is why it is running.
  Future<DiscoveredVehicle?> start({
    required VehicleLink link,
    required String? ccuid,
    required VoidCallback showDashboard,
  }) async {
    if (!supported) return null;
    _ch.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'bikeSeen':
          final bike = _bike(call.arguments);
          final s = link.currentStatus;
          // A search or a connection under way finds the bike by itself.
          if (bike != null &&
              (s == LinkStatus.disconnected || s == LinkStatus.error)) {
            await link.connect(bike);
          }
        case 'showDashboard':
          showDashboard();
      }
    });
    final woke = _bike(await _call<Object>('start', ccuid));
    String? told;
    void tell(LinkStatus s) {
      final state = switch (s) {
        LinkStatus.connected => 'connected',
        LinkStatus.connecting || LinkStatus.negotiating => 'connecting',
        _ => 'idle',
      };
      if (state == told) return;
      told = state;
      _call<void>('link', {'state': state, 'name': link.connectedName});
    }

    await _statusSub?.cancel();
    _statusSub = link.status.listen(tell);
    tell(link.currentStatus);
    return woke;
  }

  static DiscoveredVehicle? _bike(Object? m) => m is! Map
      ? null
      : DiscoveredVehicle(
          id: m['id'] as String,
          name: m['name'] as String,
          rssi: m['rssi'] as int,
        );

  Future<bool> isEnabled() async => await _call<bool>('isEnabled') ?? false;
  Future<void> setEnabled(bool on) => _call('setEnabled', on);

  /// Some phone makers stop apps from starting by themselves until the rider
  /// allows it on the maker's own page.
  Future<bool> hasAutostartPage() async =>
      await _call<bool>('hasAutostartPage') ?? false;
  Future<void> openAutostartPage() => _call('openAutostartPage');
}

/// Whether the app connects to the bike by itself, even when closed.
class AutoConnectController extends StateNotifier<bool> {
  AutoConnectController() : super(true) {
    BackgroundLink.instance.isEnabled().then((on) {
      if (mounted) state = on;
    });
  }

  Future<void> set(bool on) async {
    state = on;
    await BackgroundLink.instance.setEnabled(on);
  }
}

final autoConnectProvider = StateNotifierProvider<AutoConnectController, bool>(
  (ref) => AutoConnectController(),
);
