import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/net/fetch_json.dart';

/// The cities with an official daily price, and where they are.
enum PriceCity {
  chennai('Chennai', 13.08, 80.27),
  mumbai('Mumbai', 19.08, 72.88),
  delhi('Delhi', 28.61, 77.21),
  kolkata('Kolkata', 22.57, 88.36);

  const PriceCity(this.label, this.lat, this.lng);
  final String label;
  final double lat;
  final double lng;

  static PriceCity nearest(double lat, double lng) => values.reduce(
    (a, b) =>
        Geolocator.distanceBetween(lat, lng, a.lat, a.lng) <=
            Geolocator.distanceBetween(lat, lng, b.lat, b.lng)
        ? a
        : b,
  );
}

/// 2026-12-22: sorts by date as plain text.
String dayKey(DateTime d) => d.toIso8601String().substring(0, 10);

/// What a litre costs on any day.
///
/// Official daily prices exist for four big cities only. The rider enters the
/// price at their own pump once; from there it follows the official changes.
class PetrolPrices {
  const PetrolPrices({
    this.official = const {},
    this.pump = const {},
    this.city = PriceCity.chennai,
    this.symbol = '₹',
    this.follow = true,
    this.kmPerL,
  });

  /// Official price in [city] by day.
  final Map<String, double> official;

  /// Prices the rider entered, by the day they entered them.
  final Map<String, double> pump;
  final PriceCity city;
  final String symbol;

  /// Whether to follow official prices. They are in rupees.
  final bool follow;

  /// Mileage the rider set. Null means: work it out from the rides.
  final double? kmPerL;

  bool get following => follow && symbol == '₹' && official.isNotEmpty;

  /// The newest day with an official price.
  String? get latestDay => official.isEmpty
      ? null
      : official.keys.reduce((a, b) => a.compareTo(b) > 0 ? a : b);

  /// The value on [day], else on the last day before it, else the first one.
  static MapEntry<String, double>? _at(Map<String, double> m, String day) {
    MapEntry<String, double>? before, first;
    for (final e in m.entries) {
      if (first == null || e.key.compareTo(first.key) < 0) first = e;
      if (e.key.compareTo(day) <= 0 &&
          (before == null || e.key.compareTo(before.key) > 0)) {
        before = e;
      }
    }
    return before ?? first;
  }

  double? on(DateTime date) {
    final day = dayKey(date);
    final mine = _at(pump, day);
    if (!following) return mine?.value;
    final there = _at(official, day)!.value;
    if (mine == null) return there;
    return mine.value + there - _at(official, mine.key)!.value;
  }

  double? get today => on(DateTime.now());

  String money(double v) {
    final digits = v < 100 ? '#,##0.00' : '#,##0';
    return '$symbol${NumberFormat(digits, 'en_IN').format(v)}';
  }

  /// For estimates: whole rupees.
  String about(double v) =>
      '$symbol${NumberFormat('#,##0', 'en_IN').format(v)}';

  PetrolPrices copyWith({
    Map<String, double>? official,
    Map<String, double>? pump,
    PriceCity? city,
    String? symbol,
    bool? follow,
    double? Function()? kmPerL,
  }) => PetrolPrices(
    official: official ?? this.official,
    pump: pump ?? this.pump,
    city: city ?? this.city,
    symbol: symbol ?? this.symbol,
    follow: follow ?? this.follow,
    kmPerL: kmPerL == null ? this.kmPerL : kmPerL(),
  );
}

/// Daily prices published by PPAC, Government of India, through a free
/// service. Only the city and dates are sent.
Future<Map<String, double>> fetchOfficialPrices(
  PriceCity city,
  DateTime from,
  DateTime to,
) async {
  final j = await fetchJson(
    Uri.https('india-petroleum-api.vercel.app', '/v1/prices', {
      'from': dayKey(from),
      'to': dayKey(to),
      'city': city.name,
      'fuel': 'petrol',
    }),
  );
  return parseOfficialPrices(j, city);
}

Map<String, double> parseOfficialPrices(Object? json, PriceCity city) {
  final out = <String, double>{};
  for (final row in (json as Map<String, dynamic>)['data'] as List) {
    final r = row as Map<String, dynamic>;
    final v = (r['petrol'] as Map<String, dynamic>?)?[city.name];
    // A price outside this range is a mistake, not a price.
    if (v is num && v > 20 && v < 500) out[r['date'] as String] = v.toDouble();
  }
  return out;
}

