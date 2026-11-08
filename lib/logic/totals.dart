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
  for (final p in parts) {
    price += p.price;
    stats = stats + p.statModifiers;
  }
  return Totals(price, stats.clamped());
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

  final int laps;
  final bool newPersonalBest;
  const RaceReward(this.laps, this.newPersonalBest);

  int get total => laps * perLap + finish + (newPersonalBest ? personalBest : 0);
}

String formatLap(int ms) {
  final m = ms ~/ 60000;
  final s = (ms % 60000) ~/ 1000;
  final cs = (ms % 1000) ~/ 10;
  return '$m:${s.toString().padLeft(2, '0')}.${cs.toString().padLeft(2, '0')}';
}
