/// BLE constants for the connected-motorcycle link.
///
/// Derived from static analysis of the stock companion app's MotoCon SDK,
/// which communicates over the **Nordic UART Service (NUS)**. The vehicle
/// advertises with a name prefixed by [deviceNamePrefix].
///
/// NOTE: the higher-level frame opcodes are not yet fully mapped. The codec in
/// `vehicle_frame.dart` is a spec-shaped abstraction to be completed/verified
/// against a real vehicle. Until then the in-app [simulator] drives the UI.
class BleConstants {
  BleConstants._();

  /// Nordic UART Service.
  static const String nusService = '6e400001-b5a3-f393-e0a9-e50e24dcca9e';

  /// RX — app → vehicle (write, no response).
  static const String nusRx = '6e400002-b5a3-f393-e0a9-e50e24dcca9e';

  /// TX — vehicle → app (notify).
  static const String nusTx = '6e400003-b5a3-f393-e0a9-e50e24dcca9e';

  /// Client Characteristic Configuration Descriptor.
  static const String cccd = '00002902-0000-1000-8000-00805f9b34fb';

  /// Advertised device name prefix (connected control unit).
  static const String deviceNamePrefix = 'YCCU_';

  /// MTU the stock app negotiates.
  static const int requestedMtu = 512;
}
