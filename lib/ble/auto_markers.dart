/// Turns live values into log markers ("Engine started", "Rev 3000",
/// "Riding"…), so nobody has to tap them.
class AutoMarkers {
  static const revSteps = [3000, 6000, 9000];
  static const _runningRpm = 300;
  static const _idleMax = 2200;
  static const _idleFor = Duration(seconds: 3);
  static const _ridingKmh = 8.0; // above GPS jitter
  static const _stoppedKmh = 2.0;

  bool? _running;
  bool _riding = false;
  bool _idleMarked = false;
  DateTime? _idleSince;
  final Set<int> _above = {};

  /// Markers caused by this reading (usually none).
  List<String> rpm(int rpm, DateTime now) {
    final out = <String>[];
    final running = rpm > _runningRpm;
    if (running != _running) {
      out.add(switch ((_running, running)) {
        (null, false) => 'Ignition on',
        (null, true) => 'Engine running',
        (_, true) => 'Engine started',
        (_, false) => 'Engine off',
      });
      _running = running;
      _idleSince = null;
      _idleMarked = false;
    }

    if (running && rpm <= _idleMax && !_riding) {
      final since = _idleSince ??= now;
      if (!_idleMarked && now.difference(since) >= _idleFor) {
        _idleMarked = true;
        out.add('Engine idle');
      }
    } else {
      _idleSince = null;
      if (rpm > _idleMax) _idleMarked = false;
    }

    // Revving on the spot only: while riding every gear would add some.
    for (final step in revSteps) {
      if (rpm >= step) {
        if (_above.add(step) && !_riding) out.add('Rev $step');
      } else if (rpm < step - 500) {
        _above.remove(step);
      }
    }
    return out;
  }

  /// Marker caused by this speed, if any.
  String? speed(double kmh) {
    if (!_riding && kmh >= _ridingKmh) {
      _riding = true;
      return 'Riding';
    }
    if (_riding && kmh <= _stoppedKmh) {
      _riding = false;
      return 'Stopped';
    }
    return null;
  }
}