class PetrolPriceController extends StateNotifier<PetrolPrices> {
  PetrolPriceController({this.fetch = fetchOfficialPrices})
    : super(const PetrolPrices()) {
    _loaded = _load();
  }

  final Future<Map<String, double>> Function(PriceCity, DateTime, DateTime)
  fetch;
  late final Future<void> _loaded;
  DateTime? _tried;

  static const _kOfficial = 'petrol_official';
  static const _kPump = 'petrol_pump';
  static const _kCity = 'petrol_city';
  static const _kFollow = 'petrol_follow';
  static const _kMileage = 'petrol_km_per_l';
  static const _kSymbol = 'fuel_price_symbol';
  static const _kOldPrice = 'fuel_price_per_l'; // one fixed price, before

  static Map<String, double> _map(String? s) => s == null
      ? {}
      : (jsonDecode(s) as Map<String, dynamic>).map(
          (k, v) => MapEntry(k, (v as num).toDouble()),
        );

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final pump = _map(p.getString(_kPump));
    final old = p.getDouble(_kOldPrice);
    if (pump.isEmpty && old != null) pump[dayKey(DateTime.now())] = old;
    final city = PriceCity.values.asNameMap()[p.getString(_kCity)];
    if (!mounted) return;
    state = PetrolPrices(
      official: _map(p.getString(_kOfficial)),
      pump: pump,
      city: city ?? await _nearestCity(),
      symbol: p.getString(_kSymbol) ?? '₹',
      follow: p.getBool(_kFollow) ?? true,
      kmPerL: p.getDouble(_kMileage),
    );
    await _save();
  }

  /// Worked out on the phone, and only if location is already allowed.
  Future<PriceCity> _nearestCity() async {
    try {
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.always ||
          perm == LocationPermission.whileInUse) {
        final at = await Geolocator.getLastKnownPosition();
        if (at != null) return PriceCity.nearest(at.latitude, at.longitude);
      }
    } catch (_) {
      /* location off */
    }
    return PriceCity.chennai;
  }

  Future<void> _save() async {
    if (!mounted) return;
    final s = state;
    final p = await SharedPreferences.getInstance();
    await p.setString(_kOfficial, jsonEncode(s.official));
    await p.setString(_kPump, jsonEncode(s.pump));
    await p.setString(_kCity, s.city.name);
    await p.setString(_kSymbol, s.symbol);
    await p.setBool(_kFollow, s.follow);
    s.kmPerL == null
        ? await p.remove(_kMileage)
        : await p.setDouble(_kMileage, s.kmPerL!);
    await p.remove(_kOldPrice);
  }

  /// Gets today's price if it isn't here yet, at most once an hour.
  Future<void> refresh({bool force = false}) async {
    await _loaded;
    if (!mounted || !state.follow || state.symbol != '₹') return;
    final now = DateTime.now();
    if (!force) {
      if (state.official.containsKey(dayKey(now))) return;
      final t = _tried;
      if (t != null && now.difference(t).inMinutes < 60) return;
    }
    _tried = now;
    final city = state.city;
    try {
      final got = await fetch(
        city,
        DateTime(now.year - 1, now.month, now.day),
        now,
      );
      if (!mounted || got.isEmpty || state.city != city) return;
      state = state.copyWith(official: {...state.official, ...got});
      await _save();
    } catch (_) {
      _tried = null; // offline: keep the last prices and try again later
    }
  }

  Future<void> update({
    required double? pumpPrice,
    required String symbol,
    required PriceCity city,
    required bool follow,
    required double? kmPerL,
  }) async {
    await _loaded;
    final moved = city != state.city;
    final shown = state.today;
    state = state.copyWith(
      // Unchanged means the rider didn't enter a new price.
      pump: pumpPrice == null
          ? {}
          : shown != null &&
                (pumpPrice - shown).abs() < 0.005 &&
                symbol == state.symbol &&
                follow == state.follow &&
                !moved
          ? state.pump
          : {...state.pump, dayKey(DateTime.now()): pumpPrice},
      official: moved ? {} : null,
      city: city,
      symbol: symbol,
      follow: follow,
      kmPerL: () => kmPerL,
    );
    await _save();
    await refresh(force: moved);
  }
}

final petrolPriceProvider =
    StateNotifierProvider<PetrolPriceController, PetrolPrices>(
      (ref) => PetrolPriceController(),
    );
