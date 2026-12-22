import 'telemetry.dart';
import 'vehicle_frame.dart';

/// Abstraction over the connection to a vehicle.
///
/// Implemented by [ReactiveBleVehicleLink]: BLE over the Nordic UART Service.
abstract class VehicleLink {
  /// Connection lifecycle updates.
  Stream<LinkStatus> get status;

  /// Live telemetry stream (only emits while connected).
  Stream<VehicleTelemetry> get telemetry;

  LinkStatus get currentStatus;
  String? get connectedName;

  /// Continuously discovered vehicles while subscribed.
  Stream<List<DiscoveredVehicle>> scan();

  Future<void> connect(DiscoveredVehicle vehicle);
  Future<void> disconnect();

  /// Send a command to the vehicle (no-op if not connected).
  Future<void> send(VehicleCommand command);

  /// Update phone-state data slots (calls, notifications, battery, clock —
  /// see `PhoneSlots`). The link encodes them for the meter.
  Future<void> setPhoneSlots(Map<String, List<int>> slots);

  void dispose();
}
