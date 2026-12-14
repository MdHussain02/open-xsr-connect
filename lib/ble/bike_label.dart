import 'motocon_codec.dart';

/// What a scanned code on the bike told us.
class BikeLabel {
  const BikeLabel({this.ccuid, this.passKey, this.vin, required this.raw});

  /// 14-character connected-unit id; the bike advertises `YCCU_<ccuid>`.
  final String? ccuid;

  /// 6-character pairing key, when the code carries one.
  final String? passKey;

  /// 17-character frame number (VIN).
  final String? vin;

  final String raw;

  bool get isEmpty => ccuid == null && passKey == null && vin == null;

  CcuGeneration get generation => MotoConCodec.generationOf(ccuid);

  /// A description of the code's shape that never reveals its content.
  String get shape {
    final s = raw.trim();
    final letters = RegExp('[A-Za-z]').allMatches(s).length;
    final digits = RegExp('[0-9]').allMatches(s).length;
    final other = s.length - letters - digits;
    return '${s.length} characters: $letters letters, $digits digits'
        '${other > 0 ? ', $other other' : ''}';
  }

  /// Official Yamaha QR payload: 24 chars = scrambled (CCUID[14] + passKey[6] + tail[4]).
  /// Map is the reverse-permutation from the stock app (PairingDLUseCase).
  static const Map<int, int> _qrPos = {
    8: 1, 15: 2, 21: 3, 1: 4, 13: 5, 18: 6, 7: 7, 23: 8,
    3: 9, 14: 10, 11: 11, 2: 12, 17: 13, 20: 14, 9: 15, 22: 16,
    24: 17, 6: 18, 16: 19, 4: 20, 10: 21, 19: 22, 5: 23, 12: 24,
  };

  static BikeLabel? _parseYamahaQr(String text) {
    final s = text.trim();
    if (s.length != 24) return null;
    if (!RegExp(r'^[0-9A-Za-z]{24}$').hasMatch(s)) return null;
    final out = List<String>.filled(24, '');
    for (final e in _qrPos.entries) {
      final inIdx = e.key - 1;
      final outIdx = e.value - 1;
      if (inIdx < 0 || inIdx >= s.length || outIdx < 0 || outIdx >= out.length) {
        return null;
      }
      out[outIdx] = s[inIdx];
    }
    final plain = out.join();
    final ccuid = plain.substring(0, 14).toUpperCase();
    final passKey = plain.substring(14, 20);
    final ccuidOk = RegExp(r'^(0000|0008|0020)[0-9A-Z]{10}$').hasMatch(ccuid);
    final keyOk = RegExp(r'^[0-9A-Za-z]{6}$').hasMatch(passKey);
    if (!ccuidOk || !keyOk) return null;
    return BikeLabel(ccuid: ccuid, passKey: passKey, raw: text.trim());
  }

  /// Finds the bike id, pairing key and VIN in whatever the label encodes:
  /// a bare value, `key=value` pairs, values joined by separators, or the
  /// official Yamaha 24-character scrambled QR payload.
  static BikeLabel parse(String raw) {
    final text = raw.trim();
    String? ccuid, key, vin;

    // Official Yamaha QR (scrambled 24-char payload) — try first.
    final qr = _parseYamahaQr(text);
    if (qr != null) return qr;

    // Labelled values first: "CCUID:…", "passkey=…", "VIN …".
    final labelled = RegExp(
      r'(ccu\s*_?id|ccuid|pass\s*_?key|passkey|pin|key|vin)\s*[:=#]?\s*([0-9A-Za-z]+)',
      caseSensitive: false,
    );
    for (final m in labelled.allMatches(text)) {
      final name = m.group(1)!.toLowerCase().replaceAll(RegExp(r'[\s_]'), '');
      final value = m.group(2)!;
      if (name.startsWith('ccu') && value.length == 14) {
        ccuid ??= value.toUpperCase();
      } else if (name == 'vin' && value.length == 17) {
        vin ??= value.toUpperCase();
      } else if (value.length == 6 && name != 'vin') {
        key ??= value;
      }
    }

    // A full advertised name, e.g. YCCU_00080123456789.
    final adv = RegExp(r'Y?S?CCU_([0-9A-Za-z]{14})').firstMatch(text);
    if (adv != null) ccuid ??= adv.group(1)!.toUpperCase();

    final isLink = RegExp(r'^[a-z][a-z0-9+.-]*://', caseSensitive: false)
        .hasMatch(text);

    // Otherwise split into tokens and recognise them by shape.
    final tokens = text
        .split(RegExp(r'[\s,;|/\\:=&#\-_.]+'))
        .where((t) => t.isNotEmpty);
    for (final t in tokens) {
      final up = t.toUpperCase();
      if (ccuid == null &&
          up.length == 14 &&
          RegExp(r'^(0000|0008|0020)[0-9A-Z]{10}$').hasMatch(up)) {
        ccuid = up;
      } else if (vin == null &&
          up.length == 17 &&
          RegExp(r'^[A-HJ-NPR-Z0-9]{17}$').hasMatch(up) &&
          RegExp('[A-Z]').hasMatch(up)) {
        vin = up;
      } else if (key == null &&
          !isLink &&
          t.length == 6 &&
          RegExp(r'^[0-9A-Za-z]{6}$').hasMatch(t) &&
          RegExp('[0-9]').hasMatch(t)) {
        // Unlabelled: needs a digit so plain words aren't taken as keys.
        key = t;
      }
    }

    // Long run of characters with the id embedded (no separators).
    if (ccuid == null) {
      final m = RegExp(r'(0000|0008|0020)[0-9A-Z]{10}').firstMatch(text.toUpperCase());
      if (m != null && text.length <= 40) ccuid = m.group(0);
    }

    // Whole trimmed text is a bare CCUID.
    if (ccuid == null) {
      final up = text.toUpperCase();
      if (RegExp(r'^(0000|0008|0020)[0-9A-Z]{10}$').hasMatch(up)) ccuid = up;
    }

    // Whole trimmed text is a bare VIN.
    if (vin == null) {
      final up = text.toUpperCase();
      if (RegExp(r'^[A-HJ-NPR-Z0-9]{17}$').hasMatch(up) && RegExp('[A-Z]').hasMatch(up)) {
        vin = up;
      }
    }

    // Whole trimmed text is a bare pass key.
    if (key == null && !isLink && RegExp(r'^[0-9A-Za-z]{6}$').hasMatch(text)) {
      key = text;
    }

    return BikeLabel(ccuid: ccuid, passKey: key, vin: vin, raw: text);
  }
}
