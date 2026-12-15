import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';

import 'ble_constants.dart';
import 'ble_log.dart';
import 'motocon_codec.dart';
import 'telemetry.dart';
import 'telemetry_map.dart';
import 'vehicle_frame.dart';
import 'vehicle_link.dart';

/// The owner's pairing details for the meter's authentication step.
class MotoConCredentials {
  const MotoConCredentials({
    required this.passKey,
    required this.phoneUuid,
    required this.newBonding,
  });
  final String passKey; // 6 characters, from the owner's registration
  final String phoneUuid; // 32 characters, stable per phone
  final bool newBonding; // first time this phone pairs with this bike
}

typedef CredentialsLoader = Future<MotoConCredentials?> Function(String ccuid);
typedef AuthCallback = void Function(String ccuid, bool accepted);

/// Real BLE link over the Nordic UART Service using flutter_reactive_ble.
class ReactiveBleVehicleLink implements VehicleLink {
  ReactiveBleVehicleLink({
    FlutterReactiveBle? ble,
    this.credentials,
    this.onAuthResult,
  }) : _ble = ble ?? FlutterReactiveBle();

  final FlutterReactiveBle _ble;
  final CredentialsLoader? credentials;
  final AuthCallback? onAuthResult;

  // Meter (phone → bike) state.
  String? _ccuid;
  CcuGeneration _gen = CcuGeneration.unknown;
  MeterPhoneState? _meter;
  int _mtu = 23;
  int _authCounter = 0;
  bool _authed = false;
  final List<Timer> _periodic = [];

  /// Bike generation (from the advertised name).
  CcuGeneration get generation => _gen;

  /// True once the meter accepted our authentication.
  bool get meterAuthenticated => _authed;

  final _statusCtrl = StreamController<LinkStatus>.broadcast();
  final _telemetryCtrl = StreamController<VehicleTelemetry>.broadcast();

  StreamSubscription<DiscoveredDevice>? _scanSub;
  StreamSubscription<ConnectionStateUpdate>? _connSub;
  StreamSubscription<List<int>>? _notifySub;

  final Map<String, DiscoveredVehicle> _found = {};
  LinkStatus _status = LinkStatus.disconnected;
  String? _connectedId;
  String? _connectedName;
  VehicleTelemetry _last = VehicleTelemetry.zero;

  @override
  Stream<LinkStatus> get status => _statusCtrl.stream;
  @override
  Stream<VehicleTelemetry> get telemetry => _telemetryCtrl.stream;
  @override
  LinkStatus get currentStatus => _status;
  @override
  String? get connectedName => _connectedName;

  void _setStatus(LinkStatus s) {
    _status = s;
    if (!_statusCtrl.isClosed) _statusCtrl.add(s);
  }

  Uuid get _svc => Uuid.parse(BleConstants.nusService);
  Uuid get _rx => Uuid.parse(BleConstants.nusRx);
  Uuid get _tx => Uuid.parse(BleConstants.nusTx);

  @override
  Stream<List<DiscoveredVehicle>> scan() {
    final controller = StreamController<List<DiscoveredVehicle>>();
    _found.clear();
    _setStatus(LinkStatus.scanning);

    // The stock app finds bikes by their advertised name (YCCU_<ccuid>),
    // so don't rely on the service UUID being in the advertisement.
    _scanSub = _ble.scanForDevices(
      withServices: const [],
      scanMode: ScanMode.lowLatency,
    ).listen(
      (d) {
        final isBike = d.name.startsWith('YCCU_') ||
            d.name.startsWith('YSCCU_') ||
            d.serviceUuids.contains(_svc);
        if (!isBike) return;
        final name = d.name.isEmpty ? 'Vehicle ${d.id.substring(0, 4)}' : d.name;
        _found[d.id] = DiscoveredVehicle(id: d.id, name: name, rssi: d.rssi);
        if (!controller.isClosed) {
          controller.add(_found.values.toList()
            ..sort((a, b) => b.rssi.compareTo(a.rssi)));
        }
      },
      onError: (Object e) {
        if (!controller.isClosed) controller.addError(e);
        _setStatus(LinkStatus.error);
      },
    );

    controller.onCancel = () {
      _scanSub?.cancel();
      if (_status == LinkStatus.scanning) _setStatus(LinkStatus.disconnected);
    };
    return controller.stream;
  }

  @override
  Future<void> connect(DiscoveredVehicle vehicle) async {
    await _scanSub?.cancel();
    _setStatus(LinkStatus.connecting);
    _connectedId = vehicle.id;
    _connectedName = vehicle.name;
    _ccuid = MotoConCodec.ccuidFromName(vehicle.name);
    _gen = MotoConCodec.generationOf(_ccuid);
    _meter = MeterPhoneState(_gen);
    _authed = false;

    _connSub = _ble
        .connectToDevice(
          id: vehicle.id,
          connectionTimeout: const Duration(seconds: 15),
        )
        .listen((update) async {
      switch (update.connectionState) {
        case DeviceConnectionState.connected:
          BleLog.instance.event('connected ${vehicle.name}');
          await _onConnected(vehicle.id);
        case DeviceConnectionState.disconnected:
          BleLog.instance.event('disconnected');
          _authed = false;
          _stopPeriodic();
          _setStatus(LinkStatus.disconnected);
        default:
          break;
      }
    }, onError: (Object _) => _setStatus(LinkStatus.error));
  }

