import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import 'auto_markers.dart';
import 'ble_log.dart';

/// Logs every bike session by itself: starts when the bike connects, adds
/// markers, and saves to `Downloads/XSR Logger` every few seconds.
class AutoLogger extends ChangeNotifier {
  AutoLogger._();
  static final AutoLogger instance = AutoLogger._();

  static const folder = 'Downloads/XSR Logger';
  static const _ch = MethodChannel('xsr/phone');
  static const _flushEvery = Duration(seconds: 3);

  /// A reconnect within this time carries on in the same file.
  static const _sameSession = Duration(minutes: 5);
  static const _maxPendingChars = 4 * 1024 * 1024;

  /// Name of the current (or last) file, and why saving fails, if it does.
  String? fileName;
  String? error;

  bool _connected = false;
  String? _uri;
  DateTime? _droppedAt;
  AutoMarkers _markers = AutoMarkers();
  final StringBuffer _pending = StringBuffer();
  Timer? _timer;
  Future<void> _writing = Future.value();
  StreamSubscription<Position>? _gps;
  DateTime? _gpsAt;

  void connected() {
    if (_connected) return;
    _connected = true;
    _markers = AutoMarkers();
    final log = BleLog.instance;
    if (!log.recording) log.setRecording(true);

    final now = DateTime.now();
    final dropped = _droppedAt;
    if (fileName == null ||
        dropped == null ||
        now.difference(dropped) > _sameSession) {
      _startFile(now);
    }
    log.onLine = _pending.writeln;
    _timer?.cancel();
    _timer = Timer.periodic(_flushEvery, (_) => flush());
    _startGps();
    flush();
  }

  void _startFile(DateTime now) {
    // Whatever is left of the previous session belongs in its own file.
    flush();
    final ts = now
        .toIso8601String()
        .split('.')
        .first
        .replaceAll(':', '-')
        .replaceAll('T', '_');
    final name = 'xsr_log_$ts.txt';
    _writing = _writing.then((_) => _uri = null);
    fileName = name;
    _pending
      ..writeln('# XSR Connect bike data log $ts')
      ..writeln('# pairing key left out, VIN zeroed')
      ..writeln('# time\tdir\tbytes / note');
    // Include how the connection came up (pairing etc.).
    final from = now.subtract(const Duration(minutes: 2));
    for (final e in BleLog.instance.entries) {
      if (e.time.isAfter(from)) _pending.writeln(e.line);
    }
  }

  void dropped() {
    if (!_connected) return;
    _connected = false;
    _droppedAt = DateTime.now();
    BleLog.instance.marker('Bike disconnected');
    BleLog.instance.onLine = null;
    _timer?.cancel();
    _timer = null;
    _gps?.cancel();
    _gps = null;
    flush();
  }

  /// Call for each reading that has an rpm.
  void reading({required int rpm, required double speedKmh}) {
    if (!_connected) return;
    final now = DateTime.now();
    // GPS decides riding/stopped; the bike's speed byte is the fallback.
    final gpsAt = _gpsAt;
    if (gpsAt == null || now.difference(gpsAt) > const Duration(seconds: 5)) {
      _speed(speedKmh);
    }
    _markers.rpm(rpm, now).forEach(BleLog.instance.marker);
  }

  void _speed(double kmh) {
    final m = _markers.speed(kmh);
    if (m != null) BleLog.instance.marker(m);
  }

  /// Logs the phone's GPS speed (never the position) as a reference for
  /// decoding the bike's own speed. Doesn't ask for permission.
  Future<void> _startGps() async {
    _gpsAt = null;
    try {
      final p = await Geolocator.checkPermission();
      if (p != LocationPermission.always &&
          p != LocationPermission.whileInUse) {
        BleLog.instance.event('gps speed off: no location permission');
        return;
      }
      if (!_connected || _gps != null) return;
      _gps = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
        ),
      ).listen((pos) {
        if (!_connected) return;
        _gpsAt = DateTime.now();
        final kmh = pos.speed * 3.6;
        BleLog.instance.event(
          'gps ${kmh.toStringAsFixed(1)} km/h '
          '±${(pos.speedAccuracy * 3.6).toStringAsFixed(1)}',
        );
        _speed(kmh);
      }, onError: (Object _) {});
    } catch (_) {
      // No GPS here: the log just has no speed reference.
    }
  }

  /// Writes what has been collected since the last call.
  Future<void> flush() {
    if (_pending.isEmpty && _unsaved.isEmpty) return _writing;
    final text = _pending.toString();
    _pending.clear();
    final name = fileName;
    return _writing = _writing.then((_) => _write(name!, text));
  }

  String _unsaved = '';

  Future<void> _write(String name, String text) async {
    final all = _unsaved + text;
    String? problem;
    try {
      final uri = _uri ??= await _ch.invokeMethod<String>('logCreate', name);
      await _ch.invokeMethod<void>('logAppend', {'uri': uri, 'text': all});
      _unsaved = '';
    } catch (e) {
      // Keep the data and try a new file next time (the user may have
      // deleted or moved this one).
      _uri = null;
      _unsaved = all.length > _maxPendingChars
          ? all.substring(all.length - _maxPendingChars)
          : all;
      problem = e is PlatformException ? (e.message ?? e.code) : '$e';
    }
    error = problem;
    // After a disconnect no timer is running: keep trying to save the rest.
    if (problem != null && !_connected) {
      _timer?.cancel();
      _timer = Timer(_flushEvery, flush);
    }
    notifyListeners();
  }
}
