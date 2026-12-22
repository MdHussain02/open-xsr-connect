import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:moto_companion/features/map/compass.dart';
import 'package:moto_companion/features/map/directions.dart';

void main() {
  // 1 km east, then 1 km north, near the equator.
  const deg = 1000 / 111320, degN = 1000 / 110574;
  final plan = RoutePlan.fromOsrm({
    'routes': [
      {
        'distance': 2000.0,
        'duration': 200.0,
        'geometry': {
          'coordinates': [
            [0.0, 0.0],
            [deg, 0.0],
            [deg, degN],
          ],
        },
        'legs': [
          {
            'steps': [
              {
                'distance': 1000.0,
                'name': 'First Road',
                'maneuver': {'type': 'depart', 'modifier': 'left'},
              },
              {
                'distance': 1000.0,
                'name': 'Second Road',
                'maneuver': {'type': 'turn', 'modifier': 'left'},
              },
              {
                'distance': 0,
                'name': '',
                'maneuver': {'type': 'arrive'},
              },
            ],
          },
        ],
      },
    ],
  });

  test('counts down to the next turn', () {
    final p = plan.progressAt(const LatLng(0.0001, deg * 0.6));
    expect(p.offM, closeTo(11, 1));
    expect(p.bearing, closeTo(90, 1));
    final (step, left) = plan.nextStep(p);
    expect(step.text, 'Turn left onto Second Road');
    expect(left, closeTo(400, 2));
    expect(plan.metersLeft(p), closeTo(1400, 3));
    expect(plan.secondsLeft(p), closeTo(140, 1));
  });

  test('after the turn, points to the destination', () {
    final p = plan.progressAt(const LatLng(degN * 0.5, deg));
    expect(p.bearing, closeTo(0, 1));
    expect(plan.nextStep(p).$1.text, 'Arrive at your destination');
  });

  test('notices when the rider leaves the route', () {
    final before = plan.progressAt(const LatLng(0, deg * 0.5));
    final p = plan.progressAt(const LatLng(-0.002, deg * 0.5), last: before);
    expect(p.offM, greaterThan(200));
  });

  test('writes turns in plain words', () {
    String say(String type, String modifier, {String road = '', int? exit}) =>
        RouteStep(
          type: type,
          modifier: modifier,
          road: road,
          exit: exit,
          alongM: 0,
        ).text;
    expect(say('turn', 'slight right'), 'Bear right');
    expect(
      say('turn', 'sharp left', road: 'MG Road'),
      'Turn sharp left onto MG Road',
    );
    expect(
      say('roundabout', 'left', exit: 2),
      'At the roundabout, take exit 2',
    );
    expect(say('fork', 'slight left'), 'Keep left');
    expect(say('continue', 'uturn'), 'Make a U-turn');
  });

  test('shows distance and time simply', () {
    expect(distanceText(347), '350 m');
    expect(distanceText(12340), '12.3 km');
    expect(durationText(20), '1 min');
    expect(durationText(3900), '1 h 5 min');
  });

  test('turns the short way round', () {
    expect(turnBetween(350, 10), 20);
    expect(turnBetween(10, 350), -20);
    expect(turnBetween(90, 180), 90);
  });
}
