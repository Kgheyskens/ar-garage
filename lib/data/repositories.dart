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
    return s.docs.map(CarColor.fromDoc).toList();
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
