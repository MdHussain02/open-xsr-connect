import 'dart:async';
import 'dart:math';

import '../ble/telemetry.dart';
import '../ble/vehicle_frame.dart';
import '../ble/vehicle_link.dart';

/// An in-app "bike" that behaves like a real one over the [VehicleLink]
/// interface, so the whole app can be used and demoed without hardware.
///
/// It models a 155 cc single with XSR155-style gearing: engine RPM is derived
/// from road speed through the gearbox, so RPM climbs through each gear and
/// drops on every upshift. Each ride cycle idles in neutral, launches, revs
/// through the gears (usually past the 7,000 rpm VVA point), cruises,
/// engine-brakes down the box and stops or rolls back on the throttle.
///
/// All data is fake and labelled as such (device name "… Simulator").
class SimulatedVehicleLink implements VehicleLink {
  SimulatedVehicleLink({Random? random}) : _rng = random ?? Random();

  final _statusCtrl = StreamController<LinkStatus>.broadcast();
  final _telemetryCtrl = StreamController<VehicleTelemetry>.broadcast();
  final Random _rng;

  static const _tickMs = 50; // 20 Hz → smooth needle
  static const _dt = _tickMs / 1000.0;

  // Drivetrain (XSR155-style). Overall ratio = primary × final × gear.
  static const _primary = 3.042;
  static const _final = 47 / 14;
  static const _gears = [0.0, 2.833, 1.875, 1.364, 1.143, 0.957, 0.840];
  static const _wheelCircM = 1.88; // 140/70-17 rear
  static const _idleRpm = 1450.0;
  static const _limiterRpm = 12000.0;
  static const _vvaRpm = 7000.0;
  static const _tankL = 10.4;
  static const _fullThrottleDeg = 78.0;

  Timer? _ticker;
  LinkStatus _status = LinkStatus.disconnected;
  VehicleTelemetry _t = const VehicleTelemetry(
    fuelPercent: 82,
    coolantTempC: 62,
    ambientTempC: 24,
    odometerKm: 12874,
    batteryVolts: 12.6,
  );

  // Ride model state.
  _Phase _phase = _Phase.idle;
  double _phaseLeft = 2; // seconds left in timed phases
  double _speed = 0; // km/h
  double _rpm = 0;
  int _gear = 0;
  double _throttle = 0;
  double _shiftRpm = 9000;
  int _topGear = 5;
  double _shiftCut = 0; // seconds of throttle cut during an upshift
  double _stopAt = 0; // brake down to this speed, then re-accelerate
  double _clock = 0;
  int _pulls = 0;
  double _topGearTime = 0;
  bool _spirited = false; // this pull: commute (false) or wring it out (true)
  double _cruiseThrottle = 0.1;

  static const _device = DiscoveredVehicle(
    id: 'SIM-0001',
    name: 'XSR155 Simulator',
    rssi: -44,
    simulated: true,
  );

  @override
  Stream<LinkStatus> get status => _statusCtrl.stream;
  @override
  Stream<VehicleTelemetry> get telemetry => _telemetryCtrl.stream;
  @override
  LinkStatus get currentStatus => _status;
  @override
  String? get connectedName => _status.isConnected ? _device.name : null;

  void _setStatus(LinkStatus s) {
    _status = s;
    if (!_statusCtrl.isClosed) _statusCtrl.add(s);
  }

  @override
  Stream<List<DiscoveredVehicle>> scan() async* {
    _setStatus(LinkStatus.scanning);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    yield [_device];
    // The simulated "scan" finishes immediately: leave the scanning state,
    // otherwise the UI treats the link as busy.
    if (_status == LinkStatus.scanning) _setStatus(LinkStatus.disconnected);
  }

