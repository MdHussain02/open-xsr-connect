import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'motocon_codec.dart';
import 'telemetry.dart';
import 'xsr155_map.dart';

/// One mapping item, in the same shape as Yamaha's per-model mapping file
/// (`FormatVersion` 2, see yamaha-re/TELEMETRY_PROTOCOL.md §2).
class MapItem {
  MapItem({
    required this.serviceId,
    required this.startByte,
    required this.groupId,
    required this.length,
    required this.startBit,
    required this.format,
    this.idBytePosition,
    this.factorTop = 1,
    this.factorBottom = 1,
    this.offset = 0,
    this.name,
    this.unit,
  });

  /// Value key, e.g. "0x02000001" (engine rpm).
  final String serviceId;
  final int startByte;
  final int groupId;

  /// Bit length.
  final int length;
  final int startBit;

  /// 1-based data byte holding the least-significant bits, or null for
  /// StartBit mode.
  final int? idBytePosition;
  final String format;
  final num factorTop;
  final num factorBottom;
  final num offset;
  final String? name;
  final String? unit;

  static int _hex(Object v) {
    final s = v.toString().toLowerCase().replaceFirst('0x', '');
    return int.parse(s, radix: 16);
  }

  factory MapItem.fromJson(Map<String, dynamic> j) => MapItem(
    serviceId: (j['ServiceID'] as String).toUpperCase().replaceFirst(
      '0X',
      '0x',
    ),
    startByte: _hex(j['StartByte'] as Object),
    groupId: _hex(j['ID'] as Object),
    length: (j['Length'] as num).toInt(),
    startBit: (j['StartBit'] as num?)?.toInt() ?? 0,
    idBytePosition: (j['IdBytePosition'] as num?)?.toInt(),
    format: (j['Format'] as String?) ?? 'D',
    factorTop: (j['FactorTop'] as num?) ?? 1,
    factorBottom: (j['FactorBottom'] as num?) ?? 1,
    offset: (j['Offset'] as num?) ?? 0,
    name: j['ItemName'] as String?,
    unit: j['Unit'] as String?,
  );

  /// Big-endian ("Motorola") bit extraction as the SDK does it: the anchor
  /// is the least-significant bit; higher bits come from earlier bytes.
  /// Returns null when the bits fall outside [data].
  int? rawFrom(List<int> data) {
    int byte;
    int bit;
    final p = idBytePosition;
    if (p != null) {
      byte = p - 1; // 1-based → 0-based
      bit = startBit;
    } else {
      byte = startBit ~/ 8;
      bit = startBit % 8;
    }
    var raw = 0;
    var got = 0;
    while (got < length) {
      if (byte < 0 || byte >= data.length) return null;
      final take = (8 - bit).clamp(0, length - got);
      final chunk = (data[byte] >> bit) & ((1 << take) - 1);
      raw |= chunk << got;
      got += take;
      byte--;
      bit = 0;
    }
    return raw;
  }

  /// Scaled value, with integer formats truncated and masked like the SDK
  /// (and signed formats read as two's complement).
  double? valueFrom(List<int> data) {
    final raw = rawFrom(data);
    if (raw == null) return null;
    final bottom = factorBottom == 0 ? 1 : factorBottom;
    final scaled = raw * factorTop / bottom + offset;
    int? width;
    var signed = false;
    switch (format) {
      case 'UI8':
        width = 8;
      case 'SI8':
        width = 8;
        signed = true;
      case 'UI16':
        width = 16;
      case 'SI16':
        width = 16;
        signed = true;
      case 'UI32':
        width = 32;
      case 'SI32':
        width = 32;
        signed = true;
      case 'FG':
        return (raw & 1).toDouble();
    }
    if (width == null) return scaled.toDouble();
    var v = scaled.truncate() & ((1 << width) - 1);
    if (signed && v >= (1 << (width - 1))) v -= 1 << width;
    return v.toDouble();
  }
}

/// A set of mapping items; decodes live-data frames into values.
class TelemetryMap {
  TelemetryMap(this.items);
  final List<MapItem> items;

  /// Frame start bytes that carry live data: SCCU2 common / local / CAN,
  /// then the same for SCCU1.
  static const dataStarts = {0x6A, 0x6B, 0x6C, 0x5B, 0x55, 0x56};

  /// CAN frames (where an all-0xFE group means "no value").
  static const canStarts = {0x6C, 0x56};

