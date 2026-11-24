// ECHTE Unity-koppeling. Wordt pas gebruikt als unity_backend.dart naar dit
// bestand wijst én flutter_unity_widget in pubspec.yaml staat
// (en er een Unity-export in android/unityLibrary zit).

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_unity_widget/flutter_unity_widget.dart';

import 'unity_bridge.dart';
import 'unity_message.dart';

const bool kRealUnityAvailable = true;

UnityBridge createRealUnityBridge() => RealUnityBridge();

Widget buildRealUnityView(UnityBridge bridge) {
  final b = bridge as RealUnityBridge;
  return UnityWidget(
    onUnityCreated: b.attach,
    onUnityMessage: (msg) => b.receiveRaw(msg.toString()),
    fullscreen: false,
    // Hybrid composition (true) is het veiligst voor de camera, maar kost op Android veel fps:
    // elk frame moet Flutter zijn overlay (HUD, knoppen) mee laten samenstellen met de Unity-view.
    // Testen zonder: flutter run --dart-define=UNITY_HC=false
    useAndroidViewSurface: const bool.fromEnvironment('UNITY_HC', defaultValue: true),
  );
}

class RealUnityBridge implements UnityBridge {
  final _incoming = StreamController<UnityMessage>.broadcast();
  final List<UnityMessage> _queue = [];
  UnityWidgetController? _controller;

  @override
  Stream<UnityMessage> get messages => _incoming.stream;

  /// Aanroepen vanuit UnityWidget.onUnityCreated.
  void attach(UnityWidgetController controller) {
    _controller = controller;
    for (final m in _queue) {
      _post(m);
    }
    _queue.clear();
  }

  /// Aanroepen vanuit UnityWidget.onUnityMessage.
  void receiveRaw(String raw) {
    final msg = UnityMessage.tryDecode(raw);
    if (msg == null) {
      debugPrint('[Unity→Flutter] onleesbaar bericht: $raw');
      return;
    }
    debugPrint('[Unity→Flutter] $msg');
    _incoming.add(msg);
  }

  @override
  void send(UnityMessage message) {
    if (_controller == null) {
      _queue.add(message); // Unity nog niet klaar: bewaren tot attach()
    } else {
      _post(message);
    }
  }

  void _post(UnityMessage m) {
    debugPrint('[Flutter→Unity] $m');
    _controller!.postMessage('FlutterBridge', 'OnFlutterMessage', m.encode());
  }

  @override
  void dispose() => _incoming.close();
}
