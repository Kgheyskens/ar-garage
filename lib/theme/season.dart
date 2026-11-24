import 'package:flutter/material.dart';

/// Thema's. Seizoenen (kerst, halloween, pasen) volgen standaard de datum (instelling "Automatisch");
/// toon en woestijn zijn vaste thema's die je zelf kiest. In Instellingen kan je elk thema vastzetten
/// (handig om te testen of te demonstreren) of alles uitzetten.
enum Season { none, christmas, halloween, easter, toon, desert, cars }

extension SeasonInfo on Season {
  String get label => switch (this) {
        Season.none => 'Geen',
        Season.christmas => 'Kerst',
        Season.halloween => 'Halloween',
        Season.easter => 'Pasen',
        Season.toon => 'Toon',
        Season.desert => 'Woestijn',
        Season.cars => 'Cars',
      };

  /// Seizoen (aan een periode gebonden) of vast thema.
  bool get dated => this == Season.christmas || this == Season.halloween || this == Season.easter;

  String get emoji => switch (this) {
        Season.none => '',
        Season.christmas => '🎄',
        Season.halloween => '🎃',
        Season.easter => '🐣',
        Season.toon => '💥',
        Season.desert => '🌵',
        Season.cars => '🏁',
      };

  /// Wanneer het thema vanzelf actief is (voor de uitleg in Instellingen).
  String get period => switch (this) {
        Season.none => '',
        Season.christmas => '1 december – 6 januari',
        Season.halloween => '15 oktober – 2 november',
        Season.easter => 'rond Pasen (10 dagen ervoor tot 8 dagen erna)',
        Season.toon || Season.desert || Season.cars => 'altijd (vast thema)',
      };

  /// Naam van het app-icoon (activity-alias in AndroidManifest.xml).
  String get iconName => switch (this) {
        Season.none => 'default',
        Season.cars => 'desert', // geen eigen icoon: dat van de woestijn
        _ => name,
      };
}

/// Paaszondag (Gregoriaanse kalender, anonieme algoritme / Meeus).
DateTime easterSunday(int y) {
  final a = y % 19, b = y ~/ 100, c = y % 100, d = b ~/ 4, e = b % 4;
  final f = (b + 8) ~/ 25, g = (b - f + 1) ~/ 3;
  final h = (19 * a + b - d - g + 15) % 30;
  final i = c ~/ 4, k = c % 4;
  final l = (32 + 2 * e + 2 * i - h - k) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final month = (h + l - 7 * m + 114) ~/ 31;
  final day = ((h + l - 7 * m + 114) % 31) + 1;
  return DateTime(y, month, day);
}

Season seasonForDate(DateTime now) {
  final y = now.year;
  final day = DateTime(y, now.month, now.day);
  bool between(DateTime a, DateTime b) => !day.isBefore(a) && !day.isAfter(b);
  if (between(DateTime(y, 12, 1), DateTime(y, 12, 31)) || between(DateTime(y, 1, 1), DateTime(y, 1, 6))) {
    return Season.christmas;
  }
  if (between(DateTime(y, 10, 15), DateTime(y, 11, 2))) return Season.halloween;
  final e = easterSunday(y);
  if (between(e.subtract(const Duration(days: 10)), e.add(const Duration(days: 8)))) return Season.easter;
  return Season.none;
}

/// Instelling → thema. mode: auto | off | christmas | halloween | easter | toon | desert
Season resolveSeason(String mode, [DateTime? now]) => switch (mode) {
      'off' => Season.none,
      'christmas' => Season.christmas,
      'halloween' => Season.halloween,
      'easter' => Season.easter,
      'toon' => Season.toon,
      'desert' => Season.desert,
      'cars' => Season.cars,
      _ => seasonForDate(now ?? DateTime.now()),
    };

@immutable
class SeasonState {
  final Season season;
  final bool carDeco; // versiering op de auto in AR
  final bool icon; // app-icoon meewisselen

  const SeasonState(this.season, {this.carDeco = true, this.icon = true});

