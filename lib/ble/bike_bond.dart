import 'package:flutter/services.dart';

/// Android Bluetooth pairing (bonding) with the bike.
///
/// The stock app pairs before it opens the connection. Without that the
/// XSR155 was seen closing the link 30 s after connecting.
class BikeBond {
  BikeBond._();
  static const _ch = MethodChannel('xsr/phone');

  /// Pairs with [address] if needed. Returns "already bonded", "bonded", or
  /// why it didn't work. Never throws.
  static Future<String> ensure(String address) async {
    try {
      return await _ch.invokeMethod<String>('ensureBond', address) ?? 'unknown';
    } on MissingPluginException {
      return 'not supported here';
    } on PlatformException catch (e) {
      return 'failed: ${e.message ?? e.code}';
    }
  }
}
