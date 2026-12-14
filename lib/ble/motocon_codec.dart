import 'dart:convert';
import 'dart:typed_data';

import 'phone_slots.dart';

/// MotoCon "connected control unit" generations, from the CCUID prefix.
enum CcuGeneration { sccu1, sccu2, sccu2ev, unknown }

/// Wire codec for the phone → meter messages of the MotoCon SDK (v4), ported
/// from the stock app's message entities (`C0570d` BaseEnt and friends).
///
/// Every frame is:
///   `start | groupCount | N × (idHi idLo len data…) | counter | checksum`
/// where checksum = (-sum of all previous bytes) & 0xFF.
class MotoConCodec {
  MotoConCodec._();

  /// CCUID = last 14 chars of the advertised `YCCU_…` / `YSCCU_…` name.
  static String? ccuidFromName(String name) {
    if (name.length < 19) return null;
    if (!name.startsWith('YCCU_') && !name.startsWith('YSCCU_')) return null;
    return name.substring(name.length - 14);
  }

  static CcuGeneration generationOf(String? ccuid) {
    if (ccuid == null || ccuid.length < 4) return CcuGeneration.unknown;
    return switch (ccuid.substring(0, 4)) {
      '0000' => CcuGeneration.sccu1,
      '0008' => CcuGeneration.sccu2,
      '0020' => CcuGeneration.sccu2ev,
      _ => CcuGeneration.unknown,
    };
  }

  static int checksum(List<int> bytes) {
    var sum = 0;
    for (final b in bytes) {
      sum += b & 0xFF;
    }
    return (256 - (sum & 0xFF)) & 0xFF;
  }

  /// One `(id, data)` record group.
  static List<int> group(int id, List<int> data) =>
      [(id >> 8) & 0xFF, id & 0xFF, data.length & 0xFF, ...data];

  static Uint8List frame(int start, List<List<int>> groups, int counter) {
    final out = <int>[start, groups.length];
    for (final g in groups) {
      out.addAll(g);
    }
    out.add(counter & 0xFF);
    out.add(checksum(out));
    return Uint8List.fromList(out);
  }

  /// Verifies the checksum of a received frame.
  static bool checksumOk(List<int> f) =>
      f.length >= 3 && f.last == checksum(f.sublist(0, f.length - 1));

  /// Meter text field: 30 bytes UTF-16BE, ≤15 code units, zero padded.
  /// Control/format chars are dropped like the stock app (`\p{C}`); we also
  /// drop characters outside the BMP (emoji), which the meter can't draw and
  /// which would otherwise eat two of the 15 slots each.
  static List<int> text30(String s) {
    final clean = s
        .replaceAll(RegExp(r'\p{C}', unicode: true), '')
        .replaceAll(RegExp(r'[\u{10000}-\u{10FFFF}]', unicode: true), '')
        .replaceAll(RegExp(r'\s{2,}'), ' ');
    final units = clean.codeUnits.take(15).toList();
    final out = List<int>.filled(30, 0);
    for (var i = 0; i < units.length; i++) {
      out[i * 2] = (units[i] >> 8) & 0xFF;
      out[i * 2 + 1] = units[i] & 0xFF;
    }
    return out;
  }

  static List<int> u16(int v) => [(v >> 8) & 0xFF, v & 0xFF];
  static int clamp(int? v, int lo, int hi) => (v ?? 0).clamp(lo, hi);

  static List<int> _dateTime(DateTime t) => [
        ...u16(clamp(t.year, 0, 9999)),
        clamp(t.month, 0, 12),
        clamp(t.day, 0, 31),
        clamp(t.hour, 0, 23),
        clamp(t.minute, 0, 59),
        clamp(t.second, 0, 59),
      ];

  // ------------------------------------------------------------ SCCU2 / EV

  /// "Media" (0x62): clock, phone battery, call + notification flags,
  /// headset, signal, music metadata. Sent every 2 s.
  static Uint8List media({
    required DateTime now,
    int? battery,
    int incoming = 0,
    int missed = 0,
    int all = 0,
    int sns = 0,
    int email = 0,
    int active = 0,
    bool headset = false,
    int? signal,
    String artist = '',
    String album = '',
    String track = '',
    required int counter,
  }) {
    int f2(int v) => v.clamp(0, 2);
    final p = (clamp(battery, 0, 100) & 0x7F) << 1; // bit0 connCheck = 0
    final q = f2(incoming) << 6 | f2(missed) << 4 | f2(all) << 2 | f2(sns);
    final r = f2(email) << 6 | f2(active);
    final sByte = headset ? 0x80 : 0;
    final tByte = (clamp(signal, 0, 4) & 0x0F) << 4;
    return frame(0x62, [
      group(0x058A, [..._dateTime(now), p]),
      group(0x058B, [q, r, sByte, 0x55, 0x55, 0x55, 0x55, tByte]),
      group(0x059A, text30(artist)),
      group(0x059B, text30(album)),
      group(0x059C, text30(track)),
      group(0x059D, [0x00, 0xF8, 0x30, 0x55, 0x0F, 0x0F, 0x0F, 0x0F]),
      group(0x059E, List.filled(8, 0x0F)),
    ], counter);
  }

  /// "TelMessage" (0x61): caller + notification text. Sent every 1 s.
  static Uint8List telMessage({
    String phoneNumber = '',
    String caller = '',
    required int seq,
    String title = '',
    String text = '',
    String sender = '',
    required int counter,
  }) =>
      frame(0x61, [
        group(0x058C, text30(phoneNumber)),
        group(0x058D, text30(caller)),
        group(0x058E, [seq, ...text30(title)]),
        group(0x058F, [seq, ...text30(text)]),
        group(0x0591, [seq, ...text30(sender)]),
      ], counter);

