import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../logic/totals.dart';
import '../models/models.dart';
import '../services.dart';
import '../widgets/app_scaffold.dart';
import '../widgets/btn_text.dart';
import '../widgets/car_thumb.dart';

/// Home: de bewaarde builds van de gebruiker.
class GarageScreen extends StatelessWidget {
  const GarageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = Services.auth.currentUser!.uid;
    return AppScaffold(
      index: 0,
      title: 'Mijn garage',
      fab: FloatingActionButton.extended(
        onPressed: () => context.go('/catalog'),
        icon: const Icon(Icons.add),
        label: const Text('Nieuwe build'),
      ),
      body: StreamBuilder<List<Configuration>>(
        stream: Services.configurations.mine(uid),
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Fout: ${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final items = snap.data!..sort((a, b) => (b.isFavorite ? 1 : 0).compareTo(a.isFavorite ? 1 : 0));
          if (items.isEmpty) {
            return EmptyState(
              icon: Icons.garage_outlined,
              title: 'Je garage is nog leeg',
              text: 'Kies een auto in de catalogus en bouw je eerste build.',
              action: FilledButton(onPressed: () => context.go('/catalog'), child: const BtnText('Naar de catalogus')),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), // ruimte voor de knop onderaan
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, i) => _BuildTile(items[i]),
          );
        },
      ),
    );
  }
}

class _BuildTile extends StatelessWidget {
  const _BuildTile(this.c);
  final Configuration c;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/config/${c.id}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            CarThumb(c.carModelId),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text(c.name.isEmpty ? 'Naamloze build' : c.name,
                        style: t.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  if (c.isFavorite) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.star_rounded, size: 18, color: scheme.secondary),
                  ],
                ]),
                const SizedBox(height: 2),
                Text('${formatPrice(c.totalPrice)} · ${c.parts.length} onderdelen', style: t.bodySmall),
              ]),
            ),
            Icon(Icons.chevron_right, color: scheme.onSurface.withValues(alpha: 0.35)),
          ]),
        ),
      ),
    );
  }
}
