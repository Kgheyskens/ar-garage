// Vervanger voor real_unity.dart zolang er nog geen Unity-export is.
// Importeert flutter_unity_widget NIET, zodat de app bouwt zonder unityLibrary.

import 'package:flutter/widgets.dart';

import 'unity_bridge.dart';

const bool kRealUnityAvailable = false;

UnityBridge createRealUnityBridge() =>
    throw UnsupportedError('Echte Unity staat uit. Zie lib/unity/unity_backend.dart.');

Widget buildRealUnityView(UnityBridge bridge) =>
    const Center(child: Text('Echte Unity staat uit (unity_backend.dart)'));
