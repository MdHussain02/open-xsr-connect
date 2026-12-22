import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/ride.dart';
import '../../state/providers.dart';
import 'fuel_stats.dart';
import 'fuel_tank.dart';
import 'petrol_price.dart';

/// Used until the bike's own mileage is known.
const double kTypicalKmPerL = 45;

/// Kilometres per litre, and where the number comes from.
class Mileage {
  const Mileage(this.kmPerL, this.source);
  final double kmPerL;
  final MileageSource source;

  /// The rider's own number, else what the pump says, else the average of all
  /// rides with fuel data, else a typical one.
  factory Mileage.of(List<Ride> rides, double? own, {double? pump}) {
    if (own != null) return Mileage(own, MileageSource.rider);
    if (pump != null) return Mileage(pump, MileageSource.fillUps);
    final all = FuelSummary(rides);
    final avg = all.kmPerL;
    // Too few kilometres, or a number no such bike can do, says nothing.
    if (avg != null && all.km >= 20 && avg >= 15 && avg <= 90) {
      return Mileage(avg, MileageSource.rides);
    }
    return const Mileage(kTypicalKmPerL, MileageSource.typical);
  }
}

enum MileageSource {
  rider('the mileage you set'),
  fillUps('your mileage between fill-ups'),
  rides('your average mileage'),
  typical('a typical XSR155 mileage');

  const MileageSource(this.label);
  final String label;
}

/// What riding costs, each ride at the price of its own day.
class FuelCosts {
  const FuelCosts(this.prices, this.mileage);
  final PetrolPrices prices;
  final Mileage mileage;

  static bool measured(Ride r) => (r.fuelUsedL ?? 0) > 0;

  /// Litres from the bike, or from the distance when it wasn't connected.
  double litres(Ride r) =>
      measured(r) ? r.fuelUsedL! : r.distanceKm / mileage.kmPerL;

  /// Null while there is no price at all.
  double? of(Ride r) {
    final price = prices.on(r.startedAt);
    return price == null ? null : litres(r) * price;
  }

  double? sum(Iterable<Ride> rides) {
    if (prices.today == null) return null;
    return rides.fold<double>(0, (a, r) => a + (of(r) ?? 0));
  }

  /// The cost of a trip that hasn't been ridden yet, at today's price.
  double? trip(double km) {
    final price = prices.today;
    return price == null ? null : km / mileage.kmPerL * price;
  }

  /// Where a running period ends up if the riding goes on like this. Null
  /// for other periods, and when it has only just begun.
  double? forecast(double? soFar, Span span, DateTime now) {
    if (soFar == null || soFar <= 0 || !span.contains(now)) return null;
    final done = now.difference(span.start).inMinutes;
    final all = span.end.difference(span.start).inMinutes;
    if (all <= 24 * 60 || done < all * 0.2) return null;
    return soFar * all / done;
  }
}

final fuelCostsProvider = Provider<FuelCosts>((ref) {
  final prices = ref.watch(petrolPriceProvider);
  final rides = ref.watch(ridesProvider).value ?? const <Ride>[];
  final pump = ref.watch(fuelTankProvider.select((t) => t.kmPerL));
  return FuelCosts(prices, Mileage.of(rides, prices.kmPerL, pump: pump));
});

/// Litres left since the last fill-up. Recorded rides count, and so do
/// kilometres on the odometer that weren't recorded. Null without a fill-up.
double? fuelLeft(FuelTank tank, List<Ride> rides, FuelCosts costs) {
  final last = tank.last;
  if (last == null) return null;
  final perL = costs.mileage.kmPerL;
  // The scale of the bike's own fuel data is a guess, so a mileage measured
  // at the pump or set by the rider beats it.
  final trusted =
      costs.mileage.source == MileageSource.rider ||
      costs.mileage.source == MileageSource.fillUps;
  var km = 0.0, used = 0.0;
  for (final r in rides) {
    if (r.startedAt.isBefore(last.at)) continue;
    km += r.distanceKm;
    used += trusted ? r.distanceKm / perL : costs.litres(r);
  }
  final from = last.odoKm, to = tank.odoKm;
  if (from != null && to != null) used += math.max(0, to - from - km) / perL;
  return (last.levelL - used).clamp(0, kTankLitres).toDouble();
}

final fuelLeftProvider = Provider<double?>(
  (ref) => fuelLeft(
    ref.watch(fuelTankProvider),
    ref.watch(ridesProvider).value ?? const <Ride>[],
    ref.watch(fuelCostsProvider),
  ),
);
