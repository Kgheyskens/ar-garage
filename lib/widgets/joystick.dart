import 'dart:async';

import 'package:flutter/material.dart';

/// Eenvoudige virtuele joystick. Geeft x en y tussen -1 en 1
/// (y = 1 is naar boven = gas geven). Stuurt ±20 updates per seconde
/// zolang je hem vasthoudt, en (0, 0) bij loslaten.
class Joystick extends StatefulWidget {
  const Joystick({super.key, required this.onChanged, this.size = 140});

  final void Function(double x, double y) onChanged;
  final double size;

  @override
  State<Joystick> createState() => _JoystickState();
}

class _JoystickState extends State<Joystick> {
  Offset _knob = Offset.zero; // in pixels t.o.v. het midden
  Timer? _timer;

  double get _radius => widget.size / 2;

  void _update(Offset local) {
    final center = Offset(_radius, _radius);
    var d = local - center;
    if (d.distance > _radius) d = d / d.distance * _radius;
    setState(() => _knob = d);
  }

  void _start(Offset local) {
    _update(local);
    _timer ??= Timer.periodic(const Duration(milliseconds: 50), (_) => _emit());
  }

  void _end() {
    _timer?.cancel();
    _timer = null;
    setState(() => _knob = Offset.zero);
    widget.onChanged(0, 0);
  }

  void _emit() => widget.onChanged(_knob.dx / _radius, -_knob.dy / _radius);

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final knobSize = widget.size * 0.4;
    return GestureDetector(
      onPanStart: (d) => _start(d.localPosition),
      onPanUpdate: (d) => _update(d.localPosition),
      onPanEnd: (_) => _end(),
      onPanCancel: _end,
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black45,
          border: Border.all(color: Colors.white38, width: 2),
        ),
        child: Center(
          child: Transform.translate(
            offset: _knob,
            child: Container(
              width: knobSize,
              height: knobSize,
              decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white70),
            ),
          ),
        ),
      ),
    );
  }
}
