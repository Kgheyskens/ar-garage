import 'package:flutter/material.dart';

import '../models/models.dart';

/// Toont grip, topsnelheid en acceleratie als balkjes (0–100). Boven 100 (SUPERboost) wordt de balk goud.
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

  static const _gold = Color(0xFFFFC300);

  Widget _bar(BuildContext context, String label, double value) {
    final boosted = value > 100;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        SizedBox(width: 96, child: Text(label, style: t.bodyMedium?.copyWith(color: Colors.white70))),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: (value / 100).clamp(0, 1),
              minHeight: 6,
              color: boosted ? _gold : null,
            ),
          ),
        ),
        SizedBox(
          width: 48,
          child: Text(
            boosted ? '⚡${value.round()}' : value.round().toString(),
            textAlign: TextAlign.right,
            style: boosted ? const TextStyle(color: _gold, fontWeight: FontWeight.bold) : const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ]),
    );
  }
}
