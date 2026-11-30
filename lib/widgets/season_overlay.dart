import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/season.dart';

/// Lichte animatie bovenop de hoofdschermen, per thema:
/// sneeuw (kerst), vleermuizen en spookjes (halloween), bloesem en eitjes (pasen),
/// oplichtende stripsterren (toon), stof en tuimelkruid (woestijn), snelheidsstrepen (cars).
/// Raakt nooit aanrakingen (IgnorePointer) en blijft doorschijnend.
class SeasonOverlay extends StatelessWidget {
  const SeasonOverlay({super.key, this.density = 1});

  /// 1 = feestelijk; lager = minder deeltjes (rustige modus gebruikt 0,35).
  final double density;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SeasonState>(
      valueListenable: seasonNotifier,
      builder: (_, s, _) => s.season == Season.none
          ? const SizedBox.shrink()
          : IgnorePointer(child: RepaintBoundary(child: _Particles(key: ValueKey('${s.season}$density'), season: s.season, density: density))),
    );
  }
}

class _Particles extends StatefulWidget {
  const _Particles({super.key, required this.season, this.density = 1});
  final Season season;
  final double density;

  @override
  State<_Particles> createState() => _ParticlesState();
}

/// Eén deeltje. glyph = emoji; zonder glyph: een bolletje in [color]; 'weed' = getekend tuimelkruid.
class _P {
  double x, y, vx, vy, size, phase, spin, alpha;
  double angle = 0, age = 0;
  final double life; // 0 = leeft tot het uit beeld is
  final String? glyph;
  final Color color;
  ui.Picture? picture; // getekend tuimelkruid (één keer opgenomen)
  _P(this.x, this.y, this.vx, this.vy, this.size, this.phase, this.spin, this.glyph, this.alpha,
      {this.life = 0, this.color = Colors.white});
}

class _ParticlesState extends State<_Particles> with SingleTickerProviderStateMixin {
  final _rng = Random();
  final _parts = <_P>[];
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _t = 0;
  final _tick = ValueNotifier<int>(0);
  Size _size = Size.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    for (final p in _parts) {
      p.picture?.dispose();
    }
    _ticker.dispose();
    _tick.dispose();
    super.dispose();
  }

  double _r(double a, double b) => a + _rng.nextDouble() * (b - a);

  void _spawn(Size size, {bool anywhere = false}) {
    final w = size.width, h = size.height;
    double y0(double top) => anywhere ? _rng.nextDouble() * h : top;
    switch (widget.season) {
      case Season.christmas:
        _parts.add(_P(_r(0, w), y0(-10), 0, _r(18, 48), _r(1.5, 4), _r(0, 6), 0, null, _r(0.35, 0.8)));
      case Season.halloween:
        final bat = _rng.nextDouble() < 0.75;
        final fromLeft = _rng.nextBool();
        final p = _P(
          anywhere ? _r(0, w) : (fromLeft ? -30 : w + 30),
          bat ? _r(40, 40 + h * 0.6) : h + 30,
          bat ? (fromLeft ? 1 : -1) * _r(40, 90) : _r(-5, 5),
          bat ? 0 : -_r(12, 22),
          bat ? _r(16, 26) : _r(22, 30),
          _r(0, 6),
          0,
          bat ? '🦇' : '👻',
          bat ? 0.5 : 0.28,
        );
        if (!bat && anywhere) p.y = h * _r(0.4, 1.0);
        _parts.add(p);
      case Season.easter:
        final egg = _rng.nextDouble() < 0.3;
        _parts.add(_P(_r(0, w), y0(-20), 0, _r(14, 32), egg ? 16 : _r(12, 18), _r(0, 6), _r(-0.75, 0.75),
            egg ? '🥚' : '🌸', egg ? 0.45 : 0.5));
      case Season.toon:
        // stripsterren die even opflitsen op een willekeurige plek
        const glyphs = ['⭐', '💥', '✨'];
        _parts.add(_P(_r(20, w - 20), _r(60, h - 60), 0, 0, _r(16, 30), _r(0, 6), _r(-1, 1),
            glyphs[_rng.nextInt(glyphs.length)], 0.55,
            life: _r(1.2, 2.2)));
        if (anywhere) _parts.last.age = _r(0, _parts.last.life);
      case Season.cars:
        // snelheidsstrepen die van rechts naar links over het scherm schieten
        _parts.add(_P(anywhere ? _r(0, w) : w + _r(10, 200), _r(20, h - 20), -_r(500, 900), 0, _r(40, 120), 0, 0, 'streak',
            _r(0.08, 0.2)));
      case Season.desert:
        if (_rng.nextDouble() < 0.05 && !_parts.any((p) => p.glyph == 'weed')) {
          final s = _r(20, 30);
          _parts.add(_P(-50, h - s - 4, _r(80, 130), 0, s, _r(0, 6), 0, 'weed', 1)..picture = _tumbleweed(s));
        } else {
          _parts.add(_P(anywhere ? _r(0, w) : -10, _r(0, h), _r(60, 140), _r(-6, 6), _r(1, 2.5), _r(0, 6), 0, null,
              _r(0.2, 0.45), color: const Color(0xFFE8C68A)));
        }
      case Season.none:
        break;
    }
  }

  int get _target => (_baseTarget * widget.density).ceil();

  int get _baseTarget => switch (widget.season) {
        Season.christmas => 45,
        Season.halloween => 6,
        Season.easter => 14,
        Season.toon => 5,
        Season.desert => 30,
        Season.cars => 9,
        Season.none => 0,
      };

  /// Tuimelkruid: een bol van veel gebogen takjes (bogen rond net-niet-het-midden, in bruintinten),
  /// met een donkere kern. Eén keer opgenomen als Picture en daarna enkel nog gedraaid.
  ui.Picture _tumbleweed(double r) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final rng = Random(_rng.nextInt(1 << 30));
    const browns = [Color(0xFF5A4326), Color(0xFF6E5330), Color(0xFF8B6B3D), Color(0xFFA5814F), Color(0xFFC09A63)];
    c.drawCircle(Offset.zero, r * 0.6, Paint()
      ..color = const Color(0x5A3C2814)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.25));
    for (var k = 0; k < 150; k++) {
      final oa = rng.nextDouble() * pi * 2, od = r * 0.35 * rng.nextDouble();
      final cc = Offset(cos(oa) * od, sin(oa) * od);
      final rr = r * (0.35 + rng.nextDouble() * 0.6);
      final a0 = rng.nextDouble() * pi * 2, span = 0.8 + rng.nextDouble() * 2.2;
      final path = Path();
      for (var i = 0; i < 16; i++) {
        final a = a0 + span * i / 15;
        var q = cc + Offset(cos(a) * rr, sin(a) * rr * 0.95);
        if (q.distance > r) q = q / q.distance * r;   // binnen de bol blijven
        i == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
      }
      c.drawPath(path, Paint()
        ..color = browns[rng.nextInt(browns.length)]
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 0.5 + rng.nextDouble() * 0.9);
    }
    return rec.endRecording();
  }

  void _onTick(Duration now) {
    final dt = ((now - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = now;
    _t += dt;
    if (_size.isEmpty) return;
    if (_parts.isEmpty) {
      for (var i = 0; i < _target; i++) {
        _spawn(_size, anywhere: true);
      }
    }
    final w = _size.width, h = _size.height;
    for (final p in _parts) {
      final sway = p.glyph == null && widget.season == Season.christmas || p.glyph == '🌸' ? sin(_t * 1.3 + p.phase) * 12 : 0.0;
      final flutter = p.glyph == '🦇' ? sin(_t * 3 + p.phase) * 25 : 0.0;
      p.x += (p.vx + sway) * dt;
      p.y += (p.vy + flutter) * dt;
      p.angle += (p.glyph == 'weed' ? p.vx / p.size : p.spin) * dt;
      p.age += dt;
    }
    _parts.removeWhere((p) {
      final gone = (p.life > 0 && p.age > p.life) || p.y > h + 40 || p.y < -60 || p.x < -150 || p.x > w + 250;
      if (gone) p.picture?.dispose();
      return gone;
    });
    while (_parts.length < _target) {
      _spawn(_size);
    }
    _tick.value++;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (_, c) {
      _size = c.biggest;
      return CustomPaint(size: c.biggest, painter: _Painter(_parts, _tick, () => _t));
    });
  }
}

