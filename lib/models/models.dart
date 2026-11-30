import 'package:cloud_firestore/cloud_firestore.dart';

typedef Doc = DocumentSnapshot<Map<String, dynamic>>;

double _d(dynamic v) => (v as num?)?.toDouble() ?? 0;

/// Slots zoals in docs/CONTRACT.md (zelfde volgorde als in de garage).
const kSlots = ['wheels', 'spoiler', 'front', 'skirts', 'rear', 'exhaust', 'roof', 'mirrors', 'decal', 'stance', 'tint'];
const kSlotLabels = {
  'wheels': 'Velgen',
  'spoiler': 'Spoiler',
  'front': 'Voorkant',
  'skirts': 'Sideskirts',
  'rear': 'Diffuser',
  'exhaust': 'Uitlaat',
  'roof': 'Dak',
  'mirrors': 'Spiegels',
  'decal': 'Striping',
  'stance': 'Verlaging',
  'tint': 'Ruiten',
};

/// PvP: één speler in een race-lobby (zie PvpRepository en CONTRACT.md).
class PvpPlayer {
  final String uid, name;
  final int slot; // startplaats (0 = host)
  final bool live; // staat op de grid, klaar om te starten
  final int? finishedMs; // totale racetijd, null = nog bezig
  final Map<String, dynamic> car; // carAssetKey, colorHex, colorFinish, parts, partColors (voor Unity)

  const PvpPlayer({required this.uid, required this.name, required this.slot, required this.live, this.finishedMs, this.car = const {}});

  factory PvpPlayer.fromMap(String uid, Map<String, dynamic> m) => PvpPlayer(
        uid: uid,
        name: m['name'] ?? '',
        slot: (m['slot'] as num?)?.toInt() ?? 0,
        live: m['live'] == true,
        finishedMs: (m['finishedMs'] as num?)?.toInt(),
        car: Map<String, dynamic>.from(m['car'] ?? const {}),
      );
}

class PvpRace {
  final String code, hostUid, trackId;
  final String status; // lobby | racing
  final int round; // telt op bij elke (re)start
  final List<PvpPlayer> players; // gesorteerd op slot

  const PvpRace({required this.code, required this.hostUid, required this.trackId, required this.status, required this.round, required this.players});

  factory PvpRace.fromDoc(Doc d) {
    final m = d.data()!;
    final players = [
      for (final e in Map<String, dynamic>.from(m['players'] ?? const {}).entries)
        PvpPlayer.fromMap(e.key, Map<String, dynamic>.from(e.value as Map)),
    ]..sort((a, b) => a.slot.compareTo(b.slot));
    return PvpRace(
      code: d.id,
      hostUid: m['hostUid'] ?? '',
      trackId: m['trackId'] ?? '',
      status: m['status'] ?? 'lobby',
      round: (m['round'] as num?)?.toInt() ?? 0,
      players: players,
    );
  }

  PvpPlayer? player(String uid) => players.where((p) => p.uid == uid).firstOrNull;
  bool get allLive => players.length >= 2 && players.every((p) => p.live);
}

/// Besturing en beeld, zelf in te stellen (Profiel ▸ Instellingen). Bewaard in users/{uid}.settings.
class ControlSettings {
  /// joystick = vaste joystick (hele helft = stuurzone), wheel = stuurwiel, buttons = ◀ ▶ knoppen
  final String steering;
  /// pedals = GAS/REM-knoppen, slider = schuiver (omhoog = gas, omlaag = rem, traploos)
  final String throttle;
  final double sensitivity; // 0,5 .. 1,5: hoe snel je vol uitstuurt
  final bool swapSides; // sturen rechts, gas/rem links
  final String quality; // auto | low | high (grafische kwaliteit in de race)
  /// Thema: auto (seizoen volgens de datum) | off | christmas | halloween | easter | toon | desert
  final String theme;
  final bool themeCar; // versiering op de auto (gewei, heksenhoed, konijnenoren)
  final bool themeIcon; // app-icoon meewisselen met het thema
  /// Hoeveel thema-decoratie op de schermen: calm (rustig, standaard) | party (feestelijk) | off
  final String themeDecor;
  final bool haptics; // trillen in de race (crash, kerbs, start, ronde)
  final String botLevel; // easy | normal | hard: hoe snel de computer-tegenstanders zijn
  final bool music; // achtergrondmuziek in de app (per thema)
  final double musicVolume; // 0..1, bovenop het mediavolume van de gsm

