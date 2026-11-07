import 'dart:async';

import 'package:flutter/material.dart';

/// Racegame-besturing, multi-touch:
/// - links: stuurzone — sleep je duim links/rechts (analoog), veert terug bij loslaten
/// - rechts: GAS- en REM-pedaal
/// Stuurt ±20× per seconde (x = sturen -1..1, y = gas 1 / rem -1) zolang er iets ingedrukt is,
/// en één keer (0, 0) als alles losgelaten wordt.
class RaceControls extends StatefulWidget {
  const RaceControls({super.key, required this.onInput});

  final void Function(double x, double y) onInput;

  @override
  State<RaceControls> createState() => _RaceControlsState();
}

class _RaceControlsState extends State<RaceControls> {
  double _steer = 0;
  bool _gas = false, _brake = false;
  int? _steerPointer;
  double _steerOriginX = 0;
  Timer? _timer;

  static const _steerRange = 70.0; // pixels voor vol uitslaan

  double get _throttle => _gas ? 1 : (_brake ? -1 : 0);

  void _changed() {
    final active = _steerPointer != null || _gas || _brake;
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
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _steeringPad(),
            const Spacer(),
            _pedal(label: 'REM', icon: Icons.keyboard_double_arrow_down, active: _brake, color: Colors.white70,
                width: 82, height: 82, onChanged: (v) {
              _brake = v;
              _changed();
            }),
            const SizedBox(width: 12),
            _pedal(label: 'GAS', icon: Icons.keyboard_double_arrow_up, active: _gas, color: const Color(0xFFF11B1F),
                width: 92, height: 140, onChanged: (v) {
              _gas = v;
              _changed();
            }),
          ],
        ),
      ),
    );
  }

  Widget _steeringPad() {
    const w = 200.0, h = 110.0;
    final knobX = (w / 2) + _steer * (w / 2 - 34);
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (_steerPointer != null) return;
        _steerPointer = e.pointer;
        _steerOriginX = e.localPosition.dx;
        _steer = 0;
        _changed();
      },
      onPointerMove: (e) {
        if (e.pointer != _steerPointer) return;
        _steer = ((e.localPosition.dx - _steerOriginX) / _steerRange).clamp(-1.0, 1.0);
        setState(() {});
      },
      onPointerUp: (e) => _releaseSteer(e.pointer),
      onPointerCancel: (e) => _releaseSteer(e.pointer),
      child: Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          color: Colors.black45,
          borderRadius: BorderRadius.circular(h / 2),
          border: Border.all(color: Colors.white24, width: 2),
        ),
        child: Stack(children: [
          const Positioned.fill(
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Padding(padding: EdgeInsets.only(left: 14), child: Icon(Icons.chevron_left, color: Colors.white38, size: 36)),
              Padding(padding: EdgeInsets.only(right: 14), child: Icon(Icons.chevron_right, color: Colors.white38, size: 36)),
            ]),
          ),
          AnimatedPositioned(
            duration: Duration(milliseconds: _steerPointer == null ? 120 : 0),
            left: knobX - 30,
            top: h / 2 - 30,
            child: Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _steerPointer != null ? Colors.white : Colors.white70,
              ),
              child: const Icon(Icons.swap_horiz, color: Colors.black54),
            ),
          ),
        ]),
      ),
    );
  }

  void _releaseSteer(int pointer) {
    if (pointer != _steerPointer) return;
    _steerPointer = null;
    _steer = 0;
    _changed();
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
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: active ? color : color.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white54, width: 2),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: Colors.white, size: 30),
          Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 1.5)),
        ]),
      ),
    );
  }
}
