import 'package:latlong2/latlong.dart';

/// A single GPS sample taken during a ride.
class RidePoint {
  const RidePoint(this.lat, this.lng, {this.speedKmh = 0});
  final double lat;
  final double lng;
  final double speedKmh;

  LatLng get latLng => LatLng(lat, lng);

  Map<String, Object?> toMap() => {'lat': lat, 'lng': lng, 's': speedKmh};

  factory RidePoint.fromMap(Map<String, Object?> m) => RidePoint(
        (m['lat'] as num).toDouble(),
        (m['lng'] as num).toDouble(),
        speedKmh: (m['s'] as num?)?.toDouble() ?? 0,
      );
}

/// A recorded ride.
class Ride {
  Ride({
    required this.id,
    required this.startedAt,
    required this.endedAt,
    required this.distanceKm,
    required this.maxSpeedKmh,
    required this.avgSpeedKmh,
    required this.durationSec,
    required this.points,
    this.title,
    this.fuelUsedL,
    this.avgRpm,
    this.avgThrottleDeg,
    this.ecoPoints,
  });

  final String id;
  final DateTime startedAt;
  final DateTime endedAt;
  final double distanceKm;
  final double maxSpeedKmh;
  final double avgSpeedKmh;
  final int durationSec;
  final List<RidePoint> points;
  final String? title;

  /// Engine data, recorded only while connected to the bike (null on rides
  /// recorded from GPS alone, or older rides).
  final double? fuelUsedL;
  final int? avgRpm;
  final double? avgThrottleDeg;
  final int? ecoPoints;

  /// km per litre, when fuel use is known.
  double? get fuelEfficiencyKmL =>
      (fuelUsedL != null && fuelUsedL! > 0.001) ? distanceKm / fuelUsedL! : null;

  Duration get duration => Duration(seconds: durationSec);

  Map<String, Object?> toMap() => {
        'id': id,
        'startedAt': startedAt.toIso8601String(),
        'endedAt': endedAt.toIso8601String(),
        'distanceKm': distanceKm,
        'maxSpeedKmh': maxSpeedKmh,
        'avgSpeedKmh': avgSpeedKmh,
        'durationSec': durationSec,
        'title': title,
        'fuelUsedL': fuelUsedL,
        'avgRpm': avgRpm,
        'avgThrottleDeg': avgThrottleDeg,
        'ecoPoints': ecoPoints,
        'points': points.map((p) => p.toMap()).toList(),
      };

  factory Ride.fromMap(Map<String, Object?> m) => Ride(
        id: m['id'] as String,
        startedAt: DateTime.parse(m['startedAt'] as String),
        endedAt: DateTime.parse(m['endedAt'] as String),
        distanceKm: (m['distanceKm'] as num).toDouble(),
        maxSpeedKmh: (m['maxSpeedKmh'] as num).toDouble(),
        avgSpeedKmh: (m['avgSpeedKmh'] as num).toDouble(),
        durationSec: (m['durationSec'] as num).toInt(),
        title: m['title'] as String?,
        fuelUsedL: (m['fuelUsedL'] as num?)?.toDouble(),
        avgRpm: (m['avgRpm'] as num?)?.toInt(),
        avgThrottleDeg: (m['avgThrottleDeg'] as num?)?.toDouble(),
        ecoPoints: (m['ecoPoints'] as num?)?.toInt(),
        points: ((m['points'] as List?) ?? const [])
            .map((e) => RidePoint.fromMap((e as Map).cast<String, Object?>()))
            .toList(),
      );
}
