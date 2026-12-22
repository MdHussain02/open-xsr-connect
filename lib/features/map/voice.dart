import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'directions.dart';

/// Speaks with the phone's own voice.
class Voice {
  const Voice();
  static const _channel = MethodChannel('xsr/voice');

  /// False when the phone has no working voice.
  Future<bool> speak(String text) async {
    try {
      return await _channel.invokeMethod<bool>('speak', text) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } catch (_) {
      /* nothing was speaking */
    }
  }
}

/// Decides what to say and when: each turn once well ahead, and once just
/// before it. The faster the rider, the earlier.
class VoiceGuide {
  VoiceGuide(this.plan, {this.walking = false});
  final RoutePlan plan;
  final bool walking;

  RouteStep? _step;
  bool _toldAhead = false;
  bool _toldNow = false;

  /// What to say at the start, on a new route, or when asked again.
  String now(RouteProgress p) {
    final (step, left) = _turns(p).first;
    _step = step;
    _toldAhead = true;
    _toldNow = false;
    return _ahead(step, left);
  }

  /// What to say at this point of the ride, if anything.
  String? next(RouteProgress p, {required double metersPerSecond}) {
    final turns = _turns(p);
    final (step, left) = turns.first;
    if (!identical(step, _step)) {
      _step = step;
      _toldAhead = false;
      _toldNow = false;
    }
    final v = metersPerSecond;
    final near = walking ? 20.0 : (v * 6).clamp(40.0, 180.0);
    final far = walking ? 80.0 : (v * 25).clamp(250.0, 800.0);

    if (left <= near && !_toldNow) {
      _toldAhead = _toldNow = true;
      // Arriving is announced when it happens.
      if (step.type == 'arrive') return null;
      final after = turns.length > 1 ? turns[1] : null;
      final quick =
          after != null && after.$1.type != 'arrive' && after.$2 - left < near;
      return quick
          ? '${_action(step)}, then ${_lower(_action(after.$1, road: false))}'
          : _action(step);
    }
    if (left <= far && !_toldAhead) {
      _toldAhead = true;
      // Too close to say it twice.
      if (left < near * 1.6) _toldNow = true;
      return _ahead(step, left);
    }
    return null;
  }

  /// The turns still to come that need the rider to do something. Always ends
  /// with the destination.
  List<(RouteStep, double)> _turns(RouteProgress p) {
    final all = plan.stepsAhead(p);
    final turns = [
      for (final t in all)
        if (_worthSaying(t.$1)) t,
    ];
    return turns.isEmpty ? [(plan.steps.last, plan.metersLeft(p))] : turns;
  }

  static bool _worthSaying(RouteStep s) => switch (s.type) {
    'new name' || 'exit roundabout' || 'exit rotary' => false,
    'continue' || 'turn' => s.modifier != 'straight' && s.modifier.isNotEmpty,
    _ => true,
  };

  static String _ahead(RouteStep s, double left) {
    final what = s.type == 'arrive'
        ? 'you will reach your destination'
        : _lower(_action(s));
    return 'In ${spokenDistance(left)}, $what';
  }

  static String _action(RouteStep s, {bool road = true}) => RouteStep(
    type: s.type,
    modifier: s.modifier,
    // Some roads list several numbers: one is enough to hear.
    road: road ? s.road.split(';').first.trim() : '',
    exit: s.exit,
    alongM: s.alongM,
  ).text;

  static String _lower(String s) => s[0].toLowerCase() + s.substring(1);
}

String spokenDistance(double m) {
  if (m < 950) {
    final step = m < 100 ? 10 : 50;
    return '${math.max(10, (m / step).round() * step)} metres';
  }
  final km = (m / 100).round() / 10;
  if (km == 1) return '1 kilometre';
  final whole = km >= 10 || km == km.roundToDouble();
  return '${whole ? km.round() : km} kilometres';
}