class _Painter extends CustomPainter {
  _Painter(this.parts, Listenable repaint, this.time) : super(repaint: repaint);
  final List<_P> parts;
  final double Function() time;
  static final _glyphs = <String, TextPainter>{};

  TextPainter _glyph(String g, double size) {
    final key = '$g${size.round()}';
    return _glyphs.putIfAbsent(
        key,
        () => TextPainter(
              text: TextSpan(text: g, style: TextStyle(fontSize: size.roundToDouble())),
              textDirection: TextDirection.ltr,
            )..layout());
  }

  void _weed(Canvas canvas, _P p, Size size) {
    final r = p.size;
    final ground = size.height - 4;
    // stuiteren: af en toe een sprongetje, met een schaduw op de grond
    final hop = pow(sin(time() * 2.6 + p.phase).abs(), 1.5).toDouble() * r * 1.4;
    final cy = ground - r - hop;
    final sh = 1 - hop / (r * 2.2);
    canvas.drawOval(Rect.fromCenter(center: Offset(p.x, ground), width: r * 1.8 * sh, height: r * 0.35 * sh),
        Paint()..color = Colors.black.withValues(alpha: 0.25 * sh));
    if (p.picture == null) return;
    canvas.save();
    canvas.translate(p.x, cy);
    canvas.rotate(p.x / r);   // rollen: hoek = afgelegde weg / straal
    canvas.drawPicture(p.picture!);
    canvas.restore();
  }

  void _streak(Canvas canvas, _P p) {
    final paint = Paint()
      ..shader = ui.Gradient.linear(Offset(p.x, p.y), Offset(p.x + p.size, p.y),
          [Colors.white.withValues(alpha: p.alpha), Colors.white.withValues(alpha: 0)])
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(p.x, p.y), Offset(p.x + p.size, p.y), paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final dot = Paint();
    for (final p in parts) {
      if (p.glyph == null) {
        dot.color = p.color.withValues(alpha: p.alpha);
        canvas.drawCircle(Offset(p.x, p.y), p.size, dot);
        continue;
      }
      if (p.glyph == 'weed') {
        _weed(canvas, p, size);
        continue;
      }
      if (p.glyph == 'streak') {
        _streak(canvas, p);
        continue;
      }
      var alpha = p.alpha;
      var scale = 1.0;
      if (p.life > 0) {
        // opflitsen: groeien en weer verdwijnen
        final k = (p.age / p.life).clamp(0.0, 1.0);
        alpha *= sin(k * pi);
        scale = 0.6 + 0.6 * sin(k * pi);
      }
      final tp = _glyph(p.glyph!, p.size);
      canvas.save();
      canvas.translate(p.x, p.y);
      if (p.glyph == '🦇') {
        canvas.scale(1, 0.75 + 0.25 * sin(time() * 14 + p.phase).abs());
        if (p.vx < 0) canvas.scale(-1, 1);
      }
      canvas.scale(scale);
      canvas.rotate(p.angle);
      canvas.saveLayer(null, Paint()..color = Colors.white.withValues(alpha: alpha.clamp(0.0, 1.0)));
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _Painter old) => true;
}
