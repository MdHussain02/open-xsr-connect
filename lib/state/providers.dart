import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:latlong2/latlong.dart';
import 'package:sembast/sembast.dart';
import 'package:uuid/uuid.dart';

import '../ble/reactive_ble_vehicle_link.dart';
import '../ble/telemetry.dart';
import '../ble/vehicle_link.dart';
import '../core/router/app_router.dart';
import '../data/ride.dart';
import '../data/ride_repository.dart';
import '../phone/background_link.dart';
import '../phone/pairing_store.dart';

// ---------------------------------------------------------------------------
// Database / rides
// ---------------------------------------------------------------------------

/// Overridden in main() with the opened database.
final databaseProvider = Provider<Database>(
  (ref) => throw UnimplementedError('databaseProvider must be overridden'),
);

final rideRepositoryProvider = Provider<RideRepository>(
  (ref) => RideRepository(ref.watch(databaseProvider)),
);

final ridesProvider = StreamProvider<List<Ride>>(
  (ref) => ref.watch(rideRepositoryProvider).watchAll(),
);

// ---------------------------------------------------------------------------
// Vehicle link
// ---------------------------------------------------------------------------

enum MeterAuth { unknown, accepted, refused }

class VehicleLinkController extends StateNotifier<VehicleLink> {
  factory VehicleLinkController() {
    late final VehicleLinkController c;
    return c = VehicleLinkController._(
      ReactiveBleVehicleLink(
        credentials: PairingStore.load,
        onAuthResult: (ccuid, ok) {
          c.meterAuth = ok ? MeterAuth.accepted : MeterAuth.refused;
          if (ok) PairingStore.markBonded(ccuid);
        },
      ),
    );
  }

  VehicleLinkController._(super.link);

  /// Connects to the bike advertising
  /// `YCCU_<ccuid>`. Without a [ccuid], connects when exactly one bike is
  /// in range. Returns the connected bike's name, or null on timeout.
  Future<String?> connectToBike({
    String? ccuid,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final link = state;
    if (link.currentStatus == LinkStatus.connected) {
      final name = link.connectedName ?? '';
      if (ccuid == null || name.endsWith(ccuid)) return name;
      await link.disconnect();
    }
    final done = Completer<DiscoveredVehicle?>();
    final quiet = Timer(timeout, () {
      if (!done.isCompleted) done.complete(null);
    });
    // Without an id, wait a moment so a second bike nearby can show up.
    Timer? settle;
    final sub = link.scan().listen((found) {
      if (done.isCompleted) return;
      if (ccuid != null) {
        for (final v in found) {
          if (v.name.toUpperCase().endsWith(ccuid.toUpperCase())) {
            done.complete(v);
            return;
          }
        }
      } else if (found.length == 1) {
        settle ??= Timer(const Duration(seconds: 3), () {
          if (!done.isCompleted) done.complete(found.single);
        });
      } else {
        settle?.cancel();
      }
    }, onError: (Object _) {
      if (!done.isCompleted) done.complete(null);
    });
    final bike = await done.future;
    quiet.cancel();
    settle?.cancel();
    await sub.cancel();
    if (bike == null || !mounted || !identical(state, link)) return null;
    await link.connect(bike);
    return bike.name;
  }

  /// Result of the meter's authentication on the current connection.
  MeterAuth meterAuth = MeterAuth.unknown;

  @override
  void dispose() {
    state.dispose();
    super.dispose();
  }
}

/// On launch, quietly reconnects to the bike saved from its label — only if
/// Bluetooth permission was already granted (never prompts at start-up).
/// Also starts waiting for the bike in the background.
final autoReconnectProvider = FutureProvider<String?>((ref) async {
  final ccuid = await PairingStore.bikeCcuid();
  final link = ref.read(vehicleLinkProvider);
  final woke = await BackgroundLink.instance.start(
    link: link,
    ccuid: ccuid,
    showDashboard: () => appRouter.go('/dashboard'),
  );
  if (woke != null) {
    await link.connect(woke);
    return woke.name;
  }
  if (ccuid == null) return null;
  if (!await Permission.bluetoothConnect.isGranted ||
      !await Permission.bluetoothScan.isGranted) {
    return null;
  }
  return ref
      .read(vehicleLinkProvider.notifier)
      .connectToBike(ccuid: ccuid, timeout: const Duration(seconds: 30));
});

final vehicleLinkProvider =
    StateNotifierProvider<VehicleLinkController, VehicleLink>(
  (ref) => VehicleLinkController(),
);

/// Current connection status (seeded with the link's current value).
final linkStatusProvider = StreamProvider<LinkStatus>((ref) async* {
  final link = ref.watch(vehicleLinkProvider);
  yield link.currentStatus;
  yield* link.status;
});

/// Live telemetry stream.
final telemetryProvider = StreamProvider<VehicleTelemetry>((ref) {
  final link = ref.watch(vehicleLinkProvider);
  return link.telemetry;
});

/// Passes [search] on and ends it as soon as nobody watches any more.
/// Riverpod only pauses a stream it was given, which left the search running.
Stream<T> searchUntilLeft<T>(Ref ref, Stream<T> search) {
  final out = StreamController<T>();
  final sub = search.listen(out.add, onError: out.addError, onDone: out.close);
  ref.onDispose(() {
    sub.cancel();
    out.close();
  });
  return out.stream;
}

/// Rolling list of vehicles discovered while scanning.
final scanProvider = StreamProvider.autoDispose<List<DiscoveredVehicle>>((ref) {
  return searchUntilLeft(ref, ref.watch(vehicleLinkProvider).scan());
});

// ---------------------------------------------------------------------------
// Ride recorder
// ---------------------------------------------------------------------------

class RideRecording {
  RideRecording({
    required this.startedAt,
    required this.distanceKm,
    required this.maxSpeedKmh,
    required this.currentSpeedKmh,
    required this.pointCount,
    required this.gpsActive,
  });

