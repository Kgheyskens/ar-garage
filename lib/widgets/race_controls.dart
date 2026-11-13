import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../models/models.dart';

/// Racegame-besturing voor een liggende gsm, multi-touch. Instelbaar (Profiel ▸ Instellingen):
///
/// Sturen (stuurhelft, standaard links):
/// - joystick: VASTE joystick. De hele helft is stuurzone: hoe verder links/rechts van het midden van de
///   joystick je duim staat, hoe harder je stuurt. Je mag buiten de zone schuiven, de duim blijft gevolgd.
/// - wheel: stuurwiel. Leg je duim erop en draai rond het midden (± 120° = vol uitgestuurd).
/// - buttons: twee grote knoppen ◀ ▶ (ingedrukt = vol sturen).
/// Gas/rem (andere helft):
/// - pedals: GAS- en REM-knop (ingedrukt houden)
/// - slider: schuiver; omhoog duwen = gas, omlaag = remmen, traploos; loslaten = terug naar 0
///
/// Stuurt 20× per seconde (x = sturen -1..1, y = gas 1 / rem -1) zolang er iets ingedrukt is,
/// en één keer (0, 0) als alles losgelaten wordt.
class RaceControls extends StatefulWidget {
  const RaceControls({super.key, required this.onInput, this.settings = const ControlSettings()});

  final void Function(double x, double y) onInput;
  final ControlSettings settings;

  @override
  State<RaceControls> createState() => _RaceControlsState();
}

class _RaceControlsState extends State<RaceControls> {
  static const _baseSize = 150.0;
  static const _knobSize = 66.0;

  // sturen
  double _steer = 0;
  int? _steerPointer;
  double _wheelStart = 0, _wheelAngle = 0; // stuurwiel: hoek bij het neerleggen / nu (radialen)
  final Map<int, int> _buttonPointers = {}; // knoppen: pointer → -1 / 1

  // gas/rem
  bool _gas = false, _brake = false;
  double _slider = 0; // -1..1
  int? _sliderPointer;
  Timer? _timer;

  ControlSettings get s => widget.settings;

  double get _throttle => s.throttle == 'slider' ? _slider : (_gas ? 1 : (_brake ? -1 : 0));

  /// Gevoeligheid: bij 1,5 heb je minder uitslag nodig voor hetzelfde stuur.
  double _sens(double v) => (v * s.sensitivity).clamp(-1.0, 1.0);

  void _changed() {
    final active = _steerPointer != null || _buttonPointers.isNotEmpty || _gas || _brake || _sliderPointer != null;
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
    final steer = Expanded(child: _steerZone());
    final pedals = Expanded(child: s.throttle == 'slider' ? _sliderZone() : _pedals());
    return SafeArea(
      child: Row(children: s.swapSides ? [pedals, steer] : [steer, pedals]),
    );
  }

  // ------------------------------------------------------------------ sturen

  Widget _steerZone() => LayoutBuilder(builder: (context, c) {
        // vaste plek: onderaan, iets naar de buitenkant van het scherm
        final cx = s.swapSides ? c.maxWidth - 24 - _baseSize / 2 : 24 + _baseSize / 2;
        final center = Offset(cx, c.maxHeight - 24 - _baseSize / 2);
        return switch (s.steering) {
          'wheel' => _wheel(center),
          'buttons' => _buttons(),
          _ => _joystick(center),
        };
      });

