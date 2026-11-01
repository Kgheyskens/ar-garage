import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_unity_widget/flutter_unity_widget.dart';

import 'unity_message.dart';

/// Eén interface voor de communicatie met Unity.
/// Schermen praten enkel met deze klasse — nooit rechtstreeks met de UnityWidget.
abstract class UnityBridge {
  Stream<UnityMessage> get messages;
  void send(UnityMessage message);
  void dispose();
}

/// Echte koppeling met de ingebedde Unity-export.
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