  const ControlSettings({
    this.steering = 'joystick',
    this.throttle = 'pedals',
    this.sensitivity = 1.0,
    this.swapSides = false,
    this.quality = 'auto',
    this.theme = 'auto',
    this.themeCar = true,
    this.themeIcon = true,
    this.themeDecor = 'calm',
    this.haptics = true,
    this.botLevel = 'normal',
    this.music = true,
    this.musicVolume = 1.0,
  });

  factory ControlSettings.fromMap(Map<String, dynamic>? m) => ControlSettings(
        steering: m?['steering'] ?? 'joystick',
        throttle: m?['throttle'] ?? 'pedals',
        sensitivity: (m?['sensitivity'] as num?)?.toDouble() ?? 1.0,
        swapSides: m?['swapSides'] == true,
        quality: m?['quality'] ?? 'auto',
        theme: m?['theme'] ?? 'auto',
        themeCar: m?['themeCar'] != false,
        themeIcon: m?['themeIcon'] != false,
        themeDecor: m?['themeDecor'] ?? 'calm',
        haptics: m?['haptics'] != false,
        botLevel: m?['botLevel'] ?? 'normal',
        music: m?['music'] != false,
        musicVolume: (m?['musicVolume'] as num?)?.toDouble() ?? 1.0,
      );

  Map<String, dynamic> toMap() => {
        'steering': steering,
        'throttle': throttle,
        'sensitivity': sensitivity,
        'swapSides': swapSides,
        'quality': quality,
        'theme': theme,
        'themeCar': themeCar,
        'themeIcon': themeIcon,
        'themeDecor': themeDecor,
        'haptics': haptics,
        'botLevel': botLevel,
        'music': music,
        'musicVolume': musicVolume,
      };

  ControlSettings copyWith({
    String? steering,
    String? throttle,
    double? sensitivity,
    bool? swapSides,
    String? quality,
    String? theme,
    bool? themeCar,
    bool? themeIcon,
    String? themeDecor,
    bool? haptics,
    String? botLevel,
    bool? music,
    double? musicVolume,
  }) =>
      ControlSettings(
        steering: steering ?? this.steering,
        throttle: throttle ?? this.throttle,
        sensitivity: sensitivity ?? this.sensitivity,
        swapSides: swapSides ?? this.swapSides,
        quality: quality ?? this.quality,
        theme: theme ?? this.theme,
        themeCar: themeCar ?? this.themeCar,
        themeIcon: themeIcon ?? this.themeIcon,
        themeDecor: themeDecor ?? this.themeDecor,
        haptics: haptics ?? this.haptics,
        botLevel: botLevel ?? this.botLevel,
        music: music ?? this.music,
        musicVolume: musicVolume ?? this.musicVolume,
      );
}

/// Uitdaging: met een bepaalde auto een circuit rijden onder een doeltijd (totale racetijd).
/// De doeltijden komen uit tools/race/challenges.py (simulator × 1,4, dus haalbaar).
class Challenge {
  final String id, title, description, carId, trackId;
  final int laps, targetMs, reward, order;
  /// Seizoensuitdaging: enkel speelbaar als dat thema actief is (christmas/halloween/easter). null = altijd.
  final String? season;
  /// Limited-edition beloningen (part-id's en color-id's), bovenop de credits.
  final List<String> rewardParts, rewardColors;

  const Challenge({
    required this.id,
    required this.title,
    required this.description,
    required this.carId,
    required this.trackId,
    required this.laps,
    required this.targetMs,
    required this.reward,
    this.order = 0,
    this.season,
    this.rewardParts = const [],
    this.rewardColors = const [],
  });

