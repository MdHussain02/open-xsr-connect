import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../state/providers.dart';

/// XSR155 fuel tank.
const double kTankLitres = 10.4;

/// One visit to the pump.
class FillUp {
  const FillUp({
    required this.at,
    required this.full,
    required this.levelL,
    this.litres,
    this.odoKm,
  });
  final DateTime at;
  final bool full;

  /// What was in the tank afterwards.
  final double levelL;

  /// What was added, if the rider entered it.
  final double? litres;
  final double? odoKm;

  Map<String, Object?> toMap() => {
    'at': at.toIso8601String(),
    'full': full,
    'level': levelL,
    'litres': litres,
    'odo': odoKm,
  };

  static FillUp fromMap(Map<String, dynamic> m) => FillUp(
    at: DateTime.parse(m['at'] as String),
    full: m['full'] as bool,
    levelL: (m['level'] as num).toDouble(),
    litres: (m['litres'] as num?)?.toDouble(),
    odoKm: (m['odo'] as num?)?.toDouble(),
  );
}

/// The fill-ups, oldest first, and the last odometer reading seen.
class FuelTank {
  const FuelTank({this.fills = const [], this.odoKm});
  final List<FillUp> fills;
  final double? odoKm;

  FillUp? get last => fills.isEmpty ? null : fills.last;

  /// Real mileage from one full tank to the next: distance on the odometer
  /// over the litres added. Null until there is enough to go by.
  double? get kmPerL {
    var km = 0.0, litres = 0.0;
    double? from; // odometer at the last full tank
    var added = 0.0;
    for (final f in fills) {
      if (f.litres == null) {
        from = null;
      } else {
        added += f.litres!;
      }
      if (!f.full) continue;
      if (from != null && f.odoKm != null && f.odoKm! > from) {
        km += f.odoKm! - from;
        litres += added;
      }
      from = f.odoKm;
      added = 0;
    }
    if (km < 50 || litres <= 0) return null;
    final v = km / litres;
    return v >= 15 && v <= 90 ? v : null;
  }
}

class FuelTankController extends StateNotifier<FuelTank> {
  FuelTankController() : super(const FuelTank()) {
    _loaded = _load();
  }

  late final Future<void> _loaded;
  static const _kFills = 'fuel_fills';
  static const _kOdo = 'fuel_last_odo';

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    final raw = p.getString(_kFills);
    final odo = [
      p.getDouble(_kOdo),
      state.odoKm,
    ].nonNulls.fold<double?>(null, (a, b) => a == null ? b : math.max(a, b));
    state = FuelTank(
      odoKm: odo,
      fills: raw == null
          ? const []
          : [
              for (final m in jsonDecode(raw) as List)
                FillUp.fromMap(m as Map<String, dynamic>),
            ],
    );
  }

  Future<void> _save() async {
    final s = state;
    final p = await SharedPreferences.getInstance();
    await p.setString(
      _kFills,
      jsonEncode([for (final f in s.fills) f.toMap()]),
    );
    if (s.odoKm != null) await p.setDouble(_kOdo, s.odoKm!);
  }

  /// Called for every message from the bike; only acts on real progress.
  Future<void> sawOdometer(double km) async {
    if (km <= 0) return; // not received yet
    await _loaded;
    if (!mounted) return;
    final last = state.last;
    // Filled up just before connecting: this is the odometer at the pump.
    final adopt =
        last != null &&
        last.odoKm == null &&
        DateTime.now().difference(last.at).inMinutes < 60;
    final known = state.odoKm;
    if (!adopt && known != null && km - known < 0.5) return;
    state = FuelTank(
      odoKm: known == null ? km : math.max(known, km),
      fills: adopt
          ? [
              ...state.fills.take(state.fills.length - 1),
              FillUp(
                at: last.at,
                full: last.full,
                levelL: last.levelL,
                litres: last.litres,
                odoKm: km,
              ),
            ]
          : state.fills,
    );
    await _save();
  }

  /// [leftL] is what was estimated to be in the tank before.
  Future<void> fill({
    required bool full,
    double? litres,
    double? odoKm,
    double leftL = 0,
    DateTime? at,
  }) async {
    await _loaded;
    final odo = state.odoKm;
    state = FuelTank(
      odoKm: odoKm == null ? odo : math.max(odo ?? 0, odoKm),
      fills: [
        ...state.fills,
        FillUp(
          at: at ?? DateTime.now(),
          full: full,
          levelL: full
              ? kTankLitres
              : math.min(kTankLitres, leftL + (litres ?? 0)),
          litres: litres,
          odoKm: odoKm,
        ),
      ],
    );
    await _save();
  }

  Future<void> undoFill() async {
    if (state.fills.isEmpty) return;
    state = FuelTank(
      odoKm: state.odoKm,
      fills: state.fills.sublist(0, state.fills.length - 1),
    );
    await _save();
  }
}

final fuelTankProvider = StateNotifierProvider<FuelTankController, FuelTank>((
  ref,
) {
  final c = FuelTankController();
  ref.listen(telemetryProvider, (_, t) {
    final km = t.value?.odometerKm;
    if (km != null) c.sawOdometer(km);
  });
  return c;
});
