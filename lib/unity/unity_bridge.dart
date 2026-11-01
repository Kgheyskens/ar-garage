import 'unity_message.dart';

/// Eén interface voor de communicatie met Unity.
/// Schermen praten enkel met deze klasse — nooit rechtstreeks met de UnityWidget.
///
/// Implementaties:
/// - MockUnityBridge (mock_unity_bridge.dart): nep-Unity, werkt overal
/// - RealUnityBridge (real_unity.dart): de echte ingebedde Unity-export
abstract class UnityBridge {
  Stream<UnityMessage> get messages;
  void send(UnityMessage message);
  void dispose();
}