  final DateTime startedAt;
  final double distanceKm;
  final double maxSpeedKmh;
  final double currentSpeedKmh;
  final int pointCount;
  final bool gpsActive;

  Duration get elapsed => DateTime.now().difference(startedAt);
}

class RideRecorderController extends StateNotifier<RideRecording?> {
  RideRecorderController(this._ref) : super(null);

  final Ref _ref;
  static const _distance = Distance();
  final _uuid = const Uuid();

  StreamSubscription<VehicleTelemetry>? _teleSub;
  StreamSubscription<Position>? _posSub;

  DateTime? _start;
  double _distKm = 0;
  double _max = 0;
  double _cur = 0;
  bool _gps = false;
  final List<RidePoint> _points = [];
  RidePoint? _lastPoint;

  // Engine data integrated from bike telemetry.
  DateTime? _lastSampleAt;
  double _teleKm = 0;
  double _fuelL = 0;
  bool _sawFuel = false;
  double _rpmSum = 0;
  int _rpmN = 0;
  double _thrSum = 0;
  int _thrN = 0;
  double _ecoKm = 0;

  /// ECO zone: smooth, low-rev riding. Points are awarded per km ridden in it.
  static const ecoMaxRpm = 5500;
  static const ecoMaxThrottleDeg = 25.0;
  static const ecoPointsPerKm = 12;

  /// Telemetry distance when connected to the bike, else GPS distance.
  double get _bestKm => _teleKm > 0.01 ? _teleKm : _distKm;