  bool get seasonal => season != null;

  factory Challenge.fromDoc(Doc d) {
    final m = d.data()!;
    return Challenge(
      id: d.id,
      title: m['title'] ?? '',
      description: m['description'] ?? '',
      carId: m['carId'] ?? '',
      trackId: m['trackId'] ?? '',
      laps: (m['laps'] as num?)?.toInt() ?? 1,
      targetMs: (m['targetMs'] as num?)?.toInt() ?? 0,
      reward: (m['reward'] as num?)?.toInt() ?? 0,
      order: (m['order'] as num?)?.toInt() ?? 0,
      season: m['season'] as String?,
      rewardParts: List<String>.from(m['rewardParts'] ?? const []),
      rewardColors: List<String>.from(m['rewardColors'] ?? const []),
    );
  }
}

/// Bonus voor de winnaar van een PvP-race (bovenop de gewone racebeloning).
const kPvpWinBonus = 1500;

/// Slots waarvan je de kleur zelf (gratis) kan kiezen. Verlaging en ruiten hebben geen eigen kleur.
const kColorableSlots = {'wheels', 'spoiler', 'front', 'skirts', 'rear', 'exhaust', 'roof', 'mirrors', 'decal'};

/// Gratis kleuren voor onderdelen (naam, hex). Daarnaast: "Origineel" en "Lak" (= kleur van de auto).
const kPartPalette = [
  ('Zwart', '#111111'),
  ('Grafiet', '#2B2E33'),
  ('Gunmetal', '#4A4E55'),
  ('Zilver', '#B8BCC2'),
  ('Wit', '#F2F2F2'),
  ('Rood', '#E10600'),
  ('Bordeaux', '#6D0F1F'),
  ('Oranje', '#FF6A00'),
  ('Geel', '#FFC300'),
  ('Limoen', '#9BE000'),
  ('Groen', '#1E8E3E'),
  ('Petrol', '#0F6B6B'),
  ('Lichtblauw', '#2E9BFF'),
  ('Blauw', '#1F3A93'),
  ('Navy', '#101C3D'),
  ('Paars', '#6C2BD9'),
  ('Roze', '#FF4FA3'),
  ('Goud', '#C9A13B'),
  ('Roségoud', '#C98B76'),
  ('Brons', '#8C5A2E'),
  ('Koper', '#B5622E'),
];

/// Afwerkingen voor een onderdeelkleur (gratis). null = de afwerking van het onderdeel zelf houden.
/// In partColors: "#RRGGBB|chrome" (zie CONTRACT.md).
const kPartFinishes = [
  (null, 'Eigen'),
  ('gloss', 'Glans'),
  ('metallic', 'Metallic'),
  ('matte', 'Mat'),
  ('chrome', 'Chroom'),
  ('pearl', 'Parel'),
  ('glitter', 'Glitter'),
];

/// "#RRGGBB|finish" → (hex, finish)
(String, String?) splitPartColor(String value) {
  final i = value.indexOf('|');
  return i < 0 ? (value, null) : (value.substring(0, i), value.substring(i + 1));
}

/// Waarde in partColors die "zelfde kleur als de auto" betekent.
const kPartColorPaint = 'paint';

/// Startbudget van een nieuwe speler.
const kStartCredits = 10000;

/// Saldo en wat de speler al gekocht heeft (users/{uid}).
class Wallet {
  final int credits;
  final Set<String> parts; // assetKeys / part-id's
  final Set<String> colors; // color-id's
  final Set<String> cars; // vrijgekochte carModel-id's
  final Set<String> challenges; // voltooide uitdagingen

  const Wallet({this.credits = 0, this.parts = const {}, this.colors = const {}, this.cars = const {}, this.challenges = const {}});

