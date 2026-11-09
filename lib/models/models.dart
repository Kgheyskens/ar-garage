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

/// Slots waarvan je de kleur zelf (gratis) kan kiezen. Verlaging en ruiten hebben geen eigen kleur.
const kColorableSlots = {'wheels', 'spoiler', 'front', 'skirts', 'rear', 'exhaust', 'roof', 'mirrors', 'decal'};

/// Gratis kleuren voor onderdelen (naam, hex). Daarnaast: "Origineel" en "Lak" (= kleur van de auto).
const kPartPalette = [
  ('Zwart', '#111111'),
  ('Wit', '#F2F2F2'),
  ('Zilver', '#B8BCC2'),
  ('Gunmetal', '#3A3D42'),
  ('Rood', '#E10600'),
  ('Oranje', '#FF6A00'),
  ('Geel', '#FFC300'),
  ('Groen', '#1E8E3E'),
  ('Lichtblauw', '#2E9BFF'),
  ('Blauw', '#1F3A93'),
  ('Paars', '#6C2BD9'),
  ('Roze', '#FF4FA3'),
  ('Goud', '#C9A13B'),
  ('Brons', '#8C5A2E'),
];

/// Waarde in partColors die "zelfde kleur als de auto" betekent.
const kPartColorPaint = 'paint';

/// Startbudget van een nieuwe speler.
const kStartCredits = 10000;

/// Saldo en wat de speler al gekocht heeft (users/{uid}).
class Wallet {
  final int credits;
  final Set<String> parts; // assetKeys / part-id's
  final Set<String> colors; // color-id's

  const Wallet({this.credits = 0, this.parts = const {}, this.colors = const {}});

  factory Wallet.fromDoc(Doc d) {
    final m = d.data() ?? const {};
    return Wallet(
      credits: (m['credits'] as num?)?.toInt() ?? 0,
      parts: Set<String>.from(m['ownedParts'] ?? const []),
      colors: Set<String>.from(m['ownedColors'] ?? const []),
    );
  }

  bool ownsPart(Part p) => p.price <= 0 || parts.contains(p.id);
  bool ownsColor(CarColor c) => c.extraPrice <= 0 || colors.contains(c.id);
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

  Stats clamped() => Stats(
        grip: grip.clamp(0, 100).toDouble(),
        topSpeed: topSpeed.clamp(0, 100).toDouble(),
        acceleration: acceleration.clamp(0, 100).toDouble(),
      );
}

class CarModel {
  final String id, brand, model, variant, modelTargetName, assetKey, thumbnailUrl;
  final double basePrice;
  final Stats baseStats;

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
    );
  }
}

class Part {
  final String id, slot, name, assetKey;
  final double price;
  final List<String> compatibleModelIds;
  final Stats statModifiers;

  const Part({
    required this.id,
    required this.slot,
    required this.name,
    required this.assetKey,
    required this.price,
    required this.compatibleModelIds,
    required this.statModifiers,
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
    );
  }
}

class CarColor {
  final String id, name, hex, finish;
  final double extraPrice;

  const CarColor({required this.id, required this.name, required this.hex, required this.finish, required this.extraPrice});

  factory CarColor.fromDoc(Doc d) {
    final m = d.data()!;
    return CarColor(
      id: d.id,
      name: m['name'] ?? '',
      hex: m['hex'] ?? '#FFFFFF',
      finish: m['finish'] ?? 'gloss',
      extraPrice: _d(m['extraPrice']),
    );
  }
}

class Configuration {
  final String? id;
  final String userId, name, carModelId, colorId;
  final Map<String, String> parts; // slot → part assetKey
  final Map<String, String> partColors; // slot → "#RRGGBB" of "paint" (gratis); ontbreekt = originele kleur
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
        'totalPrice': totalPrice,
        'stats': stats.toMap(),
        'isFavorite': isFavorite,
        'isPublic': isPublic,
      };
}

class Track {
  final String id, name, imageTargetName, difficulty, thumbnailUrl, country;
  final int laps;
  final double realLengthKm; // lengte van het echte circuit

  const Track({
    required this.id,
    required this.name,
    required this.imageTargetName,
    required this.difficulty,
    required this.thumbnailUrl,
    required this.laps,
    this.country = '',
    this.realLengthKm = 0,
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

  const GhostRun({
    required this.uid,
    required this.displayName,
    required this.trackId,
    required this.totalMs,
    required this.laps,
    required this.lapLength,
    required this.samples,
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
      };
}
