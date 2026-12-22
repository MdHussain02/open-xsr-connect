import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/net/fetch_json.dart';

/// A place to go to.
class Place {
  const Place({required this.name, required this.detail, required this.at});
  final String name;
  final String detail;
  final LatLng at;

  static Place fromNominatim(Map<String, dynamic> j) {
    final full = j['display_name'] as String;
    final parts = full.split(', ');
    final given = j['name'] as String? ?? '';
    final name = given.isEmpty ? parts.first : given;
    return Place(
      name: name,
      detail: parts.where((p) => p != name).take(3).join(', '),
      at: LatLng(
        double.parse(j['lat'] as String),
        double.parse(j['lon'] as String),
      ),
    );
  }
}

/// One turn of a route.
class RouteStep {
  const RouteStep({
    required this.type,
    required this.modifier,
    required this.road,
    required this.exit,
    required this.alongM,
  });
  final String type;
  final String modifier;
  final String road;
  final int? exit;

  /// Where the turn is, in metres from the start.
  final double alongM;

  String get text {
    final onto = road.isEmpty ? '' : ' onto $road';
    switch (type) {
      case 'arrive':
        return 'Arrive at your destination';
      case 'depart':
        return road.isEmpty ? 'Start riding' : 'Start on $road';
      case 'roundabout' || 'rotary':
        return exit == null
            ? 'Enter the roundabout'
            : 'At the roundabout, take exit $exit$onto';
      case 'exit roundabout' || 'exit rotary':
        return 'Leave the roundabout$onto';
      case 'merge':
        return 'Merge$onto';
      case 'on ramp':
        return 'Take the ramp$onto';
      case 'off ramp':
        return 'Take the exit$onto';
      case 'fork':
        return modifier.contains('left')
            ? 'Keep left$onto'
            : modifier.contains('right')
            ? 'Keep right$onto'
            : 'Go straight$onto';
    }
    return switch (modifier) {
      'uturn' => 'Make a U-turn$onto',
      'left' || 'right' => 'Turn $modifier$onto',
      'slight left' || 'slight right' => 'Bear ${modifier.substring(7)}$onto',
      'sharp left' ||
      'sharp right' => 'Turn sharp ${modifier.substring(6)}$onto',
      _ => 'Go straight$onto',
    };
  }

  IconData get icon => switch ((type, modifier)) {
    ('arrive', _) => Icons.flag_rounded,
    ('roundabout' || 'rotary', _) => Icons.roundabout_left_rounded,
    ('fork', final m) when m.contains('left') => Icons.fork_left_rounded,
    ('fork', final m) when m.contains('right') => Icons.fork_right_rounded,
    ('merge', _) => Icons.merge_rounded,
    (_, 'uturn') => Icons.u_turn_left_rounded,
    (_, 'left') => Icons.turn_left_rounded,
    (_, 'right') => Icons.turn_right_rounded,
    (_, 'slight left') => Icons.turn_slight_left_rounded,
    (_, 'slight right') => Icons.turn_slight_right_rounded,
    (_, 'sharp left') => Icons.turn_sharp_left_rounded,
    (_, 'sharp right') => Icons.turn_sharp_right_rounded,
    _ => Icons.straight_rounded,
  };
}

/// Where the rider is on a route.
class RouteProgress {
  const RouteProgress({
    required this.segment,
    required this.at,
    required this.bearing,
    required this.doneM,
    required this.offM,
  });

  /// Index of the route point just behind the rider.
  final int segment;

  /// The closest spot on the route, and the road's direction there.
  final LatLng at;
  final double bearing;
  final double doneM;

  /// How far the rider is from the route.
  final double offM;
}

class RoutePlan {
  RoutePlan({
    required this.points,
    required this.steps,
    required this.meters,
    required this.seconds,
  }) : _along = _lengths(points);

  final List<LatLng> points;
  final List<RouteStep> steps;
  final double meters;
  final double seconds;
  final List<double> _along; // meters from the start to each point

  static RoutePlan fromOsrm(Map<String, dynamic> j) {
    final route = (j['routes'] as List).first as Map<String, dynamic>;
    final coords =
        (route['geometry'] as Map<String, dynamic>)['coordinates'] as List;
    final steps = <RouteStep>[];
    var along = 0.0;
    for (final leg in route['legs'] as List) {
      for (final s in (leg as Map<String, dynamic>)['steps'] as List) {
        final step = s as Map<String, dynamic>;
        final m = step['maneuver'] as Map<String, dynamic>;
        final name = step['name'] as String? ?? '';
        steps.add(
          RouteStep(
            type: m['type'] as String,
            modifier: m['modifier'] as String? ?? '',
            road: name.isEmpty ? step['ref'] as String? ?? '' : name,
            exit: m['exit'] as int?,
            alongM: along,
          ),
        );
        along += (step['distance'] as num).toDouble();
      }
    }
    return RoutePlan(
      points: [
        for (final c in coords)
          LatLng(((c as List)[1] as num).toDouble(), (c[0] as num).toDouble()),
      ],
      steps: steps,
      meters: (route['distance'] as num).toDouble(),
      seconds: (route['duration'] as num).toDouble(),
    );
  }

