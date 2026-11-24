import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/models.dart';

final _db = FirebaseFirestore.instance;

class AuthService {
  final _auth = FirebaseAuth.instance;

  Stream<User?> authStateChanges() => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;

  Future<void> signIn(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email, password: password);

  Future<void> register(String displayName, String email, String password) async {
    final cred = await _auth.createUserWithEmailAndPassword(email: email, password: password);
    await cred.user!.updateDisplayName(displayName);
    await _db.collection('users').doc(cred.user!.uid).set({
      'displayName': displayName,
      'email': email,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> signOut() => _auth.signOut();
}

class CatalogRepository {
  Stream<List<CarModel>> carModels() => _db
      .collection('carModels')
      .snapshots()
      .map((s) => s.docs.map(CarModel.fromDoc).toList()..sort((a, b) => a.order.compareTo(b.order)));

  Future<CarModel?> carModel(String id) async {
    final d = await _db.collection('carModels').doc(id).get();
    return d.exists ? CarModel.fromDoc(d) : null;
  }

  Future<List<Part>> partsFor(String carModelId) async {
    final s = await _db.collection('parts').where('compatibleModelIds', arrayContains: carModelId).get();
    return s.docs.map(Part.fromDoc).toList();
  }

  Future<List<Part>> allParts() async {
    final s = await _db.collection('parts').get();
    return s.docs.map(Part.fromDoc).toList();
  }

  Future<List<CarColor>> colors() async {
    final s = await _db.collection('colors').get();
    num order(Doc d) => (d.data()?['order'] as num?) ?? 999;
    final docs = s.docs.toList()..sort((a, b) => order(a).compareTo(order(b)));
    return docs.map(CarColor.fromDoc).toList();
  }

  Stream<List<Track>> tracks() =>
      _db.collection('tracks').snapshots().map((s) {
        // op 'order' (makkelijk → extreem); circuits zonder order achteraan
        final docs = [...s.docs]..sort((a, b) => ((a.data()['order'] as num?) ?? 99).compareTo((b.data()['order'] as num?) ?? 99));
        return docs.map(Track.fromDoc).toList();
      });

  Stream<List<Challenge>> challenges() => _db
      .collection('challenges')
      .snapshots()
      .map((s) => s.docs.map(Challenge.fromDoc).toList()..sort((a, b) => a.order.compareTo(b.order)));

  Future<List<Challenge>> challengesFor(String trackId, String carId) async {
    final s = await _db.collection('challenges').where('trackId', isEqualTo: trackId).get();
    return s.docs.map(Challenge.fromDoc).where((c) => c.carId == carId).toList();
  }

  Future<Track?> track(String id) async {
    final d = await _db.collection('tracks').doc(id).get();
    return d.exists ? Track.fromDoc(d) : null;
  }
}

class ConfigurationRepository {
  CollectionReference<Map<String, dynamic>> get _col => _db.collection('configurations');

  Stream<List<Configuration>> mine(String uid) =>
      _col.where('userId', isEqualTo: uid).snapshots().map((s) => s.docs.map(Configuration.fromDoc).toList());

  Stream<List<Configuration>> public() => _col
      .where('isPublic', isEqualTo: true)
      .snapshots()
      .map((s) => s.docs.map(Configuration.fromDoc).toList()..sort((a, b) => b.likes.compareTo(a.likes)));

  Future<Configuration?> get(String id) async {
    final d = await _col.doc(id).get();
    return d.exists ? Configuration.fromDoc(d) : null;
  }

  /// Live updates van één build (null als hij verwijderd is).
  Stream<Configuration?> watch(String id) =>
      _col.doc(id).snapshots().map((d) => d.exists ? Configuration.fromDoc(d) : null);

  /// Maakt een nieuwe build aan (id == null) of werkt een bestaande bij. Geeft het id terug.
  Future<String> save(Configuration c) async {
    final data = {...c.toMap(), 'updatedAt': FieldValue.serverTimestamp()};
    if (c.id == null) {
      final ref = await _col.add({
        ...data,
        'likes': 0,
        'likedBy': <String>[],
        'createdAt': FieldValue.serverTimestamp(),
      });
      return ref.id;
    }
    await _col.doc(c.id).update(data);
    return c.id!;
  }

  Future<void> setFavorite(String id, bool value) => _col.doc(id).update({'isFavorite': value});
  Future<void> setPublic(String id, bool value) => _col.doc(id).update({'isPublic': value});

  Future<void> like(String id, String uid) => _col.doc(id).update({
        'likes': FieldValue.increment(1),
        'likedBy': FieldValue.arrayUnion([uid]),
      });

  Future<void> unlike(String id, String uid) => _col.doc(id).update({
        'likes': FieldValue.increment(-1),
        'likedBy': FieldValue.arrayRemove([uid]),
      });

  Future<void> delete(String id) => _col.doc(id).delete();
}

class NotEnoughCredits implements Exception {
  final int needed, available;
  const NotEnoughCredits(this.needed, this.available);
}

/// Geld en aankopen. Alles in de app (Firestore-regels beperken valsspelen, zie firestore.rules).
/// Instellingen van de speler (besturing, beeld) in users/{uid}.settings.
class SettingsRepository {
  DocumentReference<Map<String, dynamic>> _doc(String uid) => _db.collection('users').doc(uid);

  Stream<ControlSettings> watch(String uid) =>
      _doc(uid).snapshots().map((d) => ControlSettings.fromMap(d.data()?['settings'] as Map<String, dynamic>?));

  Future<ControlSettings> get(String uid) async =>
      ControlSettings.fromMap((await _doc(uid).get()).data()?['settings'] as Map<String, dynamic>?);

  Future<void> save(String uid, ControlSettings s) => _doc(uid).set({'settings': s.toMap()}, SetOptions(merge: true));
}

class WalletRepository {
  DocumentReference<Map<String, dynamic>> _doc(String uid) => _db.collection('users').doc(uid);

  Stream<Wallet> watch(String uid) => _doc(uid).snapshots().map(Wallet.fromDoc);

  /// Geeft een speler zonder saldo (nieuw, of van vóór het geldsysteem) zijn startbudget.
  Future<void> ensure(String uid) => _db.runTransaction((tx) async {
        final snap = await tx.get(_doc(uid));
        if (snap.exists && snap.data()?['credits'] != null) return;
        tx.set(_doc(uid), {'credits': kStartCredits, 'ownedParts': <String>[], 'ownedColors': <String>[]}, SetOptions(merge: true));
      });

  /// Koopt onderdelen en/of kleuren in één keer. Gooit NotEnoughCredits als het saldo niet volstaat.
  Future<void> buy(String uid, {Iterable<Part> parts = const [], Iterable<CarColor> colors = const []}) =>
      _db.runTransaction((tx) async {
        final snap = await tx.get(_doc(uid));
        final w = Wallet.fromDoc(snap);
        final newParts = parts.where((p) => !w.ownsPart(p)).toList();
        final newColors = colors.where((c) => !w.ownsColor(c)).toList();
        final cost = newParts.fold<double>(0, (a, p) => a + p.price) + newColors.fold<double>(0, (a, c) => a + c.extraPrice);
        if (cost <= 0) return;
        if (cost > w.credits) throw NotEnoughCredits(cost.round(), w.credits);
        tx.update(_doc(uid), {
          'credits': w.credits - cost.round(),
          if (newParts.isNotEmpty) 'ownedParts': FieldValue.arrayUnion(newParts.map((p) => p.id).toList()),
          if (newColors.isNotEmpty) 'ownedColors': FieldValue.arrayUnion(newColors.map((c) => c.id).toList()),
        });
      });

  /// Een auto vrijkopen. Gooit NotEnoughCredits als het saldo niet volstaat.
  Future<void> buyCar(String uid, CarModel car) => _db.runTransaction((tx) async {
        final snap = await tx.get(_doc(uid));
        final w = Wallet.fromDoc(snap);
        if (w.ownsCar(car)) return;
        if (car.unlockPrice > w.credits) throw NotEnoughCredits(car.unlockPrice, w.credits);
        tx.update(_doc(uid), {
          'credits': w.credits - car.unlockPrice,
          'ownedCars': FieldValue.arrayUnion([car.id]),
        });
      });

  /// Uitdaging voltooid: één keer de beloning. Geeft false als ze al voltooid was.
  Future<bool> completeChallenge(String uid, Challenge c) => _db.runTransaction((tx) async {
        final snap = await tx.get(_doc(uid));
        final w = Wallet.fromDoc(snap);
        if (w.challenges.contains(c.id)) return false;
        tx.update(_doc(uid), {
          'credits': w.credits + c.reward,
          'completedChallenges': FieldValue.arrayUnion([c.id]),
          // limited-edition beloningen (seizoensuitdagingen)
          if (c.rewardParts.isNotEmpty) 'ownedParts': FieldValue.arrayUnion(c.rewardParts),
          if (c.rewardColors.isNotEmpty) 'ownedColors': FieldValue.arrayUnion(c.rewardColors),
        });
        return true;
      });

  /// Beloning (bv. na een race). Max. 10.000 per keer (zie firestore.rules).
  Future<void> reward(String uid, int amount) => _doc(uid).update({'credits': FieldValue.increment(amount)});
}

/// Ghost-rondes: je eigen beste ronde per circuit en het circuitrecord.
class GhostRepository {
  DocumentReference<Map<String, dynamic>> _mine(String uid, String trackId) => _db.collection('ghosts').doc('${uid}_$trackId');
  DocumentReference<Map<String, dynamic>> _record(String trackId) => _db.collection('ghostRecords').doc(trackId);

  Future<GhostRun?> mine(String uid, String trackId) async {
    final d = await _mine(uid, trackId).get();
    return _valid(d);
  }

  Future<GhostRun?> record(String trackId) async {
    final d = await _record(trackId).get();
    return _valid(d);
  }

  /// Oude ghosts (één ronde, van vóór de volledige-race-ghost) negeren.
  GhostRun? _valid(Doc d) {
    if (!d.exists) return null;
    final g = GhostRun.fromDoc(d);
    return g.laps > 0 && g.totalMs > 0 ? g : null;
  }

  /// Bewaart de race als ze sneller is dan je eigen ghost en/of het circuitrecord
  /// (een ghost met een ander aantal rondes of een andere circuitlengte telt niet mee).
  Future<({bool personal, bool record})> submit(GhostRun run) async {
    Future<bool> keepBest(DocumentReference<Map<String, dynamic>> ref) => _db.runTransaction((tx) async {
          final cur = await tx.get(ref);
          final m = cur.data();
          final comparable = m != null && (m['laps'] as num?)?.toInt() == run.laps && (m['lapLength'] as num?)?.toInt() == run.lapLength;
          final curMs = (m?['totalMs'] as num?)?.toInt();
          if (comparable && curMs != null && curMs <= run.totalMs) return false;
          tx.set(ref, run.toMap());
          return true;
        });
    final personal = await keepBest(_mine(run.uid, run.trackId));
    final record = personal && await keepBest(_record(run.trackId));
    return (personal: personal, record: record);
  }
}

class RaceRepository {
  CollectionReference<Map<String, dynamic>> get _col => _db.collection('lapTimes');

  Future<void> addLapTime(LapTime lap) => _col.add({...lap.toMap(), 'createdAt': FieldValue.serverTimestamp()});

  /// Beste ronde per speler op een circuit, snelste eerst.
  /// Sorteren gebeurt in de app, zodat Firestore geen samengestelde index nodig heeft.
  Stream<List<LapTime>> leaderboard(String trackId, {int limit = 20}) =>
      _col.where('trackId', isEqualTo: trackId).snapshots().map((s) {
        final best = <String, LapTime>{};
        for (final d in s.docs) {
          final lap = LapTime.fromDoc(d);
          final cur = best[lap.userId];
          if (cur == null || lap.lapMs < cur.lapMs) best[lap.userId] = lap;
        }
        final list = best.values.toList()..sort((a, b) => a.lapMs.compareTo(b.lapMs));
        return list.take(limit).toList();
      });

  /// Beste eigen rondetijd per circuit: trackId → ms.
  Stream<Map<String, int>> myBestLaps(String uid) =>
      _col.where('userId', isEqualTo: uid).snapshots().map((s) {
        final best = <String, int>{};
        for (final d in s.docs) {
          final lap = LapTime.fromDoc(d);
          final cur = best[lap.trackId];
          if (cur == null || lap.lapMs < cur) best[lap.trackId] = lap.lapMs;
        }
        return best;
      });
}

class PvpFull implements Exception {
  const PvpFull(this.message);
  final String message;
  @override
  String toString() => message;
}

/// PvP: een race-lobby met een code van 4 tekens (pvpRaces/{code}).
/// - de host maakt de lobby, anderen doen mee met de code (max. 4 spelers)
/// - iedereen zet 'live' als hij op de grid staat; de host start als iedereen klaar is (status racing)
/// - tijdens de race schrijft elke gsm ~2× per seconde zijn laatste posities naar pvpRaces/{code}/pos/{uid};
///   de andere gsm's luisteren mee en sturen ze naar Unity (OpponentCar)
/// - op de finish: finishedMs. Wie de laagste totale tijd heeft, wint (elke gsm meet zijn eigen tijd,
///   dus een kleine vertraging bij de start maakt de uitslag niet oneerlijk).
class PvpRepository {
  static const _letters = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // geen O/0/I/1: makkelijk over te typen
  static const maxPlayers = 4;

  DocumentReference<Map<String, dynamic>> _race(String code) => _db.collection('pvpRaces').doc(code);

  Map<String, dynamic> _player(User user, int slot, Map<String, dynamic> car) => {
        'name': (user.displayName?.isNotEmpty ?? false) ? user.displayName : 'Speler ${slot + 1}',
        'slot': slot,
        'live': false,
        'finishedMs': null,
        'car': car,
      };

  /// Nieuwe lobby; geeft de code terug.
  Future<String> create(User user, String trackId, Map<String, dynamic> car) async {
    final rnd = Random.secure();
    for (var attempt = 0; attempt < 10; attempt++) {
      final code = List.generate(4, (_) => _letters[rnd.nextInt(_letters.length)]).join();
      final ok = await _db.runTransaction((tx) async {
        final d = await tx.get(_race(code));
        if (d.exists) return false;
        tx.set(_race(code), {
          'hostUid': user.uid,
          'trackId': trackId,
          'status': 'lobby',
          'round': 0,
          'createdAt': FieldValue.serverTimestamp(),
          'players': {user.uid: _player(user, 0, car)},
        });
        return true;
      });
      if (ok) return code;
    }
    throw const PvpFull('Kon geen vrije code vinden, probeer opnieuw.');
  }

  /// Meedoen met een code. Geeft de race terug (voor het circuit).
  Future<PvpRace> join(User user, String code, Map<String, dynamic> car) async {
    code = code.trim().toUpperCase();
    final d = await _race(code).get();
    if (!d.exists) throw const PvpFull('Geen race met deze code.');
    final race = PvpRace.fromDoc(d);
    if (race.player(user.uid) != null) return race; // al binnen
    if (race.status != 'lobby') throw const PvpFull('Deze race is al gestart.');
    if (race.players.length >= maxPlayers) throw const PvpFull('Deze race is vol.');
    final used = race.players.map((p) => p.slot).toSet();
    final slot = List.generate(maxPlayers, (i) => i).firstWhere((i) => !used.contains(i));
    await _race(code).update({'players.${user.uid}': _player(user, slot, car)});
    return race;
  }

  Stream<PvpRace?> watch(String code) => _race(code).snapshots().map((d) => d.exists ? PvpRace.fromDoc(d) : null);

  Future<void> setLive(String code, String uid, bool live) =>
      _race(code).update({'players.$uid.live': live, if (live) 'players.$uid.finishedMs': null});

  /// Host: iedereen staat klaar → starten.
  Future<void> start(String code, int round) => _race(code).update({'status': 'racing', 'round': round + 1});

  /// Host: terug naar de lobby voor een nieuwe race (rematch).
  Future<void> rematch(String code) => _race(code).update({'status': 'lobby'});

  Future<void> finish(String code, String uid, int totalMs) =>
      _race(code).update({'players.$uid.finishedMs': totalMs, 'players.$uid.live': false});

  Future<void> leave(String code, String uid, {required bool host}) async {
    try {
      if (host) {
        await _race(code).delete();
      } else {
        await _race(code).update({'players.$uid': FieldValue.delete()});
      }
      await _race(code).collection('pos').doc(uid).delete();
    } catch (_) {
      // lobby al weg: niets te doen
    }
  }

  /// Eigen posities (de laatste ~1 s; de ontvanger slaat dubbele samples over).
  Future<void> pushPositions(String code, String uid, int round, List<int> samples, double progress) =>
      _race(code).collection('pos').doc(uid).set({'round': round, 'samples': samples, 'progress': progress});

  /// Posities van iedereen in deze race (ook je eigen; die sla je over).
  Stream<List<({String uid, int round, List<int> samples, double progress})>> positions(String code) =>
      _race(code).collection('pos').snapshots().map((s) => [
            for (final d in s.docs)
              (
                uid: d.id,
                round: (d.data()['round'] as num?)?.toInt() ?? 0,
                samples: List<int>.from(((d.data()['samples'] as List?) ?? const []).map((e) => (e as num).toInt())),
                progress: (d.data()['progress'] as num?)?.toDouble() ?? 0,
              ),
          ]);
}
