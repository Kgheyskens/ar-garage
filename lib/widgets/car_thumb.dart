import 'package:flutter/material.dart';

import '../theme/season.dart';

/// Kleine afbeelding van een auto (in het actieve thema) op een zacht vlak. Voor lijsten.
class CarThumb extends StatelessWidget {
  const CarThumb(this.assetKey, {super.key, this.width = 84, this.height = 56});

  final String assetKey;
  final double width, height;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      width: width,
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: RadialGradient(
          center: const Alignment(0, -0.2),
          radius: 0.9,
          colors: [c.surfaceContainerHighest, c.surfaceContainerLow],
        ),
      ),
      child: Image.asset(
        carImage(assetKey),
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => Image.asset(
          'assets/cars/$assetKey.png',
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => Icon(Icons.directions_car_filled, color: c.onSurface.withValues(alpha: 0.3)),
        ),
      ),
    );
  }
}

/// Lege toestand: groot icoon, korte tekst en optioneel een knop.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.text, this.action});

  final IconData icon;
  final String title;
  final String? text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 56, color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.7)),
          const SizedBox(height: 16),
          Text(title, style: t.titleMedium, textAlign: TextAlign.center),
          if (text != null) ...[
            const SizedBox(height: 6),
            Text(text!, style: t.bodySmall, textAlign: TextAlign.center),
          ],
          if (action != null) ...[const SizedBox(height: 20), action!],
        ]),
      ),
    );
  }
}
