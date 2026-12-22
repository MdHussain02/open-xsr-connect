import 'package:flutter/foundation.dart';

/// Lifecycle of the link to the vehicle.
enum LinkStatus {
  disconnected,
  scanning,
  connecting,
  negotiating, // requesting MTU / enabling notifications
  connected,
  error,
}

extension LinkStatusX on LinkStatus {
  bool get isBusy =>
      this == LinkStatus.scanning ||
      this == LinkStatus.connecting ||
      this == LinkStatus.negotiating;
  bool get isConnected => this == LinkStatus.connected;
}

/// A vehicle found during a scan.
@immutable
class DiscoveredVehicle {
  const DiscoveredVehicle({
    required this.id,
    required this.name,
    required this.rssi,
    this.simulated = false,
  });

  final String id;
  final String name;
  final int rssi;
  final bool simulated;

  /// Rough signal bars 0–4.
  int get signalBars {
    if (rssi >= -55) return 4;
    if (rssi >= -67) return 3;
    if (rssi >= -78) return 2;
    if (rssi >= -90) return 1;
    return 0;
  }

  @override
  bool operator ==(Object other) =>
      other is DiscoveredVehicle && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

/// A single snapshot of live vehicle telemetry (motorcycle dashboard).
@immutable
class VehicleTelemetry {
  const VehicleTelemetry({
    this.speedKmh = 0,
    this.rpm = 0,
    this.gear,
    this.fuelPercent,
    this.coolantTempC = 0,
    this.ambientTempC = 0,
    this.odometerKm = 0,
    this.tripKm = 0,
    this.batteryVolts,
    this.engineOn = false,
    this.throttleDeg,
    this.fuelRateLph,
    this.at,
  });

  final double speedKmh;
  final int rpm;

  /// 0 = neutral; null if the bike doesn't report it.
  final int? gear;

  /// 0..100; null if the bike doesn't report it.
  final double? fuelPercent;
  final double coolantTempC;
  final double ambientTempC;
  final double odometerKm;
  final double tripKm;

  /// Null if the bike doesn't report it.
  final double? batteryVolts;
  final bool engineOn;

  /// Throttle opening angle in degrees (0 = closed), if the bike reports it.
  final double? throttleDeg;

  /// Instantaneous fuel flow in litres per hour, if the bike reports it.
  final double? fuelRateLph;
  final DateTime? at;

  String get gearLabel => switch (gear) {
    null => '–',
    0 => 'N',
    final g => '$g',
  };

  static const VehicleTelemetry zero = VehicleTelemetry();

  VehicleTelemetry copyWith({
    double? speedKmh,
    int? rpm,
    int? gear,
    double? fuelPercent,
    double? coolantTempC,
    double? ambientTempC,
    double? odometerKm,
    double? tripKm,
    double? batteryVolts,
    bool? engineOn,
    double? throttleDeg,
    double? fuelRateLph,
    DateTime? at,
  }) {
    return VehicleTelemetry(
      speedKmh: speedKmh ?? this.speedKmh,
      rpm: rpm ?? this.rpm,
      gear: gear ?? this.gear,
      fuelPercent: fuelPercent ?? this.fuelPercent,
      coolantTempC: coolantTempC ?? this.coolantTempC,
      ambientTempC: ambientTempC ?? this.ambientTempC,
      odometerKm: odometerKm ?? this.odometerKm,
      tripKm: tripKm ?? this.tripKm,
      batteryVolts: batteryVolts ?? this.batteryVolts,
      engineOn: engineOn ?? this.engineOn,
      throttleDeg: throttleDeg ?? this.throttleDeg,
      fuelRateLph: fuelRateLph ?? this.fuelRateLph,
      at: at ?? DateTime.now(),
    );
  }
}
