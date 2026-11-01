import 'package:flutter/material.dart';
import 'package:flutter_unity_widget/flutter_unity_widget.dart';

import 'mock_unity_bridge.dart';
import 'unity_bridge.dart';

/// Toont de echte Unity-view, of een mock-view met testknoppen.
class ArView extends StatelessWidget {
  const ArView({super.key, required this.bridge, this.mockTargetName = 'MT_car_a', this.mockTargetKind = 'car'});

  final UnityBridge bridge;
  final String mockTargetName;
  final String mockTargetKind;

  @override
  Widget build(BuildContext context) {
    final b = bridge;
    if (b is RealUnityBridge) {
      return UnityWidget(
        onUnityCreated: b.attach,
        onUnityMessage: (msg) => b.receiveRaw(msg.toString()),
        fullscreen: false,
        useAndroidViewSurface: true,
      );
    }
    return _MockArView(bridge: b as MockUnityBridge, targetName: mockTargetName, targetKind: mockTargetKind);
  }
}

class _MockArView extends StatelessWidget {
  const _MockArView({required this.bridge, required this.targetName, required this.targetKind});

  final MockUnityBridge bridge;
  final String targetName;
  final String targetKind;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF1B1F27),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 72, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('UNITY MOCK', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, letterSpacing: 2)),
              const SizedBox(height: 8),
              ValueListenableBuilder(
                valueListenable: bridge.state,
                builder: (_, s, __) => Text(
                  'scène: ${s['scene']}\nauto: ${s['carAssetKey']}\nkleur: ${s['colorHex']}\nonderdelen: ${s['parts']}',
                  style: const TextStyle(color: Colors.white70, fontFamily: 'monospace', fontSize: 12),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                _btn('Target gevonden', () => bridge.simulateTargetFound(targetName, targetKind)),
                _btn('Target kwijt', () => bridge.simulateTargetLost(targetName, targetKind)),
                if (targetKind == 'car') _btn('Tik op spoiler', () => bridge.simulatePartTapped('spoiler')),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _btn(String label, VoidCallback onTap) =>
      OutlinedButton(onPressed: onTap, style: OutlinedButton.styleFrom(foregroundColor: Colors.white), child: Text(label));
}