  static (double, double) _flat(LatLng o, LatLng p) => (
    (p.longitude - o.longitude) * 111320 * math.cos(o.latitudeInRad),
    (p.latitude - o.latitude) * 110574,
  );

  static List<double> _lengths(List<LatLng> pts) {
    final out = [0.0];
    for (var i = 1; i < pts.length; i++) {
      final (x, y) = _flat(pts[i - 1], pts[i]);
      out.add(out.last + math.sqrt(x * x + y * y));
    }
    return out;
  }

  /// Finds [here] on the route. Looks near [last] first, so a road that is
  /// used twice doesn't make the guidance jump ahead.
  RouteProgress progressAt(LatLng here, {RouteProgress? last}) {
    if (last != null) {
      final near = _closest(here, last.doneM - 100, last.doneM + 1500);
      if (near != null && near.offM < 50) return near;
    }
    return _closest(here, 0, double.infinity)!;
  }

  RouteProgress? _closest(LatLng here, double fromM, double toM) {
    RouteProgress? best;
    for (var i = 0; i + 1 < points.length; i++) {
      if (_along[i + 1] < fromM || _along[i] > toM) continue;
      final (ax, ay) = _flat(here, points[i]);
      final (bx, by) = _flat(here, points[i + 1]);
      final dx = bx - ax, dy = by - ay;
      final len2 = dx * dx + dy * dy;
      if (len2 == 0) continue;
      final t = (-(ax * dx + ay * dy) / len2).clamp(0.0, 1.0);
      final x = ax + dx * t, y = ay + dy * t;
      final off = math.sqrt(x * x + y * y);
      if (best != null && off >= best.offM) continue;
      final a = points[i], b = points[i + 1];
      best = RouteProgress(
        segment: i,
        at: LatLng(
          a.latitude + (b.latitude - a.latitude) * t,
          a.longitude + (b.longitude - a.longitude) * t,
        ),
        bearing: (math.atan2(dx, dy) * 180 / math.pi + 360) % 360,
        doneM: _along[i] + math.sqrt(len2) * t,
        offM: off,
      );
    }
    return best;
  }

  double _scaled(double alongM) =>
      meters <= 0 ? alongM : alongM * _along.last / meters;

  /// The next turn, and how far away it is.
  (RouteStep, double) nextStep(RouteProgress p) {
    final ahead = stepsAhead(p);
    return ahead.isEmpty ? (steps.last, metersLeft(p)) : ahead.first;
  }

  /// All turns still to come, with their distances.
  List<(RouteStep, double)> stepsAhead(RouteProgress p) => [
    for (final s in steps.skip(1))
      if (_scaled(s.alongM) - p.doneM > 8) (s, _scaled(s.alongM) - p.doneM),
  ];

  double metersLeft(RouteProgress p) => math.max(0, _along.last - p.doneM);

  double secondsLeft(RouteProgress p) =>
      _along.last <= 0 ? 0 : seconds * metersLeft(p) / _along.last;
}

String distanceText(double m) {
  if (m < 1000) return '${math.max(0, (m / 10).round() * 10)} m';
  return '${(m / 1000).toStringAsFixed(m < 100000 ? 1 : 0)} km';
}

String durationText(double seconds) {
  final min = math.max(1, (seconds / 60).round());
  return min < 60 ? '$min min' : '${min ~/ 60} h ${min % 60} min';
}

/// Place search and routes from OpenStreetMap's free public services. Only
/// called when the rider asks: they don't allow search-as-you-type.
class DirectionsApi {
  const DirectionsApi();

  /// Searches the whole world, preferring places around [near].
  Future<List<Place>> search(String query, {LatLng? near}) async {
    final list = await fetchJson(
      Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': query,
        'format': 'jsonv2',
        'limit': '6',
        // A wide box, so the rider's exact position isn't sent.
        if (near != null) 'viewbox': _around(near),
      }),
    );
    return [
      for (final j in list as List)
        Place.fromNominatim(j as Map<String, dynamic>),
    ];
  }

  static String _around(LatLng p) {
    final lat = p.latitude.roundToDouble(), lng = p.longitude.roundToDouble();
    return '${lng - 1.5},${lat + 1.5},${lng + 1.5},${lat - 1.5}';
  }

  Future<RoutePlan> route(
    LatLng from,
    LatLng to, {
    bool walking = false,
  }) async {
    final profile = walking ? 'routed-foot' : 'routed-car';
    final j = await fetchJson(
      Uri.https(
        'routing.openstreetmap.de',
        '/$profile/route/v1/driving/${from.longitude},${from.latitude};'
            '${to.longitude},${to.latitude}',
        {'overview': 'full', 'geometries': 'geojson', 'steps': 'true'},
      ),
    );
    return RoutePlan.fromOsrm(j as Map<String, dynamic>);
  }
}