  void _integrate(VehicleTelemetry t) {
    final now = t.at ?? DateTime.now();
    final prev = _lastSampleAt;
    _lastSampleAt = now;
    if (prev == null) return;
    final dt = now.difference(prev).inMicroseconds / 1e6;
    if (dt <= 0 || dt > 2) return; // gap: don't integrate across it

    final km = t.speedKmh * dt / 3600;
    _teleKm += km;
    if (t.fuelRateLph != null) {
      _sawFuel = true;
      _fuelL += t.fuelRateLph! * dt / 3600;
    }
    if (t.engineOn && t.rpm > 0) {
      _rpmSum += t.rpm;
      _rpmN++;
    }
    final thr = t.throttleDeg;
    if (thr != null && t.speedKmh > 1) {
      _thrSum += thr;
      _thrN++;
    }
    if (t.speedKmh > 1 &&
        t.rpm <= ecoMaxRpm &&
        (thr == null || thr <= ecoMaxThrottleDeg)) {
      _ecoKm += km;
    }
  }

  bool get isRecording => state != null;

  Future<void> start() async {
    if (state != null) return;
    _start = DateTime.now();
    _distKm = 0;
    _max = 0;
    _cur = 0;
    _gps = false;
    _points.clear();
    _lastPoint = null;
    _lastSampleAt = null;
    _teleKm = 0;
    _fuelL = 0;
    _sawFuel = false;
    _rpmSum = 0;
    _rpmN = 0;
    _thrSum = 0;
    _thrN = 0;
    _ecoKm = 0;

    final link = _ref.read(vehicleLinkProvider);
    _teleSub = link.telemetry.listen((t) {
      _integrate(t);
      _cur = t.speedKmh;
      if (t.speedKmh > _max) _max = t.speedKmh;
      _emit();
    });

    await _startGps();
    _emit();
  }

  Future<void> _startGps() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return;
      }
      _gps = true;
      _posSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          distanceFilter: 4,
        ),
      ).listen((pos) {
        final p = RidePoint(pos.latitude, pos.longitude, speedKmh: _cur);
        if (_lastPoint != null) {
          _distKm += _distance.as(
                LengthUnit.Meter,
                _lastPoint!.latLng,
                p.latLng,
              ) /
              1000.0;
        }
        _lastPoint = p;
        _points.add(p);
        _emit();
      });
    } catch (_) {
      _gps = false;
    }
  }

  void _emit() {
    if (_start == null) return;
    state = RideRecording(
      startedAt: _start!,
      distanceKm: _bestKm,
      maxSpeedKmh: _max,
      currentSpeedKmh: _cur,
      pointCount: _points.length,
      gpsActive: _gps,
    );
  }

  /// Stops recording, persists the ride, and returns it.
  Future<Ride?> stop() async {
    final started = _start;
    if (started == null) return null;
    await _teleSub?.cancel();
    await _posSub?.cancel();
    _teleSub = null;
    _posSub = null;

    final ended = DateTime.now();
    final durationSec = ended.difference(started).inSeconds;
    final hours = durationSec / 3600.0;
    final km = _bestKm;
    final avg = hours > 0 ? km / hours : 0.0;

    final ride = Ride(
      id: _uuid.v4(),
      startedAt: started,
      endedAt: ended,
      distanceKm: km,
      maxSpeedKmh: _max,
      avgSpeedKmh: avg,
      durationSec: durationSec,
      points: List.of(_points),
      fuelUsedL: _sawFuel ? _fuelL : null,
      avgRpm: _rpmN > 0 ? (_rpmSum / _rpmN).round() : null,
      avgThrottleDeg: _thrN > 0 ? _thrSum / _thrN : null,
      ecoPoints: _rpmN > 0 ? (_ecoKm * ecoPointsPerKm).round() : null,
    );

    // Only keep rides that actually went somewhere or lasted a bit.
    if (durationSec >= 10) {
      await _ref.read(rideRepositoryProvider).save(ride);
    }
    _start = null;
    state = null;
    return ride;
  }
}

final rideRecorderProvider =
    StateNotifierProvider<RideRecorderController, RideRecording?>(
  (ref) => RideRecorderController(ref),
);