  /// Accepts Yamaha's file shape (`{"FormatVersion":2,"DataGroup":{…}}`)
  /// or a plain JSON list of items.
  static TelemetryMap parse(String json) {
    final root = jsonDecode(json);
    final list = <Map<String, dynamic>>[];
    if (root is List) {
      list.addAll(root.cast<Map<String, dynamic>>());
    } else if (root is Map<String, dynamic>) {
      final v = root['FormatVersion'];
      if (v != null && v != 2) {
        throw FormatException('FormatVersion $v is not supported (need 2)');
      }
      final groups = root['DataGroup'] as Map<String, dynamic>? ?? root;
      for (final g in groups.values) {
        if (g is List) list.addAll(g.cast<Map<String, dynamic>>());
      }
    }
    return TelemetryMap([for (final j in list) MapItem.fromJson(j)]);
  }

  /// Values in one frame, keyed by ServiceID. Groups whose data is all
  /// 0xFE in a CAN (0x6C) frame are invalid and skipped. The first valid
  /// value wins when a key appears in several groups.
  Map<String, double> decode(List<int> frame) {
    final out = <String, double>{};
    if (frame.length < 4 || !MotoConCodec.checksumOk(frame)) return out;
    final start = frame[0];
    final groups = <int, List<int>>{};
    var i = 2;
    for (var g = 0; g < frame[1]; g++) {
      if (i + 3 > frame.length - 2) return out;
      final len = frame[i + 2];
      if (len > 127 || i + 3 + len > frame.length - 2) return out;
      groups[(frame[i] << 8) | frame[i + 1]] = frame.sublist(
        i + 3,
        i + 3 + len,
      );
      i += 3 + len;
    }
    if (i != frame.length - 2) return out;
    for (final it in items) {
      if (it.startByte != start || out.containsKey(it.serviceId)) continue;
      final data = groups[it.groupId];
      if (data == null) continue;
      if (canStarts.contains(start) &&
          data.isNotEmpty &&
          data.every((b) => b == 0xFE)) {
        continue;
      }
      final v = it.valueFrom(data);
      if (v != null) out[it.serviceId] = v;
    }
    return out;
  }
}

/// The ServiceIDs the official app reads for a motorcycle, and where each
/// lands in [VehicleTelemetry].
class TelemetryKeys {
  TelemetryKeys._();
  static const engineRpm = '0x02000001';
  static const speedKmh = '0x02000002';
  static const throttle = '0x02000004';
  static const coolantC = '0x02000005';
  static const airTempC = '0x02000006';
  static const odoKm = '0x0200000A';

  /// Fuel injection; the stock app's maths implies mL/s.
  static const injectionMlS = '0x0300000E';

  /// Merges decoded [v] into [prev].
  static VehicleTelemetry apply(VehicleTelemetry prev, Map<String, double> v) {
    if (v.isEmpty) return prev;
    final rpm = v[engineRpm]?.round();
    final inj = v[injectionMlS];
    return prev.copyWith(
      rpm: rpm,
      speedKmh: v[speedKmh],
      throttleDeg: v[throttle],
      coolantTempC: v[coolantC],
      ambientTempC: v[airTempC],
      odometerKm: v[odoKm],
      fuelRateLph: inj == null ? null : inj * 3.6, // mL/s → L/h
      engineOn: rpm == null ? null : rpm > 300,
      at: DateTime.now(),
    );
  }
}

/// The decoding map in use: the built-in XSR155 map unless the user saved
/// their own (kept in SharedPreferences).
class TelemetryMapStore extends ChangeNotifier {
  TelemetryMapStore._();
  static final TelemetryMapStore instance = TelemetryMapStore._();

  static const _key = 'telemetry_map_json';

  static final TelemetryMap _builtIn = TelemetryMap.parse(xsr155MapJson);

  TelemetryMap map = _builtIn;
  String json = xsr155MapJson;

  /// True when the user saved their own map.
  bool custom = false;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString(_key);
    if (s == null) return;
    try {
      map = TelemetryMap.parse(s);
      json = s;
      custom = true;
    } catch (_) {
      _useBuiltIn();
    }
    notifyListeners();
  }

  /// Parses and saves [s]; throws [FormatException] if it isn't valid.
  Future<int> save(String s) async {
    final m = TelemetryMap.parse(s);
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, s);
    map = m;
    json = s;
    custom = true;
    notifyListeners();
    return m.items.length;
  }

  void _useBuiltIn() {
    map = _builtIn;
    json = xsr155MapJson;
    custom = false;
  }

  /// Goes back to the built-in map.

  Future<void> clear() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_key);
    _useBuiltIn();
    notifyListeners();
  }
}
