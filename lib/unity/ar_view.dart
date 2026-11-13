import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'mock_unity_bridge.dart';
import 'unity_backend.dart';
import 'unity_bridge.dart';
import '../widgets/btn_text.dart';

/// Toont de echte Unity-view, of een mock-view met testknoppen.
///
/// Bij de echte Unity vragen we eerst zelf de camera-toestemming. Laat je dat aan
/// Vuforia over, dan pauzeert Android de app midden in het opstarten van Unity
/// en blijft het beeld soms zwart.
class ArView extends StatefulWidget {
  const ArView({
    super.key,
    required this.bridge,
    this.mockTargetName = 'MT_car_porsche',
    this.mockTargetKind = 'car',
    this.loading = false,
  });

  final UnityBridge bridge;
  /// true zolang de Unity-scène nog niet klaar is: toont een zwart laadscherm
  /// (anders zie je even de vorige scène, bv. de garage als je naar de race gaat).
  final bool loading;
  final String mockTargetName;
  final String mockTargetKind;

  @override
  State<ArView> createState() => _ArViewState();
}

class _ArViewState extends State<ArView> {
  PermissionStatus? _camera;

  @override
  void initState() {
    super.initState();
    if (widget.bridge is! MockUnityBridge) _askCamera();
  }

  Future<void> _askCamera() async {
    final status = await Permission.camera.request();
    if (mounted) setState(() => _camera = status);
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.bridge;
    if (b is MockUnityBridge) {
      return _MockArView(bridge: b, targetName: widget.mockTargetName, targetKind: widget.mockTargetKind);
    }
    if (_camera == null) {
      return const ColoredBox(color: Colors.black, child: Center(child: CircularProgressIndicator()));
    }
    if (!_camera!.isGranted) {
      return ColoredBox(
        color: Colors.black,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.no_photography_outlined, size: 48, color: Colors.white54),
              const SizedBox(height: 12),
              const Text('StreetForge heeft je camera nodig voor AR.',
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.white)),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _camera!.isPermanentlyDenied ? openAppSettings : _askCamera,
                child: BtnText(_camera!.isPermanentlyDenied ? 'Open instellingen' : 'Toestaan'),
              ),
            ]),
          ),
        ),
      );
    }
    return Stack(children: [
      Positioned.fill(child: buildRealUnityView(b)),
      Positioned.fill(
        child: IgnorePointer(
          ignoring: !widget.loading,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 350),
            opacity: widget.loading ? 1 : 0,
            child: const ColoredBox(
              color: Colors.black,
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  CircularProgressIndicator(color: Colors.white),
                  SizedBox(height: 16),
                  Text('Camera wordt gestart…', style: TextStyle(color: Colors.white70)),
                ]),
              ),
            ),
          ),
        ),
      ),
    ]);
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
                builder: (_, s, _) => Text(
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
      OutlinedButton(onPressed: onTap, style: OutlinedButton.styleFrom(foregroundColor: Colors.white), child: BtnText(label));
}
