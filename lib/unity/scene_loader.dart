import 'dart:async';

import 'unity_bridge.dart';
import 'unity_message.dart';

/// Laadt een Unity-scène en meldt wanneer ze klaar is (sceneReady).
///
/// Unity draait maar één keer in de app. Bij het wisselen van scherm (garage → race)
/// komt het eerste loadScene-bericht soms niet aan omdat de nieuwe Unity-view nog
/// niet helemaal gekoppeld is. Daarom wordt het herhaald tot Unity antwoordt.
class SceneLoader {
  SceneLoader(this._bridge, this.scene, {required this.onReady});

  final UnityBridge _bridge;
  final String scene;
  final void Function() onReady;

  bool _ready = false;
  int _tries = 0;
  Timer? _retry;

  bool get ready => _ready;

  void start() {
    _send();
    _retry = Timer.periodic(const Duration(milliseconds: 2500), (t) {
      if (_ready || _tries >= 6) {
        t.cancel();
        return;
      }
      _send();
    });
  }

  void _send() {
    _tries++;
    _bridge.send(UnityMessage(MsgType.loadScene, {'scene': scene}));
  }

  /// Geef elk bericht van Unity door; geeft true terug bij de (eerste) sceneReady van deze scène.
  bool handle(UnityMessage m) {
    if (_ready || m.type != MsgType.sceneReady || m.payload['scene'] != scene) return false;
    _ready = true;
    _retry?.cancel();
    onReady();
    return true;
  }

  void dispose() => _retry?.cancel();
}
