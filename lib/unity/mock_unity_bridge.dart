import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'unity_bridge.dart';
import 'unity_message.dart';

/// Doet zich voor als Unity, zodat Flutter gebouwd en getest kan worden
/// zonder Unity-export. Gedraagt zich volgens docs/CONTRACT.md.
class MockUnityBridge implements UnityBridge {
  final _incoming = StreamController<UnityMessage>.broadcast();
  final _rng = Random();

  /// Huidige "AR-toestand", zodat de mock-view kan tonen wat Unity zou tonen.
  final state = ValueNotifier<Map<String, dynamic>>({
    'scene': null,
    'carAssetKey': null,
    'colorHex': null,
    'parts': <String, String>{},
  });

  @override
  Stream<UnityMessage> get messages => _incoming.stream;

  @override
  void send(UnityMessage m) {
    debugPrint('[Flutter→Unity (mock)] $m');
    final p = m.payload;
    switch (m.type) {
      case MsgType.loadScene:
        _update({'scene': p['scene']});
        _emit(UnityMessage(MsgType.sceneReady, {'scene': p['scene']}));
      case MsgType.loadModel:
        _update({'carAssetKey': p['assetKey'], 'parts': <String, String>{}});
        _emitState();
      case MsgType.applyColor:
        _update({'colorHex': p['hex']});
        _emitState();
      case MsgType.applyPart:
        final parts = Map<String, String>.from(state.value['parts'] as Map);
        final key = p['assetKey'] as String?;
        if (key == null) {
          parts.remove(p['slot']);
        } else {
          parts[p['slot'] as String] = key;
        }
        _update({'parts': parts});
        _emitState();
      case MsgType.loadConfiguration:
        _update({
          'carAssetKey': p['carAssetKey'],
          'colorHex': p['colorHex'],
          'parts': Map<String, String>.from((p['parts'] as Map?) ?? {}),
        });
        _emitState();
      case MsgType.startRace:
        _fakeRace((p['laps'] as num?)?.toInt() ?? 3);
      case MsgType.steer:
        break; // geen feedback nodig
    }
  }

  // --- Knoppen in de mock-view ---
  void simulateTargetFound(String name, String kind) =>
      _emit(UnityMessage(MsgType.targetFound, {'name': name, 'kind': kind}));

  void simulateTargetLost(String name, String kind) =>
      _emit(UnityMessage(MsgType.targetLost, {'name': name, 'kind': kind}));

  void simulatePartTapped(String slot) =>
      _emit(UnityMessage(MsgType.partTapped, {'slot': slot}));

  // --- intern ---
  void _update(Map<String, dynamic> changes) =>
      state.value = {...state.value, ...changes};

  void _emitState() => _emit(UnityMessage(MsgType.configurationState, {
        'carAssetKey': state.value['carAssetKey'],
        'colorHex': state.value['colorHex'],
        'parts': state.value['parts'],
      }));

  void _emit(UnityMessage m) {
    Future.delayed(const Duration(milliseconds: 150), () {
      if (!_incoming.isClosed) {
        debugPrint('[Unity (mock)→Flutter] $m');
        _incoming.add(m);
      }
    });
  }

  Future<void> _fakeRace(int laps) async {
    var total = 0;
    var best = 1 << 30;
    for (var lap = 1; lap <= laps; lap++) {
      final ms = 28000 + _rng.nextInt(6000);
      await Future.delayed(const Duration(seconds: 3));
      total += ms;
      best = min(best, ms);
      _emit(UnityMessage(MsgType.lapCompleted, {'lap': lap, 'ms': ms}));
    }
    _emit(UnityMessage(MsgType.raceFinished, {'totalMs': total, 'bestLapMs': best}));
  }

  @override
  void dispose() {
    _incoming.close();
    state.dispose();
  }
}
