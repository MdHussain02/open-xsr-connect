import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'motocon_codec.dart';

enum BleDir { inbound, outbound, event, marker }

/// One logged item: a frame in or out, a link event, or a user marker.
class BleLogEntry {
  BleLogEntry(this.time, this.dir, this.bytes, [this.note]);
  final DateTime time;
  final BleDir dir;
  final Uint8List bytes;
  final String? note;

  String get hex => bytes
      .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
      .join(' ');

  /// The entry as a line of a log file.
  String get line {
    final d = switch (dir) {
      BleDir.inbound => 'IN',
      BleDir.outbound => 'OUT',
      BleDir.event => 'EVT',
      BleDir.marker => 'MARK',
    };
    return '${time.toIso8601String()}\t$d\t${note ?? _safeHex}';
  }

  /// [hex] without the owner's secrets, since log files get shared: the
  /// authentication frame (pairing key) is left out and the VIN is zeroed.
  String get _safeHex {
    if (bytes.isEmpty) return hex;
    if (dir == BleDir.outbound && bytes[0] == 0xAA) return 'AA (auth, hidden)';
    if (dir == BleDir.inbound && bytes[0] == 0x5B) {
      final f = Uint8List.fromList(bytes);
      for (var i = 2; i + 3 <= f.length; i += 3 + f[i + 2]) {
        if (f[i] == 0xF1 && f[i + 1] == 0x90) {
          final end = (i + 3 + f[i + 2]).clamp(0, f.length);
          f.fillRange(i + 3, end, 0);
        }
      }
      f[f.length - 1] = MotoConCodec.checksum(f.sublist(0, f.length - 1));
      return BleLogEntry(time, dir, f).hex;
    }
    return hex;
  }
}

/// What the live view shows for one kind of inbound frame.
class BleFrameStat {
  BleFrameStat(this.key);

  /// e.g. "6B·0101" (frame start byte · group id), or "6B" for a frame
  /// that doesn't parse. For groups, [latest] holds just the group's data.
  final String key;
  int count = 0;
  DateTime? last;
  Uint8List latest = Uint8List(0);

  /// Per byte position: how many times its value changed.
  final List<int> changes = [];

  /// Per byte position: lowest / highest value seen.
  final List<int> lo = [];
  final List<int> hi = [];

  void add(Uint8List f, DateTime t) {
    count++;
    last = t;
    for (var i = 0; i < f.length; i++) {
      if (i >= changes.length) {
        changes.add(0);
        lo.add(f[i]);
        hi.add(f[i]);
      } else {
        if (i < latest.length && latest[i] != f[i]) changes[i]++;
        if (f[i] < lo[i]) lo[i] = f[i];
        if (f[i] > hi[i]) hi[i] = f[i];
      }
    }
    latest = f;
  }
}

/// Records BLE traffic with the bike so the telemetry can be decoded.
///
/// In memory, capped at [maxEntries]; `AutoLogger` switches it on when the
/// bike connects and saves the lines to a file. [export] writes a copy.
class BleLog extends ChangeNotifier {
  BleLog._();
  static final BleLog instance = BleLog._();

  static const maxEntries = 50000;

  final List<BleLogEntry> entries = [];
  final Map<String, BleFrameStat> stats = {};
  bool recording = false;

  /// Receives each new entry as a file line.
  void Function(String line)? onLine;
  bool _dirty = false;
  Timer? _tick;

  void setRecording(bool on) {
    recording = on;
    if (on) {
      event('recording started');
    }
    notifyListeners();
  }

  void clear() {
    entries.clear();
    stats.clear();
    notifyListeners();
  }

  static String _h(int b) => b.toRadixString(16).padLeft(2, '0').toUpperCase();

  /// Splits a frame `start | n | n×(idHi idLo len data) | counter | cs`
  /// into `(key, data)` per group, or one `(startByte, whole frame)` when
  /// it doesn't parse (bad checksum, or the groups don't end at len−2).
  static List<(String, Uint8List)> split(List<int> f) {
    if (f.isEmpty) return const [];
    final whole = [(_h(f[0]), Uint8List.fromList(f))];
    if (f.length < 4 || !MotoConCodec.checksumOk(f)) return whole;
    final out = <(String, Uint8List)>[];
    var i = 2;
    for (var g = 0; g < f[1]; g++) {
      if (i + 3 > f.length - 2) return whole;
      final len = f[i + 2];
      if (len > 127 || i + 3 + len > f.length - 2) return whole;
      out.add((
        '${_h(f[0])}·${_h(f[i])}${_h(f[i + 1])}',
        Uint8List.fromList(f.sublist(i + 3, i + 3 + len)),
      ));
      i += 3 + len;
    }
    return i == f.length - 2 ? out : whole;
  }

  void inbound(List<int> data) => _add(BleDir.inbound, data);
  void outbound(List<int> data) => _add(BleDir.outbound, data);
  void event(String what) => _add(BleDir.event, const [], what);
  void marker(String label) => _add(BleDir.marker, const [], label);

  void _add(BleDir dir, List<int> data, [String? note]) {
    // Events and markers are cheap and useful even when not recording.
    if (!recording && (dir == BleDir.inbound || dir == BleDir.outbound)) {
      if (dir == BleDir.inbound) _stat(Uint8List.fromList(data));
      return;
    }
    final e = BleLogEntry(DateTime.now(), dir, Uint8List.fromList(data), note);
    entries.add(e);
    onLine?.call(e.line);
    if (entries.length > maxEntries) {
      entries.removeRange(0, entries.length - maxEntries);
    }
    if (dir == BleDir.inbound) _stat(e.bytes);
    _schedule();
  }

  void _stat(Uint8List f) {
    final now = DateTime.now();
    for (final (key, data) in split(f)) {
      stats.putIfAbsent(key, () => BleFrameStat(key)).add(data, now);
    }
    _schedule();
  }

  // Coalesce UI updates to ~4 per second.
  void _schedule() {
    _dirty = true;
    _tick ??= Timer(const Duration(milliseconds: 250), () {
      _tick = null;
      if (_dirty) {
        _dirty = false;
        notifyListeners();
      }
    });
  }

  /// Writes the log as text; returns the file.
  Future<File> export() async {
    final dir =
        await getExternalStorageDirectory() ??
        await getApplicationDocumentsDirectory();
    final ts = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final f = File('${dir.path}/bike_log_$ts.txt');
    final b = StringBuffer()
      ..writeln('# XSR Connect bike data log $ts')
      ..writeln('# time\tdir\tbytes / note');
    for (final e in entries) {
      b.writeln(e.line);
    }
    await f.writeAsString(b.toString());
    return f;
  }
}