  Future<void> _onConnected(String id) async {
    _setStatus(LinkStatus.negotiating);
    try {
      _mtu = await _ble.requestMtu(deviceId: id, mtu: BleConstants.requestedMtu);
      BleLog.instance.event('mtu $_mtu');
    } catch (_) {
      // Some stacks reject a custom MTU; continue at the default.
    }
    final txChar =
        QualifiedCharacteristic(serviceId: _svc, characteristicId: _tx, deviceId: id);
    _notifySub = _ble.subscribeToCharacteristic(txChar).listen((data) {
      BleLog.instance.inbound(data);
      final auth = MotoConCodec.authResult(data);
      if (auth != null) {
        _onAuth(auth);
        return;
      }
      // Live ride data, decoded with the map from Settings → Bike data
      // log: SCCU2 0x6A common / 0x6B local / 0x6C CAN, SCCU1 0x5B / 0x55
      // / 0x56 (the XSR155 is SCCU1).
      if (data.isNotEmpty && TelemetryMap.dataStarts.contains(data[0])) {
        final map = TelemetryMapStore.instance.map;
        if (map != null) {
          final v = map.decode(data);
          if (v.isNotEmpty) {
            _last = TelemetryKeys.apply(_last, v);
            if (!_telemetryCtrl.isClosed) _telemetryCtrl.add(_last);
          }
        }
        return;
      }
      final t = tryDecodeTelemetry(data, _last);
      if (t != null) {
        _last = t;
        if (!_telemetryCtrl.isClosed) _telemetryCtrl.add(t);
      }
    }, onError: (Object _) {});
    _setStatus(LinkStatus.connected);
    await _authenticate();
  }

  // ---------------------------------------------------------------- meter

  Future<void> _authenticate() async {
    final ccuid = _ccuid;
    if (ccuid == null || credentials == null) return;
    final c = await credentials!(ccuid);
    if (c == null || c.passKey.length != 6 || c.phoneUuid.length != 32) return;
    await _writeRaw(MotoConCodec.authentication(
      ccuid: ccuid,
      passKey: c.passKey,
      phoneUuid: c.phoneUuid,
      newBonding: c.newBonding,
      counter: _authCounter,
    ));
    _authCounter = (_authCounter + 1) & 0xFF;
  }

  void _onAuth(bool accepted) {
    BleLog.instance.event(accepted ? 'auth accepted' : 'auth rejected');
    if (_ccuid != null) onAuthResult?.call(_ccuid!, accepted);
    if (!accepted || _authed) return;
    _authed = true;
    _startPeriodic();
  }

  /// Same cadence as the stock app: SCCU2/EV TelMessage 1 s + Media 2 s;
  /// SCCU1 CAN 058A + 058B every 1 s.
  void _startPeriodic() {
    _stopPeriodic();
    final m = _meter;
    if (m == null) return;
    void every(int ms, int delayMs, Uint8List Function() build) {
      Timer(Duration(milliseconds: delayMs), () {
        if (!_authed) return;
        _writeRaw(build());
        _periodic.add(Timer.periodic(
          Duration(milliseconds: ms),
          (_) => _writeRaw(build()),
        ));
      });
    }

    switch (_gen) {
      case CcuGeneration.sccu2:
      case CcuGeneration.sccu2ev:
        every(1000, 50, m.nextTelMessage);
        every(2000, 250, () => m.nextMedia(DateTime.now()));
      case CcuGeneration.sccu1:
        every(1000, 0, () => m.nextCan058A(DateTime.now()));
        every(1000, 100, m.nextCan058B);
      case CcuGeneration.unknown:
        break;
    }
  }

  void _stopPeriodic() {
    for (final t in _periodic) {
      t.cancel();
    }
    _periodic.clear();
  }

  @override
  Future<void> setPhoneSlots(Map<String, List<int>> slots) async {
    _meter?.set(slots);
  }

  Future<void> _writeRaw(Uint8List bytes) async {
    final id = _connectedId;
    if (id == null || _status != LinkStatus.connected) return;
    // The stock app drops frames that don't fit one packet (no chunking).
    if (bytes.length > _mtu - 3) return;
    final rxChar = QualifiedCharacteristic(
        serviceId: _svc, characteristicId: _rx, deviceId: id);
    try {
      await _ble.writeCharacteristicWithoutResponse(rxChar, value: bytes);
      BleLog.instance.outbound(bytes);
    } catch (_) {}
  }

  @override
  Future<void> send(VehicleCommand command) async {
    final id = _connectedId;
    if (id == null || _status != LinkStatus.connected) return;
    final rxChar =
        QualifiedCharacteristic(serviceId: _svc, characteristicId: _rx, deviceId: id);
    await _ble.writeCharacteristicWithoutResponse(
      rxChar,
      value: command.toFrame().encode(),
    );
  }

  @override
  Future<void> disconnect() async {
    _authed = false;
    _stopPeriodic();
    await _notifySub?.cancel();
    await _connSub?.cancel();
    _notifySub = null;
    _connSub = null;
    _connectedId = null;
    _connectedName = null;
    _setStatus(LinkStatus.disconnected);
  }

  @override
  void dispose() {
    _stopPeriodic();
    _scanSub?.cancel();
    _notifySub?.cancel();
    _connSub?.cancel();
    _statusCtrl.close();
    _telemetryCtrl.close();
  }
}
