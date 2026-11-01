import 'package:flutter/material.dart';

import '../models/models.dart';

/// Toont grip, topsnelheid en acceleratie als balkjes (0–100).
class StatBars extends StatelessWidget {
  const StatBars({super.key, required this.stats});

  final Stats stats;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      _bar(context, 'Grip', stats.grip),
      _bar(context, 'Topsnelheid', stats.topSpeed),
      _bar(context, 'Acceleratie', stats.acceleration),
    ]);
  }

  Widget _bar(BuildContext context, String label, double value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          SizedBox(width: 100, child: Text(label)),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: (value / 100).clamp(0, 1), minHeight: 8),
            ),
          ),
          SizedBox(width: 36, child: Text(value.round().toString(), textAlign: TextAlign.right)),
        ]),
      );
}