  // ----------------------------------------------------------------- SCCU1

  /// CAN 058A: clock + phone battery. Sent every 1 s.
  static Uint8List can058A({
    required DateTime now,
    int? battery,
    required int counter,
  }) =>
      frame(0xA6, [
        group(0x058A, [..._dateTime(now), (clamp(battery, 0, 100) & 0xFF) << 1 & 0xFF]),
      ], counter);

  /// CAN 058B: call / notification flags (no text on gen 1).
  static Uint8List can058B({
    int incoming = 0,
    int missed = 0,
    int all = 0,
    required int counter,
  }) {
    int f2(int v) => v.clamp(0, 2);
    return frame(0xA6, [
      group(0x058B, [f2(incoming) << 6 | f2(missed) << 4 | f2(all) << 2, 0]),
    ], counter);
  }

  // ------------------------------------------------------------- handshake

  /// Authentication Data (0xAA): the owner's CCUID + pass key + this phone's
  /// id, exactly as the stock app sends it after connecting.
  static Uint8List authentication({
    required String ccuid,
    required String passKey,
    required String phoneUuid,
    required bool newBonding,
    required int counter,
  }) =>
      frame(0xAA, [
        group(0x7F00, [
          ...utf8.encode(ccuid),
          ...utf8.encode(passKey),
          ...utf8.encode(phoneUuid),
          newBonding ? 1 : 0,
        ]),
      ], counter);

  /// `5A 01 7F 01 01 <flag> …` — the bike's answer to authentication.
  /// Returns true/false for accepted/refused, null if not that frame.
  static bool? authResult(List<int> f) {
    if (f.length >= 6 &&
        f[0] == 0x5A &&
        f[1] == 0x01 &&
        f[2] == 0x7F &&
        f[3] == 0x01 &&
        f[4] == 0x01) {
      return f[5] == 1;
    }
    return null;
  }
}

/// The stock app's phone "data slot" store plus the per-generation periodic
/// message state (counters, message sequence, text lifetime).
class MeterPhoneState {
  MeterPhoneState(this.generation);

  final CcuGeneration generation;
  final Map<String, List<int>> _slots = {};

  int _mediaCounter = 0;
  int _telCounter = 0;
  int _canCounter = 0;
  int _seq = 1;
  int _textFrames = 0;
  String _title = '', _text = '', _sender = '';

  void set(Map<String, List<int>> slots) => _slots.addAll(slots);

  /// Reads a slot; event slots are zeroed after one read (like the SDK).
  List<int>? _get(String key) {
    final v = _slots[key];
    if (v == null) return null;
    final copy = List<int>.of(v);
    if (PhoneSlots.clearOnRead.contains(key)) {
      _slots[key] = List<int>.filled(v.length, 0);
    }
    return copy;
  }

  int _flag(String key) {
    final v = _get(key);
    return (v == null || v.isEmpty) ? 0 : v.first;
  }

  int? _byte(String key) {
    final v = _slots[key];
    return (v == null || v.isEmpty) ? null : v.first;
  }

  String _str(String key) => utf8.decode(_get(key) ?? const [], allowMalformed: true);

  static int _next255(int c) => c >= 255 ? 0 : c + 1;

  /// Next 2 s "Media" frame (SCCU2/EV).
  Uint8List nextMedia(DateTime now) {
    final f = MotoConCodec.media(
      now: now,
      battery: _byte(PhoneSlots.phoneBattery),
      incoming: _flag(PhoneSlots.incomingCall),
      missed: _flag(PhoneSlots.missedCall),
      all: _flag(PhoneSlots.allNotification),
      sns: _flag(PhoneSlots.snsNotification),
      email: _flag(PhoneSlots.emailNotification),
      active: _flag(PhoneSlots.activeCall),
      signal: _byte(PhoneSlots.signalStrength),
      counter: _mediaCounter,
    );
    _mediaCounter = _next255(_mediaCounter);
    return f;
  }

  /// Next 1 s "TelMessage" frame (SCCU2/EV). New text is repeated in two
  /// frames, then cleared; the sequence number (1..15) marks a new message.
  Uint8List nextTelMessage() {
    final title = _str(PhoneSlots.title);
    final body = _str(PhoneSlots.body);
    final sender = _str(PhoneSlots.sender);
    if (_flag(PhoneSlots.newMessageFlag) == 1) {
      _title = title;
      _text = body;
      _sender = sender;
      _textFrames = 2;
      _seq = _seq + 1 >= 16 ? 1 : _seq + 1;
    }
    if (_textFrames > 0) {
      _textFrames--;
    } else {
      _title = _text = _sender = '';
    }
    final f = MotoConCodec.telMessage(
      phoneNumber: utf8.decode(_slots[PhoneSlots.phoneNumber] ?? const []),
      caller: utf8.decode(_slots[PhoneSlots.caller] ?? const []),
      seq: _seq,
      title: _title,
      text: _text,
      sender: _sender,
      counter: _telCounter,
    );
    _telCounter = _next255(_telCounter);
    return f;
  }

  /// SCCU1: clock + battery frame, then flags frame (shared counter 0..254).
  Uint8List nextCan058A(DateTime now) {
    final f = MotoConCodec.can058A(
      now: now,
      battery: _byte(PhoneSlots.phoneBattery),
      counter: _canCounter,
    );
    _canCounter = _canCounter < 254 ? _canCounter + 1 : 0;
    return f;
  }

  Uint8List nextCan058B() {
    final f = MotoConCodec.can058B(
      incoming: _flag(PhoneSlots.incomingCall),
      missed: _flag(PhoneSlots.missedCall),
      all: _flag(PhoneSlots.allNotification),
      counter: _canCounter,
    );
    _canCounter = _canCounter < 254 ? _canCounter + 1 : 0;
    return f;
  }
}
