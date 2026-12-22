import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:moto_companion/features/map/directions.dart';
import 'package:moto_companion/features/map/voice.dart';

void main() {
  const deg = 1 / 111320; // one metre along the equator

  RouteStep step(String type, String modifier, double at, [String road = '']) =>
      RouteStep(
        type: type,
        modifier: modifier,
        road: road,
        exit: null,
        alongM: at,
      );

  // A straight 3 km line: only the distances matter here.
  RoutePlan plan() => RoutePlan(
    points: const [LatLng(0, 0), LatLng(0, 3000 * deg)],
    meters: 3000,
    seconds: 200,
    steps: [
      step('depart', '', 0),
      step('new name', 'straight', 500, 'Old Road'),
      step('turn', 'left', 1500, 'MG Road;SH21'),
      step('turn', 'right', 1550, 'Hill Road'),
      step('arrive', '', 3000),
    ],
  );

  List<String> ride(double speed, {bool walking = false}) {
    final route = plan();
    final guide = VoiceGuide(route, walking: walking);
    var p = route.progressAt(const LatLng(0, 0));
    final said = [guide.now(p)];
    for (var m = 0.0; m < 2975; m += 5) {
      p = route.progressAt(LatLng(0, m * deg), last: p);
      final words = guide.next(p, metersPerSecond: speed);
      if (words != null) said.add('${m.round()}: $words');
    }
    return said;
  }

  test('says each turn ahead of time and right before it', () {
    expect(ride(14), [
      'In 1.5 kilometres, turn left onto MG Road',
      '1420: Turn left onto MG Road, then turn right',
      '1495: Turn right onto Hill Road',
      '2650: In 350 metres, you will reach your destination',
    ]);
  });

  test('speaks later on foot', () {
    final said = ride(1.4, walking: true);
    expect(said[1], '1480: Turn left onto MG Road');
  });

  test('says distances the way people do', () {
    expect(spokenDistance(43), '40 metres');
    expect(spokenDistance(670), '650 metres');
    expect(spokenDistance(990), '1 kilometre');
    expect(spokenDistance(2340), '2.3 kilometres');
    expect(spokenDistance(37100), '37 kilometres');
  });
}
