import 'dart:typed_data';

import 'telemetry.dart';

/// Commands the app can send to the vehicle over the NUS RX characteristic.
///
/// Opcode values are PROVISIONAL — the stock app's frame opcodes were not fully
/// recovered during static analysis. They are centralised here so that once the
/// real map is known (from further RE or a BLE sniff of the official app) only
/// this file changes.
enum VehicleOpcode {
  ping(0x01),
  requestTelemetry(0x10),
  setDisplayState(0x20),
  forwardNotification(0x30),
  setClock(0x40);

  const VehicleOpcode(this.value);
  final int value;
}

/// A high-level command, serialised to a [VehicleFrame].
class VehicleCommand {
  const VehicleCommand(this.opcode, [this.payload = const []]);

  final VehicleOpcode opcode;
  final List<int> payload;

  factory VehicleCommand.notification(String title, String body) {
    final bytes = <int>[
      ...title.codeUnits.take(40),
      0x00,
      ...body.codeUnits.take(120),
    ];
    return VehicleCommand(VehicleOpcode.forwardNotification, bytes);
  }

  VehicleFrame toFrame() => VehicleFrame(opcode.value, payload);
}

/// Provisional NUS frame format: `STX | opcode | len | payload… | xor-checksum`.
///
/// This is a reasonable, self-consistent framing used so the transport is
/// end-to-end testable today; it MUST be validated against a real vehicle
/// before trusting writes to hardware.
class VehicleFrame {
  const VehicleFrame(this.opcode, this.payload);

  static const int stx = 0x7E;

  final int opcode;
  final List<int> payload;

  Uint8List encode() {
    final len = payload.length & 0xFF;
    final body = <int>[stx, opcode & 0xFF, len, ...payload];
    var xor = 0;
    for (final b in body) {
      xor ^= b & 0xFF;
    }
    body.add(xor & 0xFF);
    return Uint8List.fromList(body);
  }

  /// Parse a frame from raw bytes, or null if it isn't a well-formed frame.
  static VehicleFrame? tryParse(List<int> data) {
    if (data.length < 4 || data[0] != stx) return null;
    final opcode = data[1];
    final len = data[2];
    if (data.length < 4 + len) return null;
    final payload = data.sublist(3, 3 + len);
    return VehicleFrame(opcode, payload);
  }
}

/// Attempts to turn a raw TX notification into telemetry.
///
/// The on-wire telemetry layout is NOT yet known, so this returns null rather
/// than fabricate values. The simulator supplies telemetry directly; once the
/// real layout is mapped, decode it here.
VehicleTelemetry? tryDecodeTelemetry(List<int> raw, VehicleTelemetry prev) {
  final frame = VehicleFrame.tryParse(raw);
  if (frame == null) return null;
  // TODO: map frame.opcode + frame.payload → telemetry fields once known.
  return null;
}
