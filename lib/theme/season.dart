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

/// Hoeveel thema-decoratie de hoofdschermen krijgen.
/// calm = rustig (standaard): gekleurde titelbalk en een paar zwevende deeltjes áchter de inhoud.
/// party = feestelijk: ook de slinger, de strook boven de navigatie en meer deeltjes.
/// off = enkel de kleuren van het thema.
enum Decor { calm, party, off }

Decor decorFrom(String v) => switch (v) {
      'party' => Decor.party,
      'off' => Decor.off,
      _ => Decor.calm,
    };

@immutable
class SeasonState {
  final Season season;
  final bool carDeco; // versiering op de auto in AR
  final bool icon; // app-icoon meewisselen
  final Decor decor; // hoeveel decoratie op de schermen

  const SeasonState(this.season, {this.carDeco = true, this.icon = true, this.decor = Decor.calm});

  /// Payload voor Unity (setTheme, zie docs/CONTRACT.md).
  Map<String, dynamic> get unityPayload => {'theme': season.name, 'carDeco': carDeco};

  @override
  bool operator ==(Object other) =>
      other is SeasonState && other.season == season && other.carDeco == carDeco && other.icon == icon && other.decor == decor;

  @override
  int get hashCode => Object.hash(season, carDeco, icon, decor);
}

/// Het actieve thema voor de hele app. Wordt gezet vanuit de instellingen (zie app.dart).
final ValueNotifier<SeasonState> seasonNotifier = ValueNotifier(SeasonState(seasonForDate(DateTime.now())));

Season get currentSeason => seasonNotifier.value.season;

/// Zet het thema vanuit de instellingen (theme = auto | off | christmas | ..., decor = calm | party | off).
void applySeasonSettings({required String theme, required bool car, required bool icon, String decor = 'calm'}) {
  seasonNotifier.value = SeasonState(resolveSeason(theme), carDeco: car, icon: icon, decor: decorFrom(decor));
}

// ------------------------------------------------------------------ kleuren

const _brandRed = Color(0xFFF11B1F);

ThemeData themeFor(Season s) {
  final (primary, onPrimary, secondary, surface, background) = switch (s) {
    Season.none => (_brandRed, Colors.white, _brandRed, const Color(0xFF16161A), const Color(0xFF0C0C0E)),
    Season.christmas => (const Color(0xFFE5333A), Colors.white, const Color(0xFF2BB35A), const Color(0xFF131C17), const Color(0xFF0A110D)),
    Season.halloween => (const Color(0xFFFF8A2A), Colors.black, const Color(0xFFA35BFF), const Color(0xFF1A1422), const Color(0xFF0E0A13)),
    Season.easter => (const Color(0xFFF7A8C8), const Color(0xFF2A1020), const Color(0xFFA8E6CF), const Color(0xFF1A1922), const Color(0xFF100F17)),
    Season.toon => (const Color(0xFFFFD400), Colors.black, const Color(0xFF00C2FF), const Color(0xFF1D1934), const Color(0xFF120F25)),
    Season.desert => (const Color(0xFFE38A45), Colors.black, const Color(0xFFF2C14E), const Color(0xFF221A15), const Color(0xFF15100C)),
    Season.cars => (const Color(0xFFE0342B), Colors.white, const Color(0xFFF5C400), const Color(0xFF211716), const Color(0xFF140D0C)),
  };
  // iets lichtere vlakken voor kaarten en de navigatie, afgeleid van de achtergrond
  final card = Color.lerp(surface, Colors.white, 0.035)!;
  final high = Color.lerp(surface, Colors.white, 0.08)!;
  final outline = Colors.white.withValues(alpha: 0.07);
  final scheme = ColorScheme.fromSeed(
    seedColor: primary,
    brightness: Brightness.dark,
    primary: primary,
    onPrimary: onPrimary,
    secondary: secondary,
    surface: background,
    surfaceContainerLowest: background,
    surfaceContainerLow: surface,
    surfaceContainer: card,
    surfaceContainerHigh: high,
    surfaceContainerHighest: Color.lerp(surface, Colors.white, 0.12)!,
    outlineVariant: outline,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: Brightness.dark);
  final text = base.textTheme.copyWith(
    titleLarge: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
    titleMedium: base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    headlineSmall: base.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.4),
    bodySmall: base.textTheme.bodySmall?.copyWith(color: Colors.white60),
  );
  final round16 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  return base.copyWith(
    scaffoldBackgroundColor: background,
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(color: Colors.white),
    ),
    cardTheme: CardThemeData(
      color: card,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: outline)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 66,
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: primary.withValues(alpha: 0.18),
      labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
      iconTheme: WidgetStateProperty.resolveWith((st) =>
          IconThemeData(color: st.contains(WidgetState.selected) ? primary : Colors.white54, size: 24)),
      labelTextStyle: WidgetStatePropertyAll(text.labelMedium?.copyWith(fontWeight: FontWeight.w600)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 50), shape: round16, textStyle: const TextStyle(fontWeight: FontWeight.w700)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50), shape: round16, side: BorderSide(color: Colors.white.withValues(alpha: 0.15))),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: primary,
      foregroundColor: onPrimary,
      elevation: 2,
      shape: round16,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: high,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      labelStyle: text.labelMedium,
    ),
    listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 2)),
    dividerTheme: DividerThemeData(color: outline, thickness: 1, space: 1),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: surface, surfaceTintColor: Colors.transparent),
    dialogTheme: DialogThemeData(backgroundColor: surface, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: round16),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: primary, linearTrackColor: Colors.white.withValues(alpha: 0.08)),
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
