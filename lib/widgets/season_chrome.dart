import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/season.dart';

/// Thema-aankleding van de hoofdschermen (zie AppScaffold):
/// - [SeasonAppBarBackground]: achtergrond van de titelbalk
/// - [SeasonGarland]: slinger onder de titelbalk (lichtjes, spinnetje, vlaggetjes, ...)
/// - [SeasonGround]: strook boven de navigatiebalk (sneeuw, kerkhof, gras, duinen, racebaan, ...)

/// Tekstkleur van de titelbalk per thema (op een gele stripboek-balk moet die zwart zijn).
Color seasonAppBarForeground(Season s) => s == Season.toon ? Colors.black : Colors.white;

// ------------------------------------------------------------------ titelbalk

class SeasonAppBarBackground extends StatelessWidget {
  const SeasonAppBarBackground({super.key, required this.season});
  final Season season;

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _AppBarPainter(season), child: const SizedBox.expand());
}

/// Rustige titelbalk: een zachte gloed in de themakleur en een dun lijntje eronder.
class SeasonAppBarCalm extends StatelessWidget {
  const SeasonAppBarCalm({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.alphaBlend(c.primary.withValues(alpha: 0.16), c.surface), c.surface],
        ),
        border: Border(bottom: BorderSide(color: c.primary.withValues(alpha: 0.35), width: 1.5)),
      ),
      child: const SizedBox.expand(),
    );
  }
}

class _AppBarPainter extends CustomPainter {
  _AppBarPainter(this.s);
  final Season s;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final w = size.width, h = size.height;
    final rng = Random(7);
    Paint grad(List<Color> c) => Paint()..shader = LinearGradient(colors: c, begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(r);
    switch (s) {
      case Season.christmas:
        canvas.drawRect(r, grad(const [Color(0xFF7A0C14), Color(0xFF0E3D22)]));
        final dot = Paint()..color = Colors.white.withValues(alpha: 0.5);
        for (var i = 0; i < 40; i++) {
          canvas.drawCircle(Offset(rng.nextDouble() * w, rng.nextDouble() * h), 0.8 + rng.nextDouble() * 1.6, dot);
        }
      case Season.halloween:
        canvas.drawRect(r, grad(const [Color(0xFF2A0E3D), Color(0xFF0D0612)]));
        // maan rechts
        canvas.drawCircle(Offset(w - 46, h * 0.55), 26, Paint()..color = const Color(0x55FFB347)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
        canvas.drawCircle(Offset(w - 46, h * 0.55), 17, Paint()..color = const Color(0xFFFFD27A));
        _web(canvas, Offset.zero, 58, const Color(0x99D8D8E0));
      case Season.easter:
        canvas.drawRect(r, grad(const [Color(0xFF5B3E8A), Color(0xFF8A3E6B)]));
        final cols = [const Color(0x66FFB8D2), const Color(0x66B4E6FF), const Color(0x66C0FFC8), const Color(0x66FFF0A0)];
        for (var i = 0; i < 18; i++) {
          final c = Offset(rng.nextDouble() * w, rng.nextDouble() * h);
          canvas.drawOval(Rect.fromCenter(center: c, width: 8, height: 11), Paint()..color = cols[i % cols.length]);
        }
      case Season.toon:
        canvas.drawRect(r, Paint()..color = const Color(0xFFFFD400));
        final dot = Paint()..color = const Color(0x33E53935);
        for (var y = 6.0; y < h; y += 9) {
          for (var x = (y ~/ 9).isEven ? 4.0 : 8.5; x < w; x += 9) {
            final k = (x / w);
            canvas.drawCircle(Offset(x, y), 0.6 + 2.2 * k, dot);
          }
        }
        canvas.drawRect(Rect.fromLTWH(0, h - 3.5, w, 3.5), Paint()..color = Colors.black);
      case Season.desert:
        canvas.drawRect(r, Paint()..shader = const LinearGradient(colors: [Color(0xFF243B73), Color(0xFFC0603A)], begin: Alignment.topCenter, end: Alignment.bottomCenter).createShader(r));
        canvas.drawCircle(Offset(w - 52, h * 0.62), 20, Paint()..color = const Color(0xFFFFD27A));
        final mesa = Paint()..color = const Color(0xFF6B2E1E);
        canvas.drawPath(
            Path()
              ..moveTo(0, h)
              ..lineTo(0, h - 8)
              ..lineTo(w * 0.12, h - 8)
              ..lineTo(w * 0.15, h - 22)
              ..lineTo(w * 0.32, h - 22)
              ..lineTo(w * 0.35, h - 8)
              ..lineTo(w * 0.62, h - 8)
              ..lineTo(w * 0.65, h - 16)
              ..lineTo(w * 0.78, h - 16)
              ..lineTo(w * 0.8, h - 6)
              ..lineTo(w, h - 6)
              ..lineTo(w, h)
              ..close(),
            mesa);
      case Season.cars:
        canvas.drawRect(r, grad(const [Color(0xFFB3150F), Color(0xFF4A0907)]));
        // dambordstrook onderaan
        const cell = 7.0;
        for (var x = 0.0; x < w; x += cell) {
          for (var row = 0; row < 2; row++) {
            final black = ((x / cell).round() + row).isEven;
            canvas.drawRect(Rect.fromLTWH(x, h - cell * (2 - row), cell, cell), Paint()..color = black ? Colors.black : Colors.white);
          }
        }
      case Season.none:
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _AppBarPainter old) => old.s != s;
}

void _web(Canvas canvas, Offset corner, double size, Color color) {
  final p = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.8;
  const n = 5;
  final dirs = [for (var k = 0; k < n; k++) Offset(cos(k * pi / 2 / (n - 1)), sin(k * pi / 2 / (n - 1)))];
  for (final d in dirs) {
    canvas.drawLine(corner, corner + d * size, p);
  }
  for (final f in [0.3, 0.55, 0.8]) {
    final path = Path()..moveTo(corner.dx + dirs[0].dx * size * f, corner.dy + dirs[0].dy * size * f);
    for (var k = 1; k < n; k++) {
      final b = corner + dirs[k] * size * f;
      final mid = corner + (dirs[k - 1] + dirs[k]) * 0.5 * size * f * 0.86;
      path.quadraticBezierTo(mid.dx, mid.dy, b.dx, b.dy);
    }
    canvas.drawPath(path, p);
  }
}

// ------------------------------------------------------------------ geanimeerde basis

abstract class _Animated extends StatefulWidget {
  const _Animated({super.key, required this.season});
  final Season season;
  CustomPainter painter(Season s, double t);

  @override
  State<_Animated> createState() => _AnimatedState();
}

class _AnimatedState extends State<_Animated> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _t = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) => _t.value = d.inMicroseconds / 1e6)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  // Nooit oneindig groot worden: zonder begrensde hoogte (bv. in AppBar.bottom) 26 px hoog.
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, c) => SizedBox(
          width: c.hasBoundedWidth ? c.maxWidth : 0,
          height: c.hasBoundedHeight ? c.maxHeight : 26,
          child: RepaintBoundary(
            child: ValueListenableBuilder<double>(
              valueListenable: _t,
              builder: (_, t, _) => CustomPaint(painter: widget.painter(widget.season, t), child: const SizedBox.expand()),
            ),
          ),
        ),
      );
}

