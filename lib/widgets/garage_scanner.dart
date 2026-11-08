import 'dart:math';

import 'package:flutter/material.dart';

/// Garage-sfeer over het camerabeeld:
/// 1. een rolpoort die opengaat als de camera klaar is ("je rijdt de garage binnen")
/// 2. een scanner (rode hoeken, bewegende scanlijn) zolang je auto nog niet gescand is
/// 3. "Auto gedetecteerd · inladen…" terwijl je Porsche de garage in rijdt
/// Altijd: donkere randen en een warme gloed van de garagelampen bovenaan.
class GarageScanner extends StatefulWidget {
  const GarageScanner({
    super.key,
    required this.cameraReady,
    required this.tracked,
    required this.loaded,
    required this.targetName,
  });

  final bool cameraReady; // Unity-scène klaar → poort mag open
  final bool tracked; // print gevonden
  final bool loaded; // auto is binnengereden (carLoaded)
  final String targetName;

  @override
  State<GarageScanner> createState() => _GarageScannerState();
}

class _GarageScannerState extends State<GarageScanner> with TickerProviderStateMixin {
  late final AnimationController _door = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  late final AnimationController _scan = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();
  late final AnimationController _load = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void initState() {
    super.initState();
    if (widget.cameraReady) _openDoor();
  }

  @override
  void didUpdateWidget(GarageScanner old) {
    super.didUpdateWidget(old);
    if (widget.cameraReady && !old.cameraReady) _openDoor();
    if (widget.tracked && !old.tracked && !widget.loaded) _load.forward(from: 0);
    if (widget.loaded && !old.loaded) _load.value = 1;
  }

  void _openDoor() => Future.delayed(const Duration(milliseconds: 250), () {
        if (mounted) _door.forward();
      });

  @override
  void dispose() {
    _door.dispose();
    _scan.dispose();
    _load.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(children: [
        // sfeer: vignet + lampgloed
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, -1.1),
                radius: 1.3,
                colors: [Color(0x22FFE9B0), Color(0x00000000), Color(0x99000000)],
                stops: [0, 0.55, 1],
              ),
            ),
          ),
        ),
        if (!widget.tracked && !widget.loaded) Positioned.fill(child: _scanner()),
        if (widget.tracked && !widget.loaded) Positioned.fill(child: _loading()),
        Positioned.fill(child: _rollerDoor()),
      ]),
    );
  }

  // ---- 1. rolpoort

  Widget _rollerDoor() => AnimatedBuilder(
        animation: _door,
        builder: (context, _) {
          final t = Curves.easeInOutCubic.transform(_door.value);
          if (t >= 1) return const SizedBox.shrink();
          return LayoutBuilder(builder: (context, c) {
            final h = c.maxHeight * (1 - t);
            return Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: h,
                width: c.maxWidth,
                child: CustomPaint(painter: _DoorPainter()),
              ),
            );
          });
        },
      );

  // ---- 2. scanner

  Widget _scanner() => LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth * 0.82, h = w * 0.62;
        final rect = Rect.fromCenter(center: Offset(c.maxWidth / 2, c.maxHeight * 0.45), width: w, height: h);
        return AnimatedBuilder(
          animation: _scan,
          builder: (context, _) => Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _ScannerPainter(rect, _scan.value))),
            Positioned(
              left: rect.left,
              top: rect.top - 34,
              child: const _Label('SCANNER · BAY 01'),
            ),
            Positioned(
              left: 24,
              right: 24,
              top: rect.bottom + 18,
              child: Column(children: [
                const Text('Zet je auto in de scanner',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold, shadows: [Shadow(blurRadius: 8)])),
                const SizedBox(height: 4),
                Text('Richt schuin van voren, ± 30 cm, tot de witte lijn over je auto valt (${widget.targetName})',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, shadows: [Shadow(blurRadius: 6)])),
              ]),
            ),
          ]),
        );
      });

  // ---- 3. inladen

  Widget _loading() => Align(
        alignment: const Alignment(0, 0.55),
        child: AnimatedBuilder(
          animation: _load,
          builder: (context, _) {
            final pct = (_load.value * 100).clamp(0, 100).round();
            return Container(
              width: 260,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFF11B1F))),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('AUTO GEDETECTEERD', style: TextStyle(color: Color(0xFF2ECC71), fontWeight: FontWeight.bold, letterSpacing: 1.5)),
                const SizedBox(height: 6),
                Text(pct < 100 ? 'Inladen in de garage… $pct%' : 'Welkom in de garage',
                    style: const TextStyle(color: Colors.white)),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: _load.value, minHeight: 6, color: const Color(0xFFF11B1F), backgroundColor: Colors.white12),
                ),
              ]),
            );
          },
        ),
      );
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: const Color(0xFFF11B1F), borderRadius: BorderRadius.circular(6)),
        child: Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 1.5, fontSize: 12)),
      );
}

class _ScannerPainter extends CustomPainter {
  _ScannerPainter(this.rect, this.t);
  final Rect rect;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    // buiten de scanner iets donkerder
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(18)));
    canvas.drawPath(outside, Paint()..color = const Color(0x55000000));

    // rode hoeken
    final p = Paint()
      ..color = const Color(0xFFF11B1F)
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const l = 34.0;
    for (final c in [rect.topLeft, rect.topRight, rect.bottomLeft, rect.bottomRight]) {
      final sx = c.dx == rect.left ? 1.0 : -1.0, sy = c.dy == rect.top ? 1.0 : -1.0;
      canvas.drawLine(c, c + Offset(l * sx, 0), p);
      canvas.drawLine(c, c + Offset(0, l * sy), p);
    }

    // scanlijn heen en weer
    final y = rect.top + rect.height * (0.5 - 0.5 * cos(t * 2 * pi));
    final line = Rect.fromLTWH(rect.left + 8, y - 18, rect.width - 16, 36);
    canvas.drawRect(
        line,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00F11B1F), Color(0x66F11B1F), Color(0x00F11B1F)],
          ).createShader(line));
    canvas.drawLine(Offset(line.left, y), Offset(line.right, y), Paint()..color = const Color(0xCCFF5A5F)..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_ScannerPainter old) => old.t != t || old.rect != rect;
}

/// Metalen rolpoort met lamellen, rode band en StreetForge onderaan.
class _DoorPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF5B5F66));
    const slat = 26.0;
    for (var y = size.height; y > 0; y -= slat) {
      final r = Rect.fromLTWH(0, y - slat, size.width, slat);
      canvas.drawRect(
          r,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF7A7F87), Color(0xFF555960), Color(0xFF3E4147)],
            ).createShader(r));
    }
    // onderste balk met rode band en tekst
    final bottom = Rect.fromLTWH(0, size.height - 70, size.width, 70);
    canvas.drawRect(bottom, Paint()..color = const Color(0xFF2A2C30));
    canvas.drawRect(Rect.fromLTWH(0, size.height - 70, size.width, 10), Paint()..color = const Color(0xFFF11B1F));
    final tp = TextPainter(
      text: const TextSpan(text: 'STREETFORGE GARAGE', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 4)),
      textDirection: TextDirection.ltr,
    )..layout();
    if (size.height > 70) tp.paint(canvas, Offset((size.width - tp.width) / 2, size.height - 48));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
