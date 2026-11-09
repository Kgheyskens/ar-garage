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
  Stream<List<CarModel>> carModels() =>
      _db.collection('carModels').snapshots().map((s) => s.docs.map(CarModel.fromDoc).toList());

  Future<CarModel?> carModel(String id) async {
    final d = await _db.collection('carModels').doc(id).get();
    return d.exists ? CarModel.fromDoc(d) : null;
  }

  Future<List<Part>> partsFor(String carModelId) async {
    final s = await _db.collection('parts').where('compatibleModelIds', arrayContains: carModelId).get();
    return s.docs.map(Part.fromDoc).toList();
  }

  Future<List<CarColor>> colors() async {
    final s = await _db.collection('colors').get();
    num order(Doc d) => (d.data()?['order'] as num?) ?? 999;
    final docs = s.docs.toList()..sort((a, b) => order(a).compareTo(order(b)));
    return docs.map(CarColor.fromDoc).toList();
  }

  Stream<List<Track>> tracks() =>
      _db.collection('tracks').snapshots().map((s) => s.docs.map(Track.fromDoc).toList());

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
