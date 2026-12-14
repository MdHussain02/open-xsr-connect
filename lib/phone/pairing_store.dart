import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../ble/reactive_ble_vehicle_link.dart';

/// Stores the owner's meter pairing key and this phone's stable id.
class PairingStore {
  PairingStore._();

  static const _keyPass = 'motocon_pass_key';
  static const _keyUuid = 'motocon_phone_uuid';
  static const _keyCcuid = 'motocon_bike_ccuid';
  static const _keyVin = 'motocon_bike_vin';
  static String _bonded(String ccuid) => 'motocon_bonded_$ccuid';

  /// The bike this phone belongs to (from its label), if known.
  static Future<String?> bikeCcuid() async =>
      (await SharedPreferences.getInstance()).getString(_keyCcuid);

  static Future<String?> bikeVin() async =>
      (await SharedPreferences.getInstance()).getString(_keyVin);

  /// Saves what was read from the bike's label (null values are kept).
  static Future<void> saveLabel({
    String? ccuid,
    String? passKey,
    String? vin,
  }) async {
    final p = await SharedPreferences.getInstance();
    if (ccuid != null) await p.setString(_keyCcuid, ccuid);
    if (vin != null) await p.setString(_keyVin, vin);
    if (passKey != null) await p.setString(_keyPass, passKey);
  }

  static Future<void> forgetBike() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_keyCcuid);
    await p.remove(_keyVin);
  }

  static Future<String?> passKey() async =>
      (await SharedPreferences.getInstance()).getString(_keyPass);

  static Future<void> setPassKey(String? key) async {
    final p = await SharedPreferences.getInstance();
    if (key == null || key.isEmpty) {
      await p.remove(_keyPass);
    } else {
      await p.setString(_keyPass, key);
    }
  }

  static Future<String> phoneUuid() async {
    final p = await SharedPreferences.getInstance();
    var id = p.getString(_keyUuid);
    if (id == null || id.length != 32) {
      id = const Uuid().v4().replaceAll('-', '');
      await p.setString(_keyUuid, id);
    }
    return id;
  }

  /// Loader for [ReactiveBleVehicleLink]; null when no key is set.
  static Future<MotoConCredentials?> load(String ccuid) async {
    final key = await passKey();
    if (key == null || key.length != 6) return null;
    final p = await SharedPreferences.getInstance();
    return MotoConCredentials(
      passKey: key,
      phoneUuid: await phoneUuid(),
      newBonding: !(p.getBool(_bonded(ccuid)) ?? false),
    );
  }

  static Future<void> markBonded(String ccuid) async =>
      (await SharedPreferences.getInstance()).setBool(_bonded(ccuid), true);
}
