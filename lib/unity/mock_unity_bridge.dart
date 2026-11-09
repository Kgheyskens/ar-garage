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
      case MsgType.applyPartColor:
        final colors = Map<String, String>.from((state.value['partColors'] as Map?) ?? const {});
        final hex = p['hex'] as String?;
        if (hex == null) {
          colors.remove(p['slot']);
        } else {
          colors[p['slot'] as String] = hex;
        }
        _update({'partColors': colors});
        _emitState();
      case MsgType.loadConfiguration:
        _update({
          'carAssetKey': p['carAssetKey'],
          'colorHex': p['colorHex'],
          'parts': Map<String, String>.from((p['parts'] as Map?) ?? {}),
        });
        _emitState();
      case MsgType.setCameraMode:
        if (p['mode'] == 'live') {
          // een cirkel als nep-circuit voor de minimap
          final pts = [
            for (var i = 0; i < 60; i++) [0.3 * cos(i / 60 * 2 * pi), 0.2 * sin(i / 60 * 2 * pi)],
          ];
          _emit(UnityMessage(MsgType.liveReady, {'trackId': 'mock', 'points': pts}));
        } else {
          _raceId++; // lopende nep-race stoppen
        }
      case MsgType.startRace:
        _fakeRace((p['laps'] as num?)?.toInt() ?? 3);
      case MsgType.steer:
        break; // geen feedback nodig
    }
  }

  // --- Knoppen in de mock-view ---
  bool _carLoaded = false;

  void simulateTargetFound(String name, String kind) {
    _emit(UnityMessage(MsgType.targetFound, {'name': name, 'kind': kind}));
    // de echte Unity laat de auto eerst binnenrijden; dat duurt ± 2,5 s
    if (kind == 'car' && !_carLoaded) {
      _carLoaded = true;
      Future.delayed(const Duration(milliseconds: 2500), () {
        if (!_incoming.isClosed) _emit(const UnityMessage(MsgType.carLoaded, {'carAssetKey': 'car_porsche'}));
      });
    }
  }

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

  int _raceId = 0;

  Future<void> _fakeRace(int laps) async {
    final id = ++_raceId;
    bool stopped() => id != _raceId || _incoming.isClosed;
    for (var k = 1; k <= 5; k++) {
      await Future.delayed(const Duration(milliseconds: 700));
      if (stopped()) return;
      _emit(UnityMessage(MsgType.raceCountdown, {'lights': k, 'go': false}));
    }
    await Future.delayed(const Duration(milliseconds: 900));
    if (stopped()) return;
    _emit(UnityMessage(MsgType.raceCountdown, {'lights': 0, 'go': true}));

    var total = 0;
    var best = 1 << 30;
    for (var lap = 1; lap <= laps; lap++) {
      final ms = 42000 + _rng.nextInt(6000);
      // 8 s per nep-ronde, met telemetrie voor de HUD
      for (var t = 0; t < 80; t++) {
        await Future.delayed(const Duration(milliseconds: 100));
        if (stopped()) return;
        final a = (t / 80) * 2 * pi;
        _emit(UnityMessage(MsgType.raceTelemetry,
            {'kmh': 120 + _rng.nextInt(120), 'u': 0.3 * cos(a), 'v': 0.2 * sin(a)}));
      }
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