// ------------------------------------------------------------------ slinger onder de titelbalk

class SeasonGarland extends _Animated implements PreferredSizeWidget {
  const SeasonGarland({super.key, required super.season});

  @override
  Size get preferredSize => const Size.fromHeight(26);

  @override
  CustomPainter painter(Season s, double t) => _GarlandPainter(s, t);
}

class _GarlandPainter extends CustomPainter {
  _GarlandPainter(this.s, this.t);
  final Season s;
  final double t;

  static const _xmas = [Color(0xFFFF3B30), Color(0xFF34C759), Color(0xFFFFCC00), Color(0xFF3D8BFF)];
  static const _spooky = [Color(0xFFFF8A00), Color(0xFFA35BFF)];
  static const _pastel = [Color(0xFFFFB8D2), Color(0xFFB4E6FF), Color(0xFFC0FFC8), Color(0xFFFFF0A0), Color(0xFFDCC8FF)];
  static const _desert = [Color(0xFFC0603A), Color(0xFF2E8B8B), Color(0xFFF2C14E)];

  /// punt op een doorhangende draad (twee bogen over de breedte)
  Offset _wire(double x, double w, double top, double sag) {
    final seg = w / 2;
    final u = (x % seg) / seg;
    return Offset(x, top + sin(u * pi) * sag);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final wire = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    void drawWire(Color c, double sag) {
      wire.color = c;
      final path = Path()..moveTo(0, 1);
      for (var x = 0.0; x <= w; x += 4) {
        final p = _wire(x, w, 1, sag);
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, wire);
    }

    switch (s) {
      case Season.christmas || Season.halloween:
        final cols = s == Season.christmas ? _xmas : _spooky;
        drawWire(s == Season.christmas ? const Color(0xFF1E4D2B) : Colors.black, 10);
        var i = 0;
        for (var x = 10.0; x < w; x += 22, i++) {
          final p = _wire(x, w, 1, 10);
          final c = cols[i % cols.length];
          final on = 0.55 + 0.45 * sin(t * 3 + i * 1.7).abs();
          canvas.drawCircle(p + const Offset(0, 6), 7, Paint()..color = c.withValues(alpha: 0.35 * on)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
          canvas.drawRect(Rect.fromCenter(center: p + const Offset(0, 1.5), width: 3, height: 3), Paint()..color = const Color(0xFF333333));
          canvas.drawOval(Rect.fromCenter(center: p + const Offset(0, 6), width: 6, height: 9), Paint()..color = Color.lerp(c.withValues(alpha: 0.5), c, on)!);
        }
        if (s == Season.halloween) {
          // spinnetje dat aan een draadje op en neer gaat
          final x = w * 0.82;
          final y = 6 + (sin(t * 1.4) * 0.5 + 0.5) * (h - 10);
          canvas.drawLine(Offset(x, 0), Offset(x, y), Paint()..color = Colors.white54..strokeWidth = 0.7);
          final leg = Paint()
            ..color = Colors.black
            ..strokeWidth = 1.1;
          for (var k = 0; k < 4; k++) {
            final dy = -3 + k * 2.2;
            final wig = sin(t * 8 + k) * 1.2;
            canvas.drawLine(Offset(x, y + dy * 0.4), Offset(x - 7, y + dy + wig), leg);
            canvas.drawLine(Offset(x, y + dy * 0.4), Offset(x + 7, y + dy - wig), leg);
          }
          canvas.drawOval(Rect.fromCenter(center: Offset(x, y + 1), width: 7, height: 8), Paint()..color = Colors.black);
          canvas.drawCircle(Offset(x - 1.3, y), 0.9, Paint()..color = Colors.red);
          canvas.drawCircle(Offset(x + 1.3, y), 0.9, Paint()..color = Colors.red);
        }
      case Season.easter || Season.desert || Season.cars:
        drawWire(s == Season.desert ? const Color(0xFF8B6B3D) : Colors.white70, 7);
        final cols = s == Season.easter ? _pastel : _desert;
        var i = 0;
        for (var x = 2.0; x < w - 14; x += 18, i++) {
          final a = _wire(x, w, 1, 7), b = _wire(x + 14, w, 1, 7);
          final sway = sin(t * 2 + i) * 1.5;
          final tip = Offset((a.dx + b.dx) / 2 + sway, max(a.dy, b.dy) + 14);
          final flag = Path()
            ..moveTo(a.dx, a.dy)
            ..lineTo(b.dx, b.dy)
            ..lineTo(tip.dx, tip.dy)
            ..close();
          if (s == Season.cars) {
            // dambord-wimpel
            canvas.save();
            canvas.clipPath(flag);
            const c = 3.5;
            for (var yy = a.dy - 2; yy < tip.dy; yy += c) {
              for (var xx = a.dx; xx < b.dx; xx += c) {
                final black = (((xx - a.dx) / c).floor() + ((yy - a.dy) / c).floor()).isEven;
                canvas.drawRect(Rect.fromLTWH(xx, yy, c, c), Paint()..color = black ? Colors.black : Colors.white);
              }
            }
            canvas.restore();
          } else {
            canvas.drawPath(flag, Paint()..color = cols[i % cols.length]);
          }
        }
      case Season.toon:
        // stripboekrand: zigzag met sterretjes
        final zig = Path()..moveTo(0, 0);
        for (var x = 0.0; x <= w; x += 10) {
          zig.lineTo(x + 5, 9);
          zig.lineTo(x + 10, 0);
        }
        zig
          ..lineTo(w, 0)
          ..close();
        canvas.drawPath(zig, Paint()..color = const Color(0xFFFFD400));
        canvas.drawPath(zig, Paint()
          ..color = Colors.black
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
        final rng = Random(3);
        for (var k = 0; k < 6; k++) {
          final c = Offset(rng.nextDouble() * w, 16 + rng.nextDouble() * 6);
          final on = (sin(t * 2.5 + k * 1.3) * 0.5 + 0.5);
          _star(canvas, c, 3 + on * 3, Color.lerp(const Color(0x00FFFFFF), const Color(0xFFFFFFFF), on)!);
        }
      case Season.none:
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _GarlandPainter old) => true;
}

void _star(Canvas canvas, Offset c, double r, Color color) {
  final p = Path();
  for (var k = 0; k < 10; k++) {
    final a = -pi / 2 + k * pi / 5;
    final rr = k.isEven ? r : r * 0.45;
    final q = c + Offset(cos(a), sin(a)) * rr;
    k == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
  }
  canvas.drawPath(p..close(), Paint()..color = color);
}

// ------------------------------------------------------------------ strook boven de navigatiebalk

class SeasonGround extends _Animated {
  const SeasonGround({super.key, required super.season});

  @override
  CustomPainter painter(Season s, double t) => _GroundPainter(s, t);
}

class _GroundPainter extends CustomPainter {
  _GroundPainter(this.s, this.t);
  final Season s;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rng = Random(11);
    Path hills(double base, double amp, double waves, double phase) {
      final p = Path()..moveTo(0, h);
      for (var x = 0.0; x <= w; x += 4) {
        p.lineTo(x, base - amp * (0.5 + 0.5 * sin(x / w * waves * pi * 2 + phase)));
      }
      return p
        ..lineTo(w, h)
        ..close();
    }

    switch (s) {
      case Season.christmas:
        for (var i = 0; i < 7; i++) {
          final x = (i + 0.5) * w / 7 + (rng.nextDouble() - 0.5) * 20;
          _tree(canvas, Offset(x, h - 10), 14 + rng.nextDouble() * 8);
        }
        canvas.drawPath(hills(h - 6, 8, 3, 0.5), Paint()..color = Colors.white);
        canvas.drawPath(hills(h - 2, 5, 5, 1.7), Paint()..color = const Color(0xFFDDE8F5));
        for (var i = 0; i < 4; i++) {
          final x = w * (0.15 + i * 0.23);
          final c = [Colors.red, Colors.green, Colors.blue, Colors.amber][i];
          final r = Rect.fromLTWH(x, h - 20, 13, 12);
          canvas.drawRect(r, Paint()..color = c.shade700);
          canvas.drawRect(Rect.fromLTWH(x + 5, h - 20, 3, 12), Paint()..color = const Color(0xFFFFD54F));
        }
      case Season.halloween:
        canvas.drawPath(hills(h - 8, 6, 2, 0.3), Paint()..color = const Color(0xFF1A0F24));
        for (var i = 0; i < 6; i++) {
          final x = (i + 0.5) * w / 6 + (rng.nextDouble() - 0.5) * 18;
          if (i.isEven) {
            // grafsteen
            final r = RRect.fromRectAndCorners(Rect.fromLTWH(x - 7, h - 30, 14, 20), topLeft: const Radius.circular(7), topRight: const Radius.circular(7));
            canvas.drawRRect(r, Paint()..color = const Color(0xFF6B6B78));
          } else {
            _pumpkin(canvas, Offset(x, h - 14), 9, 0.6 + 0.4 * sin(t * 4 + i).abs());
          }
        }
      case Season.easter:
        canvas.drawPath(hills(h - 10, 6, 3, 0.2), Paint()..color = const Color(0xFF5DBB63));
        final blade = Paint()
          ..color = const Color(0xFF3E9C47)
          ..strokeWidth = 1.4;
        for (var x = 0.0; x < w; x += 5) {
          final sway = sin(t * 2 + x * 0.1) * 1.5;
          canvas.drawLine(Offset(x, h), Offset(x + sway, h - 12 - (x * 7 % 6)), blade);
        }
        const eggs = [Color(0xFFFFB8D2), Color(0xFFB4E6FF), Color(0xFFFFF0A0), Color(0xFFDCC8FF), Color(0xFFC0FFC8)];
        for (var i = 0; i < 5; i++) {
          final c = Offset((i + 0.5) * w / 5 + (rng.nextDouble() - 0.5) * 30, h - 13);
          canvas.drawOval(Rect.fromCenter(center: c, width: 12, height: 15), Paint()..color = eggs[i]);
          canvas.drawLine(c + const Offset(-6, 0), c + const Offset(6, 0), Paint()
            ..color = eggs[(i + 2) % 5]
            ..strokeWidth = 2.5);
        }
      case Season.toon:
        final outline = Paint()
          ..color = Colors.black
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2;
        final back = hills(h - 10, 12, 2, 1.2), front = hills(h - 3, 8, 3, 0.1);
        canvas.drawPath(back, Paint()..color = const Color(0xFF7CD34B));
        canvas.drawPath(back, outline);
        for (var i = 0; i < 4; i++) {
          final x = w * (0.12 + i * 0.26);
          canvas.drawLine(Offset(x, h - 8), Offset(x, h - 28), Paint()
            ..color = Colors.white
            ..strokeWidth = 2);
          final c = Offset(x, h - 31);
          canvas.drawCircle(c, 7, Paint()..color = [Colors.pinkAccent, Colors.lightBlueAccent, Colors.orangeAccent, Colors.purpleAccent][i]);
          canvas.drawCircle(c, 7, outline);
        }
        canvas.drawPath(front, Paint()..color = const Color(0xFF4CAF50));
        canvas.drawPath(front, outline);
      case Season.desert:
        canvas.drawPath(hills(h - 10, 10, 1.5, 2.0), Paint()..color = const Color(0xFFD9A066));
        for (var i = 0; i < 3; i++) {
          _cactus(canvas, Offset(w * (0.18 + i * 0.33) + (rng.nextDouble() - 0.5) * 30, h - 8), 22 + rng.nextDouble() * 10);
        }
        canvas.drawPath(hills(h - 3, 6, 2.5, 0.4), Paint()..color = const Color(0xFFE8BE84));
      case Season.cars:
        // racebaan: rood-witte kerb, asfalt met onderbroken middenlijn (die "rijdt")
        canvas.drawRect(Rect.fromLTWH(0, h - 24, w, 24), Paint()..color = const Color(0xFF3A3A3E));
        const kerb = 10.0;
        final off = (t * 60) % (kerb * 2);
        for (var x = -kerb * 2 + off; x < w; x += kerb) {
          final red = ((x - off) / kerb).round().isEven;
          canvas.drawRect(Rect.fromLTWH(x, h - 28, kerb, 4), Paint()..color = red ? const Color(0xFFD7261E) : Colors.white);
        }
        final dash = (t * 90) % 36;
        for (var x = -36 + dash; x < w; x += 36) {
          canvas.drawRect(Rect.fromLTWH(x, h - 13, 18, 2.5), Paint()..color = const Color(0xFFF5C400));
        }
      case Season.none:
        break;
    }
  }

  void _tree(Canvas canvas, Offset base, double hgt) {
    final p = Path()
      ..moveTo(base.dx, base.dy - hgt)
      ..lineTo(base.dx + hgt * 0.38, base.dy)
      ..lineTo(base.dx - hgt * 0.38, base.dy)
      ..close();
    canvas.drawPath(p, Paint()..color = const Color(0xFF1E6B35));
  }

  void _pumpkin(Canvas canvas, Offset c, double r, double glow) {
    canvas.drawOval(Rect.fromCenter(center: c, width: r * 2.4, height: r * 1.8), Paint()..color = const Color(0xFFF57C00));
    canvas.drawRect(Rect.fromLTWH(c.dx - 1, c.dy - r * 1.15, 2.5, 4), Paint()..color = const Color(0xFF4E5B1E));
    final face = Paint()..color = Color.lerp(const Color(0xFF7A3B00), const Color(0xFFFFE082), glow)!;
    canvas.drawPath(Path()..addPolygon([c + Offset(-r * 0.7, -r * 0.1), c + Offset(-r * 0.25, -r * 0.1), c + Offset(-r * 0.47, -r * 0.5)], true), face);
    canvas.drawPath(Path()..addPolygon([c + Offset(r * 0.7, -r * 0.1), c + Offset(r * 0.25, -r * 0.1), c + Offset(r * 0.47, -r * 0.5)], true), face);
    canvas.drawPath(Path()..addPolygon([c + Offset(-r * 0.7, r * 0.2), c + Offset(r * 0.7, r * 0.2), c + Offset(0, r * 0.6)], true), face);
  }

  void _cactus(Canvas canvas, Offset base, double hgt) {
    final p = Paint()
      ..color = const Color(0xFF2E7D32)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(base, base - Offset(0, hgt), p..strokeWidth = 6);
    canvas.drawLine(base - Offset(0, hgt * 0.45), base - Offset(8, hgt * 0.45), p..strokeWidth = 4);
    canvas.drawLine(base - Offset(8, hgt * 0.45), base - Offset(8, hgt * 0.75), p);
    canvas.drawLine(base - Offset(0, hgt * 0.6), base - Offset(-7, hgt * 0.6), p);
    canvas.drawLine(base - Offset(-7, hgt * 0.6), base - Offset(-7, hgt * 0.85), p);
  }

  @override
  bool shouldRepaint(covariant _GroundPainter old) => true;
}