  factory Wallet.fromDoc(Doc d) {
    final m = d.data() ?? const {};
    return Wallet(
      credits: (m['credits'] as num?)?.toInt() ?? 0,
      parts: Set<String>.from(m['ownedParts'] ?? const []),
      colors: Set<String>.from(m['ownedColors'] ?? const []),
      cars: Set<String>.from(m['ownedCars'] ?? const []),
      challenges: Set<String>.from(m['completedChallenges'] ?? const []),
    );
  }

  // limited edition: enkel van jou als je ze gewonnen hebt (ook al kosten ze niets)
  bool ownsPart(Part p) => (!p.limited && p.price <= 0) || parts.contains(p.id);
  bool ownsColor(CarColor c) => (!c.limited && c.extraPrice <= 0) || colors.contains(c.id);
  bool ownsCar(CarModel c) => c.unlockPrice <= 0 || cars.contains(c.id);
}

class Stats {
  final double grip, topSpeed, acceleration;
  const Stats({this.grip = 0, this.topSpeed = 0, this.acceleration = 0});

  factory Stats.fromMap(Map<String, dynamic>? m) => Stats(
        grip: _d(m?['grip']),
        topSpeed: _d(m?['topSpeed']),
        acceleration: _d(m?['acceleration']),
      );

  Map<String, dynamic> toMap() => {'grip': grip, 'topSpeed': topSpeed, 'acceleration': acceleration};

  Stats operator +(Stats o) =>
      Stats(grip: grip + o.grip, topSpeed: topSpeed + o.topSpeed, acceleration: acceleration + o.acceleration);

  /// Normaal max. 100; met een SUPERboost-onderdeel tot [kSuperCap].
  Stats clamped([double max = 100]) => Stats(
        grip: grip.clamp(0, max).toDouble(),
        topSpeed: topSpeed.clamp(0, max).toDouble(),
        acceleration: acceleration.clamp(0, max).toDouble(),
      );

  bool get isSuper => grip > 100 || topSpeed > 100 || acceleration > 100;
}

/// Bovengrens van de stats met een SUPERboost-onderdeel (limited edition).
const double kSuperCap = 130;

class CarModel {
  final String id, brand, model, variant, modelTargetName, assetKey, thumbnailUrl;
  final double basePrice; // catalogusprijs van de echte auto (enkel info)
  final Stats baseStats; // eigen basisstats per auto (onderdelen tellen erbij op)
  final int unlockPrice; // in-game geld om de auto vrij te kopen (0 = gratis, je startauto)
  final int order; // volgorde in de carrousel

  const CarModel({
    required this.id,
    required this.brand,
    required this.model,
    required this.variant,
    required this.modelTargetName,
    required this.assetKey,
    required this.thumbnailUrl,
    required this.basePrice,
    required this.baseStats,
    this.unlockPrice = 0,
    this.order = 0,
  });

  String get displayName => '$brand $model${variant.isEmpty ? '' : ' $variant'}';

  factory CarModel.fromDoc(Doc d) {
    final m = d.data()!;
    return CarModel(
      id: d.id,
      brand: m['brand'] ?? '',
      model: m['model'] ?? '',
      variant: m['variant'] ?? '',
      modelTargetName: m['modelTargetName'] ?? '',
      assetKey: m['assetKey'] ?? d.id,
      thumbnailUrl: m['thumbnailUrl'] ?? '',
      basePrice: _d(m['basePrice']),
      baseStats: Stats.fromMap(m['baseStats']),
      unlockPrice: (m['unlockPrice'] as num?)?.toInt() ?? 0,
      order: (m['order'] as num?)?.toInt() ?? 0,
    );
  }
}

class Part {
  final String id, slot, name, assetKey;
  final double price;
  final List<String> compatibleModelIds;
  final Stats statModifiers;
  /// Limited edition: niet te koop, enkel te winnen met een seizoensuitdaging.
  final bool limited;
  final String? season;
  /// SUPERboost: stats mogen boven 100 (tot kSuperCap).
  final bool superBoost;

  const Part({
    required this.id,
    required this.slot,
    required this.name,
    required this.assetKey,
    required this.price,
    required this.compatibleModelIds,
    required this.statModifiers,
    this.limited = false,
    this.season,
    this.superBoost = false,
  });

