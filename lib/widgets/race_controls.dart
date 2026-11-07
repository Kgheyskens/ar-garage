import 'dart:async';

import 'package:flutter/material.dart';

/// Racegame-besturing voor een liggende gsm, multi-touch:
/// - linkerhelft: zwevende joystick — leg je duim waar je wil en sleep links/rechts (analoog);
///   loslaten = terug naar het midden
/// - rechts onderaan: REM- en GAS-pedaal (ingedrukt houden)
/// Stuurt 20× per seconde (x = sturen -1..1, y = gas 1 / rem -1) zolang er iets ingedrukt is,
/// en één keer (0, 0) als alles losgelaten wordt.
class RaceControls extends StatefulWidget {
  const RaceControls({super.key, required this.onInput});

  final void Function(double x, double y) onInput;

  @override
  State<RaceControls> createState() => _RaceControlsState();
}

class _RaceControlsState extends State<RaceControls> {
  static const _range = 70.0; // pixels slepen voor vol uitslaan
  static const _baseSize = 150.0;
  static const _knobSize = 66.0;

  double _steer = 0;
  bool _gas = false, _brake = false;
  int? _pointer;
  Offset? _origin; // waar de duim neergelegd werd (lokaal in de linkerhelft)
  Timer? _timer;

  double get _throttle => _gas ? 1 : (_brake ? -1 : 0);

  void _changed() {
    final active = _pointer != null || _gas || _brake;
    if (active) {
      _timer ??= Timer.periodic(const Duration(milliseconds: 50), (_) => widget.onInput(_steer, _throttle));
      widget.onInput(_steer, _throttle);
    } else {
      _timer?.cancel();
      _timer = null;
      widget.onInput(0, 0);
    }
    setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Row(children: [
        Expanded(child: _joystickZone()),
        Expanded(child: _pedals()),
      ]),
    );
  }

  // ---- joystick

  Widget _joystickZone() {
    return LayoutBuilder(builder: (context, c) {
      // rustpositie (als je niets aanraakt): linksonder, half doorzichtig
      final rest = Offset(24 + _baseSize / 2, c.maxHeight - 24 - _baseSize / 2);
      final center = _origin ?? rest;
      final knobDx = _steer * (_baseSize / 2 - _knobSize / 2 + 6);
      final touching = _pointer != null;
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (_pointer != null) return;
          _pointer = e.pointer;
          _origin = e.localPosition;
          _steer = 0;
          _changed();
        },
        onPointerMove: (e) {
          if (e.pointer != _pointer || _origin == null) return;
          _steer = ((e.localPosition.dx - _origin!.dx) / _range).clamp(-1.0, 1.0);
          setState(() {});
        },
        onPointerUp: (e) => _release(e.pointer),
        onPointerCancel: (e) => _release(e.pointer),
        child: Stack(children: [
          Positioned(
            left: center.dx - _baseSize / 2,
            top: center.dy - _baseSize / 2,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 150),
              opacity: touching ? 1 : 0.55,
              child: SizedBox(
                width: _baseSize,
                height: _baseSize,
                child: Stack(alignment: Alignment.center, children: [
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.black38,
                      border: Border.all(color: Colors.white38, width: 2),
                    ),
                  ),
                  const Positioned(left: 8, child: Icon(Icons.chevron_left, color: Colors.white54, size: 34)),
                  const Positioned(right: 8, child: Icon(Icons.chevron_right, color: Colors.white54, size: 34)),
                  Transform.translate(
                    offset: Offset(knobDx, 0),
                    child: Container(
                      width: _knobSize,
                      height: _knobSize,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: touching ? Colors.white : Colors.white70,
                        boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 8)],
                      ),
                      child: const Icon(Icons.swap_horiz, color: Colors.black54),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ]),
      );
    });
  }

  void _release(int pointer) {
    if (pointer != _pointer) return;
    _pointer = null;
    _origin = null;
    _steer = 0;
    _changed();
  }

  // ---- pedalen

  Widget _pedals() {
    return Align(
      alignment: Alignment.bottomRight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 0, 24, 20),
        child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
          _pedal(
            label: 'REM',
            icon: Icons.keyboard_double_arrow_down,
            active: _brake,
            color: Colors.white70,
            width: 96,
            height: 96,
            onChanged: (v) {
              _brake = v;
              _changed();
            },
          ),
          const SizedBox(width: 16),
          _pedal(
            label: 'GAS',
            icon: Icons.keyboard_double_arrow_up,
            active: _gas,
            color: const Color(0xFFF11B1F),
            width: 110,
            height: 160,
            onChanged: (v) {
              _gas = v;
              _changed();
            },
          ),
        ]),
      ),
    );
  }

  Widget _pedal({
    required String label,
    required IconData icon,
    required bool active,
    required Color color,
    required double width,
    required double height,
    required ValueChanged<bool> onChanged,
  }) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => onChanged(true),
      onPointerUp: (_) => onChanged(false),
      onPointerCancel: (_) => onChanged(false),
      child: AnimatedScale(
        duration: const Duration(milliseconds: 80),
        scale: active ? 0.94 : 1,
        child: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: active ? color : color.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Colors.white54, width: 2),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: Colors.white, size: 32),
            Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 1.5)),
          ]),
        ),
      ),
    );
  }
}
