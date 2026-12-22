import 'package:shared_preferences/shared_preferences.dart';

/// Remembers that the app tour was shown, so it opens by itself only once.
class TourStore {
  TourStore._();
  static const _key = 'app_tour_seen';

  static Future<bool> seen() async =>
      (await SharedPreferences.getInstance()).getBool(_key) ?? false;

  static Future<void> markSeen() async =>
      (await SharedPreferences.getInstance()).setBool(_key, true);
}
