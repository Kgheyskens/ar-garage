import 'dart:convert';

/// Berichttypes — moeten exact overeenkomen met unity/Assets/Scripts/Bridge/Msg.cs
/// en docs/CONTRACT.md.
class MsgType {
  // Flutter → Unity
  static const loadScene = 'loadScene';
  static const loadModel = 'loadModel';
  static const applyColor = 'applyColor';
  static const applyPart = 'applyPart';
  static const applyPartColor = 'applyPartColor';
  static const loadConfiguration = 'loadConfiguration';
  static const startRace = 'startRace';
  static const steer = 'steer';
  static const setCameraMode = 'setCameraMode';
  static const setTheme = 'setTheme';
  static const loadBots = 'loadBots'; // {count, skill, names}: computer-tegenstanders // {theme: none|christmas|halloween|easter, carDeco}

  // Unity → Flutter
  static const sceneReady = 'sceneReady';
  static const targetFound = 'targetFound';
  static const targetLost = 'targetLost';
  static const partTapped = 'partTapped';
  static const configurationState = 'configurationState';
  static const lapCompleted = 'lapCompleted';
  static const raceFinished = 'raceFinished';
  static const liveReady = 'liveReady';
  static const setDiorama = 'setDiorama';
  static const carLoaded = 'carLoaded';
  static const loadGhost = 'loadGhost';
  static const ghostRecorded = 'ghostRecorded';
  static const raceCountdown = 'raceCountdown';
  static const raceTelemetry = 'raceTelemetry';
  static const raceHaptic = 'raceHaptic'; // {kind: crash|kerb|offroad, strength 0..1}
  // PvP
  static const loadOpponent = 'loadOpponent';
  static const opponentSamples = 'opponentSamples';
  static const clearOpponents = 'clearOpponents';
  static const pvpSamples = 'pvpSamples';
}

class UnityMessage {
  final String type;
  final Map<String, dynamic> payload;

  const UnityMessage(this.type, [this.payload = const {}]);

  String encode() => jsonEncode({'type': type, 'payload': payload});

  static UnityMessage? tryDecode(String raw) {
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return UnityMessage(
        m['type'] as String,
        (m['payload'] as Map?)?.cast<String, dynamic>() ?? const {},
      );
    } catch (_) {
      return null;
    }
  }

  @override
  String toString() => encode();
}
