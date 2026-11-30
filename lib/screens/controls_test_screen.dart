import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';
import '../widgets/race_controls.dart';

/// Besturing uitproberen op volledig scherm, liggend zoals in de race.
/// Bovenaan zie je live hoeveel je stuurt en gas geeft of remt.
class ControlsTestScreen extends StatefulWidget {
  const ControlsTestScreen({super.key, required this.settings});

  final ControlSettings settings;

  @override
  State<ControlsTestScreen> createState() => _ControlsTestScreenState();
}

class _ControlsTestScreenState extends State<ControlsTestScreen> {
  double _x = 0, _y = 0;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    // terug naar staand, zoals de rest van de app (zie main.dart)
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final landscape = MediaQuery.of(context).orientation == Orientation.landscape;
    return Scaffold(
      backgroundColor: const Color(0xFF1E2A22),
      body: Stack(children: [
        // een stukje "asfalt" met middenstreep, zodat het een beetje op de race lijkt
        const Positioned.fill(child: CustomPaint(painter: _RoadPainter())),
        // de besturing pas tonen als het scherm gedraaid is (anders staat alles even verkeerd)
        if (landscape)
          Positioned.fill(
            child: RaceControls(
              settings: widget.settings,
              onInput: (x, y) {
                if (!mounted) return;
                setState(() {
                  _x = x;
                  _y = y;
                });
              },
            ),
          ),
        Positioned(
          top: 12,
          left: 12,
          child: IconButton.filledTonal(
            tooltip: 'Terug',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ),
        Positioned(
          top: 14,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.swap_horiz, size: 18),
                  const SizedBox(width: 6),
                  SizedBox(width: 92, child: Text('Stuur ${(_x * 100).round()} %')),
                  const SizedBox(width: 12),
                  Icon(_y < 0 ? Icons.do_not_disturb_on_outlined : Icons.speed, size: 18,
                      color: _y > 0 ? scheme.primary : _y < 0 ? Colors.orangeAccent : null),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 84,
                    child: Text(_y > 0 ? 'Gas ${(_y * 100).round()} %' : _y < 0 ? 'Rem ${(-_y * 100).round()} %' : 'Los'),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _RoadPainter extends CustomPainter {
  const _RoadPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final road = Rect.fromLTWH(w * 0.22, 0, w * 0.56, h);
    canvas.drawRect(road, Paint()..color = const Color(0xFF2C2F33));
    final edge = Paint()..color = Colors.white24..strokeWidth = 3;
    canvas.drawLine(road.topLeft, road.bottomLeft, edge);
    canvas.drawLine(road.topRight, road.bottomRight, edge);
    final dash = Paint()..color = Colors.white38..strokeWidth = 4;
    for (var y = 0.0; y < h; y += 46) {
      canvas.drawLine(Offset(w / 2, y), Offset(w / 2, y + 22), dash);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
