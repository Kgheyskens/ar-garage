import '../models/models.dart';

class Totals {
  final double price;
  final Stats stats;
  const Totals(this.price, this.stats);
}

/// Prijs en rijstats van een build. Flutter is hier eigenaar van (zie CONTRACT.md).
Totals computeTotals(CarModel car, CarColor? color, Iterable<Part> parts) {
  var price = car.basePrice + (color?.extraPrice ?? 0);
  var stats = car.baseStats;
  var superBoost = false;
  for (final p in parts) {
    price += p.price;
    stats = stats + p.statModifiers;
    superBoost |= p.superBoost;
  }
  // SUPERboost (limited edition): stats mogen boven 100
  return Totals(price, stats.clamped(superBoost ? kSuperCap : 100));
}

String formatPrice(double v) {
  final s = v.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return '€ $b';
}

/// Beloning na een race: per gereden ronde, een finishbonus en extra bij een persoonlijk record.
class RaceReward {
  static const perLap = 600;
  static const finish = 1000;
  static const personalBest = 1500;
  /// Podiumbonus tegen de bots: 1e, 2e, 3e plaats.
  static const podium = [1500, 800, 400];

  final int laps;
  final bool newPersonalBest;
  final int? place; // plaats tegen de bots (null = zonder bots)
  const RaceReward(this.laps, this.newPersonalBest, [this.place]);

  int get podiumBonus => place != null && place! >= 1 && place! <= 3 ? podium[place! - 1] : 0;

  int get total => laps * perLap + finish + (newPersonalBest ? personalBest : 0) + podiumBonus;
}

String formatLap(int ms) {
  final m = ms ~/ 60000;
  final s = (ms % 60000) ~/ 1000;
  final cs = (ms % 1000) ~/ 10;
  return '$m:${s.toString().padLeft(2, '0')}.${cs.toString().padLeft(2, '0')}';
}