  factory Part.fromDoc(Doc d) {
    final m = d.data()!;
    return Part(
      id: d.id,
      slot: m['slot'] ?? '',
      name: m['name'] ?? '',
      assetKey: m['assetKey'] ?? d.id,
      price: _d(m['price']),
      compatibleModelIds: List<String>.from(m['compatibleModelIds'] ?? const []),
      statModifiers: Stats.fromMap(m['statModifiers']),
      limited: m['limited'] == true,
      season: m['season'] as String?,
      superBoost: m['superBoost'] == true,
    );
  }
}

class CarColor {
  final String id, name, hex, finish;
  final double extraPrice;
  final bool limited; // enkel te winnen met een seizoensuitdaging
  final String? season;

  const CarColor({
    required this.id,
    required this.name,
    required this.hex,
    required this.finish,
    required this.extraPrice,
    this.limited = false,
    this.season,
  });

  factory CarColor.fromDoc(Doc d) {
    final m = d.data()!;
    return CarColor(
      id: d.id,
      name: m['name'] ?? '',
      hex: m['hex'] ?? '#FFFFFF',
      finish: m['finish'] ?? 'gloss',
      extraPrice: _d(m['extraPrice']),
      limited: m['limited'] == true,
      season: m['season'] as String?,
    );
  }
}

class Configuration {
  final String? id;
  final String userId, name, carModelId, colorId;
  final Map<String, String> parts; // slot → part assetKey
  final Map<String, String> partColors; // slot → "#RRGGBB" of "paint" (gratis); ontbreekt = originele kleur
  final String? paintFinish; // afwerking van de lak (gratis): gloss, metallic, matte, chrome, pearl, glitter; null = die van de kleur
  final double totalPrice;
  final Stats stats;
  final bool isFavorite, isPublic;
  final int likes;
  final List<String> likedBy; // uids die deze build geliket hebben

  const Configuration({
    this.id,
    required this.userId,
    required this.name,
    required this.carModelId,
    required this.colorId,
    required this.parts,
    this.partColors = const {},
    this.paintFinish,
    required this.totalPrice,
    required this.stats,
    this.isFavorite = false,
    this.isPublic = false,
    this.likes = 0,
    this.likedBy = const [],
  });

  factory Configuration.fromDoc(Doc d) {
    final m = d.data()!;
    return Configuration(
      id: d.id,
      userId: m['userId'] ?? '',
      name: m['name'] ?? '',
      carModelId: m['carModelId'] ?? '',
      colorId: m['colorId'] ?? '',
      parts: Map<String, String>.from(m['parts'] ?? const {}),
      partColors: Map<String, String>.from(m['partColors'] ?? const {}),
      paintFinish: m['paintFinish'] as String?,
      totalPrice: _d(m['totalPrice']),
      stats: Stats.fromMap(m['stats']),
      isFavorite: m['isFavorite'] ?? false,
      isPublic: m['isPublic'] ?? false,
      likes: (m['likes'] as num?)?.toInt() ?? 0,
      likedBy: List<String>.from(m['likedBy'] ?? const []),
    );
  }

  /// Velden die de eigenaar bewaart. likes/likedBy horen hier NIET bij:
  /// die worden enkel via like()/unlike() aangepast (zie firestore.rules).
  Map<String, dynamic> toMap() => {
        'userId': userId,
        'name': name,
        'carModelId': carModelId,
        'colorId': colorId,
        'parts': parts,
        'partColors': partColors,
        'paintFinish': paintFinish,
        'totalPrice': totalPrice,
        'stats': stats.toMap(),
        'isFavorite': isFavorite,
        'isPublic': isPublic,
      };
}

/// Namen van de Image Targets van de geprinte posters.
const kPosterTargets = {'spa', 'zandvoort', 'monza', 'imola', 'interlagos', 'hungaroring', 'marinabay', 'jeddah', 'monaco'};