  @override
  Future<void> connect(DiscoveredVehicle vehicle) async {
    _setStatus(LinkStatus.connecting);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    _setStatus(LinkStatus.negotiating);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    _phase = _Phase.idle;
    _phaseLeft = 1.5;
    _pulls = 0;
    _rpm = _idleRpm;
    _setStatus(LinkStatus.connected);
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: _tickMs), _tick);
  }

  // ---------------------------------------------------------------------------
  // Physics
  // ---------------------------------------------------------------------------

  double _overall(int g) => _primary * _final * _gears[g];

  /// Engine RPM when the clutch is fully engaged in gear [g] at [kmh].
  double _wheelRpm(double kmh, int g) =>
      kmh / 3.6 / _wheelCircM * 60 * _overall(g);

  /// Relative torque (0..~1.1) — soft low down, strong from ~7k with VVA.
  double _torque(double rpm) {
    if (rpm < 3000) return 0.55;
    if (rpm < 7000) return 0.55 + (rpm - 3000) / 4000 * 0.4;
    if (rpm < 10500) return 1.0 + (rpm >= _vvaRpm ? 0.08 : 0);
    return max(0.4, 1.08 - (rpm - 10500) / 1500 * 0.6);
  }

  double _rand(double a, double b) => a + _rng.nextDouble() * (b - a);

  /// Mostly relaxed commuting; about one pull in three is a hard run
  /// through the gears into VVA territory.
  void _startAccelerating() {
    _phase = _Phase.accelerate;
    // The first pull after connecting always shows off the VVA lamp.
    _spirited = _pulls++ == 0 || _rng.nextDouble() < 0.3;
    _shiftRpm = _nextShiftRpm();
    _topGear = _spirited ? 3 + _rng.nextInt(4) : 4 + _rng.nextInt(3);
    if (_gear == 0) _gear = 1;
  }

  double _nextShiftRpm() =>
      _spirited ? _rand(7500, 11500) : _rand(4200, 6200);

  void _tick(Timer _) {
    _clock += _dt;

    switch (_phase) {
      case _Phase.idle:
        _gear = 0;
        _speed = 0;
        _throttle = 0;
        _phaseLeft -= _dt;
        if (_phaseLeft <= 0) _startAccelerating();

      case _Phase.accelerate:
        _throttle = _shiftCut > 0
            ? 0.0
            : (_spirited ? _rand(0.82, 1.0) : _rand(0.22, 0.4));
        if (_shiftCut > 0) _shiftCut -= _dt;
        // In top gear, drag can stop the revs ever reaching the shift point;
        // don't hold full throttle forever — settle into a cruise.
        if (_gear >= _topGear) _topGearTime += _dt;
        if (_shiftCut <= 0 && (_rpm >= _shiftRpm || _topGearTime > 5)) {
          if (_gear < _topGear) {
            _gear++;
            _shiftCut = 0.12;
            _shiftRpm = _nextShiftRpm();
          } else {
            _phase = _Phase.cruise;
            _topGearTime = 0;
            _phaseLeft = _spirited ? _rand(2.5, 6) : _rand(8, 25);
            _cruiseThrottle = _rand(0.07, 0.14);
          }
        }

      case _Phase.cruise:
        // Hold speed with a little throttle wobble.
        _throttle = _cruiseThrottle + sin(_clock * 1.7) * 0.02;
        _phaseLeft -= _dt;
        if (_phaseLeft <= 0) {
          _phase = _Phase.brake;
          // Sometimes slow down and pull away again instead of stopping.
          _stopAt = _rng.nextDouble() < 0.45 ? _rand(25, 50) : 0;
        }

      case _Phase.brake:
        _throttle = 0;
        // Downshift as revs fall (blip keeps it smooth).
        if (_gear > 1 && _rpm < 3400) _gear--;
        if (_stopAt > 0 && _speed <= _stopAt) {
          _startAccelerating();
        } else if (_speed < 3) {
          _phase = _Phase.idle;
          _phaseLeft = _rand(1.5, 3.5);
        }
    }

    // Longitudinal dynamics (km/h per second).
    final drag = 0.00036 * _speed * _speed + 0.25;
    double accel;
    if (_phase == _Phase.cruise) {
      accel = 0;
    } else if (_phase == _Phase.brake) {
      accel = -(_stopAt > 0 ? 6.0 : 9.0) - drag;
    } else if (_gear > 0) {
      final gearFactor = pow(_gears[_gear] / _gears[1], 0.85).toDouble();
      accel = _throttle * 15.5 * gearFactor * _torque(_rpm) - drag;
      if (_rpm >= _limiterRpm) accel = min(accel, 0);
    } else {
      accel = 0;
    }
    _speed = (_speed + accel * _dt).clamp(0.0, 150.0);

    // Engine speed: from the wheels when in gear; clutch slip at launch.
    double targetRpm;
    if (_gear == 0) {
      targetRpm = _idleRpm + sin(_clock * 9) * 35;
    } else {
      targetRpm = _wheelRpm(_speed, _gear);
      if (_gear == 1 && _speed < 14) {
        targetRpm = max(targetRpm, _idleRpm + _throttle * 3600);
      }
      targetRpm = max(targetRpm, _idleRpm * 0.95);
    }
    // Revs respond quickly but not instantly (flywheel inertia).
    _rpm += (targetRpm - _rpm) * 0.45;
    final rpmOut = (_rpm + (_rng.nextDouble() - 0.5) * 40)
        .clamp(0.0, _limiterRpm + 150)
        .round();

    final distKm = _speed * _dt / 3600;
    final load = _rpm / _limiterRpm;
    // Fuel flow ≈ 0.2 L/h at idle, ~1 L/h cruising, ~3.5 L/h flat out
    // (about 45–55 km/L in mixed riding, like the real 155).
    final fuelLph = 0.2 + 0.25 * (_rpm / 1000) * (0.3 + _throttle);
    _t = _t.copyWith(
      speedKmh: _speed,
      rpm: rpmOut,
      gear: _gear,
      coolantTempC: _t.coolantTempC +
          ((68 + load * 30 - (_speed / 150) * 8) - _t.coolantTempC) * 0.004,
      fuelPercent: ((_t.fuelPercent ?? 0) - fuelLph * _dt / 3600 / _tankL * 100)
          .clamp(0, 100),
      throttleDeg: _throttle * _fullThrottleDeg,
      fuelRateLph: fuelLph,
      odometerKm: _t.odometerKm + distKm,
      tripKm: _t.tripKm + distKm,
      batteryVolts: (_rpm > 2200 ? 13.9 : 13.2) + sin(_clock / 4) * 0.08,
      ambientTempC: 24 + sin(_clock / 60) * 0.6,
      engineOn: true,
      at: DateTime.now(),
    );
    if (!_telemetryCtrl.isClosed) _telemetryCtrl.add(_t);
  }

  @override
  Future<void> send(VehicleCommand command) async {
    // Simulator acknowledges silently.
  }

  /// Last phone slots received (what a real meter would be displaying).
  final Map<String, List<int>> phoneSlots = {};

  @override
  Future<void> setPhoneSlots(Map<String, List<int>> slots) async {
    phoneSlots.addAll(slots);
  }

  @override
  Future<void> disconnect() async {
    _ticker?.cancel();
    _ticker = null;
    _speed = 0;
    _rpm = 0;
    _gear = 0;
    _t = _t.copyWith(speedKmh: 0, rpm: 0, gear: 0, engineOn: false,
        throttleDeg: 0, fuelRateLph: 0);
    if (!_telemetryCtrl.isClosed) _telemetryCtrl.add(_t);
    _setStatus(LinkStatus.disconnected);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _statusCtrl.close();
    _telemetryCtrl.close();
  }
}

enum _Phase { idle, accelerate, cruise, brake }