  /// Payload voor Unity (setTheme, zie docs/CONTRACT.md).
  Map<String, dynamic> get unityPayload => {'theme': season.name, 'carDeco': carDeco};

  @override
  bool operator ==(Object other) =>
      other is SeasonState && other.season == season && other.carDeco == carDeco && other.icon == icon;

  @override
  int get hashCode => Object.hash(season, carDeco, icon);
}

/// Het actieve thema voor de hele app. Wordt gezet vanuit de instellingen (zie app.dart).
final ValueNotifier<SeasonState> seasonNotifier = ValueNotifier(SeasonState(seasonForDate(DateTime.now())));

Season get currentSeason => seasonNotifier.value.season;

/// Zet het thema vanuit de instellingen (theme = auto | off | christmas | halloween | easter).
void applySeasonSettings({required String theme, required bool car, required bool icon}) {
  seasonNotifier.value = SeasonState(resolveSeason(theme), carDeco: car, icon: icon);
}

// ------------------------------------------------------------------ kleuren

const _brandRed = Color(0xFFF11B1F);

ThemeData themeFor(Season s) {
  final (primary, onPrimary, secondary, surface, background) = switch (s) {
    Season.none => (_brandRed, Colors.white, _brandRed, const Color(0xFF121212), const Color(0xFF0A0A0A)),
    Season.christmas => (_brandRed, Colors.white, const Color(0xFF2BB35A), const Color(0xFF0F1A13), const Color(0xFF07110A)),
    Season.halloween => (const Color(0xFFFF7A1A), Colors.black, const Color(0xFFA35BFF), const Color(0xFF181021), const Color(0xFF0C0812)),
    Season.easter => (const Color(0xFFF7A8C8), const Color(0xFF2A1020), const Color(0xFFA8E6CF), const Color(0xFF17161F), const Color(0xFF0E0D16)),
    Season.toon => (const Color(0xFFFFD400), Colors.black, const Color(0xFF00C2FF), const Color(0xFF1C1736), const Color(0xFF110D26)),
    Season.desert => (const Color(0xFFE07A2E), Colors.black, const Color(0xFFF2C14E), const Color(0xFF241A14), const Color(0xFF160F0B)),
    Season.cars => (const Color(0xFFD7261E), Colors.white, const Color(0xFFF5C400), const Color(0xFF231614), const Color(0xFF150C0B)),
  };
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
      primary: primary,
      onPrimary: onPrimary,
      secondary: secondary,
      surface: surface,
    ),
    scaffoldBackgroundColor: background,
  );
}

/// Namen van de computer-tegenstanders, passend bij het thema.
List<String> botNames(Season s) => switch (s) {
      Season.christmas => ['Rudolf', 'Sneeuwvlok', 'Elf Elvis', 'Klaas', 'Ster'],
      Season.halloween => ['Spookie', 'Vampier Vic', 'Heks Hazel', 'Pompoen Piet', 'Mummie Max'],
      Season.easter => ['Paashaas', 'Kuiken Kiki', 'Eitje', 'Lente', 'Tulp'],
      Season.toon => ['Zoef', 'Boing', 'Kaboem', 'Piep', 'Wobbel'],
      Season.desert => ['Sheriff Sam', 'Dusty', 'Cactus Kate', 'Rodeo Rick', 'Coyote'],
      Season.cars => ['Turbo', 'Piston', 'Gasklep', 'Bougie', 'Uitlaat'],
      Season.none => ['Max', 'Lotte', 'Senna', 'Noor', 'Jules'],
    };

/// Afbeelding van een auto in de catalogus, in het actieve thema
/// (assets/cars/themes/<thema>/<assetKey>.png, gemaakt met tools/models/theme_thumbs.py).
String carImage(String assetKey, [Season? season]) {
  final s = season ?? currentSeason;
  return s == Season.none ? 'assets/cars/$assetKey.png' : 'assets/cars/themes/${s.name}/$assetKey.png';
}