  // -- vaste joystick: de hele zone stuurt, gemeten vanaf het midden van de joystick
  Widget _joystick(Offset center) {
    const range = 80.0; // pixels naast het midden voor vol uitslaan (bij gevoeligheid 1)
    void update(Offset p) => _steer = _sens((p.dx - center.dx) / range);
    final knobDx = _steer * (_baseSize / 2 - _knobSize / 2 + 6);
    final touching = _steerPointer != null;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (_steerPointer != null) return;
        _steerPointer = e.pointer;
        update(e.localPosition);
        _changed();
      },
      onPointerMove: (e) {
        if (e.pointer != _steerPointer) return;
        update(e.localPosition); // ook buiten de zone blijft je duim gevolgd
        setState(() {});
      },
      onPointerUp: (e) => _releaseSteer(e.pointer),
      onPointerCancel: (e) => _releaseSteer(e.pointer),
      child: Stack(children: [
        Positioned(
          left: center.dx - _baseSize / 2,
          top: center.dy - _baseSize / 2,
          child: Opacity(
            opacity: touching ? 1 : 0.6,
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
  }

  // -- stuurwiel: draaien rond het midden
  Widget _wheel(Offset center) {
    const size = 170.0;
    const maxTurn = 2 * pi / 3; // 120° = vol uitgestuurd
    final wheelCenter = Offset(center.dx, center.dy - 10);
    double angleOf(Offset p) => atan2(p.dx - wheelCenter.dx, -(p.dy - wheelCenter.dy));
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (_steerPointer != null) return;
        _steerPointer = e.pointer;
        _wheelStart = angleOf(e.localPosition) - _wheelAngle;
        _changed();
      },
      onPointerMove: (e) {
        if (e.pointer != _steerPointer) return;
        var a = angleOf(e.localPosition) - _wheelStart;
        a = atan2(sin(a), cos(a)); // binnen -180..180°
        _wheelAngle = a.clamp(-maxTurn, maxTurn);
        _steer = _sens(_wheelAngle / maxTurn);
        setState(() {});
      },
      onPointerUp: (e) => _releaseSteer(e.pointer),
      onPointerCancel: (e) => _releaseSteer(e.pointer),
      child: Stack(children: [
        Positioned(
          left: wheelCenter.dx - size / 2,
          top: wheelCenter.dy - size / 2,
          child: Opacity(
            opacity: _steerPointer != null ? 1 : 0.7,
            child: Transform.rotate(
              angle: _wheelAngle,
              child: CustomPaint(size: const Size(size, size), painter: _WheelPainter()),
            ),
          ),
        ),
      ]),
    );
  }

  // -- knoppen ◀ ▶
  Widget _buttons() => Align(
        alignment: s.swapSides ? Alignment.bottomRight : Alignment.bottomLeft,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _steerButton(-1, Icons.arrow_back_ios_new),
            const SizedBox(width: 16),
            _steerButton(1, Icons.arrow_forward_ios),
          ]),
        ),
      );

  Widget _steerButton(int dir, IconData icon) {
    final active = _buttonPointers.containsValue(dir);
    void apply() {
      final sum = _buttonPointers.values.fold<int>(0, (a, b) => a + b);
      _steer = _sens(sum.toDouble());
      _changed();
    }

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        _buttonPointers[e.pointer] = dir;
        apply();
      },
      onPointerUp: (e) {
        _buttonPointers.remove(e.pointer);
        apply();
      },
      onPointerCancel: (e) {
        _buttonPointers.remove(e.pointer);
        apply();
      },
      child: Container(
        width: 104,
        height: 104,
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.white24,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white54, width: 2),
        ),
        child: Icon(icon, size: 40, color: active ? Colors.black87 : Colors.white),
      ),
    );
  }

  void _releaseSteer(int pointer) {
    if (pointer != _steerPointer) return;
    _steerPointer = null;
    _steer = 0;
    _wheelAngle = 0;
    _changed();
  }

  // ------------------------------------------------------------------ gas/rem: schuiver

  Widget _sliderZone() => LayoutBuilder(builder: (context, c) {
        const w = 96.0, h = 230.0;
        final left = s.swapSides ? 24.0 : c.maxWidth - 24 - w;
        final top = c.maxHeight - 20 - h;
        final mid = top + h / 2;
        void update(Offset p) => _slider = (-(p.dy - mid) / (h / 2 - 20)).clamp(-1.0, 1.0);
        final knobY = -_slider * (h / 2 - 34);
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            if (_sliderPointer != null) return;
            _sliderPointer = e.pointer;
            update(e.localPosition);
            _changed();
          },
          onPointerMove: (e) {
            if (e.pointer != _sliderPointer) return;
            update(e.localPosition);
            setState(() {});
          },
          onPointerUp: (e) => _releaseSlider(e.pointer),
          onPointerCancel: (e) => _releaseSlider(e.pointer),
          child: Stack(children: [
            Positioned(
              left: left,
              top: top,
              child: Container(
                width: w,
                height: h,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x99F11B1F), Color(0x22FFFFFF), Color(0x99FFFFFF)],
                  ),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: Colors.white54, width: 2),
                ),
                child: Stack(alignment: Alignment.center, children: [
                  const Positioned(top: 8, child: Text('GAS', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                  const Positioned(bottom: 8, child: Text('REM', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                  Transform.translate(
                    offset: Offset(0, knobY),
                    child: Container(
                      width: w - 18,
                      height: 44,
                      decoration: BoxDecoration(
                        color: _slider > 0.05 ? const Color(0xFFF11B1F) : (_slider < -0.05 ? Colors.white : Colors.white70),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 8)],
                      ),
                      child: const Icon(Icons.unfold_more, color: Colors.black54),
                    ),
                  ),
                ]),
              ),
            ),
          ]),
        );
      });

  void _releaseSlider(int pointer) {
    if (pointer != _sliderPointer) return;
    _sliderPointer = null;
    _slider = 0;
    _changed();
  }

  // ------------------------------------------------------------------ gas/rem: pedalen

  Widget _pedals() {
    return Align(
      alignment: s.swapSides ? Alignment.bottomLeft : Alignment.bottomRight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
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

/// Een eenvoudig racestuur: ring, drie spaken en een rode markering bovenaan.
class _WheelPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 8;
    canvas.drawCircle(c, r, Paint()..color = Colors.black38);
    final rim = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14;
    canvas.drawCircle(c, r, rim);
    final spoke = Paint()
      ..color = Colors.white70
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    for (final a in [0.0, pi, pi / 2]) { // links, rechts, onder
      canvas.drawLine(c, c + Offset(cos(a), sin(a)) * r, spoke);
    }
    canvas.drawCircle(c, 20, Paint()..color = Colors.white);
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -pi / 2 - 0.12, 0.24, false,
        Paint()
          ..color = const Color(0xFFF11B1F)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