class Track {
  final String id, name, imageTargetName, difficulty, thumbnailUrl, country;
  final int laps;
  final double realLengthKm; // lengte van het echte circuit
  /// Eigen live-instellingen (Unity: Resources/Tracks/<layoutId>.track.json: lengte, wegbreedte, bochtstraal).
  /// Zonder layoutId gebruikt de live race de standaardwaarden van RaceWorld.
  final String? layoutId;

  /// Geen eigen poster (imageTargetName leeg): start met eender welke poster.
  bool get anyPoster => imageTargetName.isEmpty;

  /// Hoort deze gescande poster bij dit circuit?
  bool matchesPoster(String? target) => anyPoster ? kPosterTargets.contains(target) : target == imageTargetName;

  const Track({
    required this.id,
    required this.name,
    required this.imageTargetName,
    required this.difficulty,
    required this.thumbnailUrl,
    required this.laps,
    this.country = '',
    this.realLengthKm = 0,
    this.layoutId,
  });

  factory Track.fromDoc(Doc d) {
    final m = d.data()!;
    return Track(
      id: d.id,
      name: m['name'] ?? '',
      imageTargetName: m['imageTargetName'] ?? '',
      difficulty: m['difficulty'] ?? '',
      thumbnailUrl: m['thumbnailUrl'] ?? '',
      laps: (m['laps'] as num?)?.toInt() ?? 3,
      country: m['country'] ?? '',
      realLengthKm: _d(m['realLengthKm']),
      layoutId: m['layoutId'] as String?,
    );
  }
}

class LapTime {
  final String? id;
  final String userId, displayName, configurationId, trackId;
  final int lapMs;

  const LapTime({
    this.id,
    required this.userId,
    required this.displayName,
    required this.configurationId,
    required this.trackId,
    required this.lapMs,
  });

  factory LapTime.fromDoc(Doc d) {
    final m = d.data()!;
    return LapTime(
      id: d.id,
      userId: m['userId'] ?? '',
      displayName: m['displayName'] ?? '',
      configurationId: m['configurationId'] ?? '',
      trackId: m['trackId'] ?? '',
      lapMs: (m['lapMs'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toMap() => {
        'userId': userId,
        'displayName': displayName,
        'configurationId': configurationId,
        'trackId': trackId,
        'lapMs': lapMs,
      };
}


/// Een opgenomen race voor de ghost-auto (ghosts/{uid}_{trackId} en ghostRecords/{trackId}).
/// De volledige race (alle rondes): je moet de totale tijd verslaan.
/// samples: per 50 ms [tijd ms sinds GO, x dm, z dm, richting × 10] in coördinaten van het live-circuit.
class GhostRun {
  final String uid;
  final String displayName;
  final String trackId;
  final int totalMs;
  final int laps;
  final int lapLength;
  final List<int> samples;
  /// De auto waarmee deze tijd gereden is (carAssetKey, parts, partColors): de ghost toont die auto,
  /// niet de auto waarmee jij nu rijdt. Leeg bij oude ghosts.
  final Map<String, dynamic> car;

  const GhostRun({
    required this.uid,
    required this.displayName,
    required this.trackId,
    required this.totalMs,
    required this.laps,
    required this.lapLength,
    required this.samples,
    this.car = const {},
  });

  factory GhostRun.fromDoc(Doc d) {
    final m = d.data()!;
    return GhostRun(
      uid: m['uid'] as String,
      displayName: (m['displayName'] as String?) ?? '',
      trackId: m['trackId'] as String,
      totalMs: (m['totalMs'] as num?)?.toInt() ?? 0,
      laps: (m['laps'] as num?)?.toInt() ?? 0,
      lapLength: (m['lapLength'] as num?)?.toInt() ?? 0,
      samples: List<int>.from((m['samples'] as List).map((e) => (e as num).toInt())),
      car: Map<String, dynamic>.from((m['car'] as Map?) ?? const {}),
    );
  }

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'displayName': displayName,
        'trackId': trackId,
        'totalMs': totalMs,
        'laps': laps,
        'lapLength': lapLength,
        'samples': samples,
        'car': car,
      };
}
