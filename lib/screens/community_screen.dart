import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../logic/totals.dart';
import '../models/models.dart';
import '../services.dart';
import '../widgets/app_scaffold.dart';
import '../widgets/car_thumb.dart';

/// Publiek gedeelde builds van alle gebruikers, meest gelikete eerst.
class CommunityScreen extends StatelessWidget {
  const CommunityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = Services.auth.currentUser!.uid;
    return AppScaffold(
      index: 3,
      title: 'Community',
      body: StreamBuilder<List<CarModel>>(
        stream: Services.catalog.carModels(),
        builder: (context, carsSnap) {
          final cars = {for (final c in carsSnap.data ?? const <CarModel>[]) c.id: c};
          return StreamBuilder<List<Configuration>>(
            stream: Services.configurations.public(),
            builder: (context, snap) {
              if (snap.hasError) return Center(child: Text('Fout: ${snap.error}'));
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final items = snap.data!;
              if (items.isEmpty) {
                return const EmptyState(
                  icon: Icons.people_outline,
                  title: 'Nog niemand heeft een build gedeeld',
                  text: 'Zet "Delen met de community" aan bij een van je builds.',
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final c = items[i];
                  return _CommunityTile(
                    c: c,
                    carName: cars[c.carModelId]?.displayName ?? c.carModelId,
                    mine: c.userId == uid,
                    liked: c.likedBy.contains(uid),
                    uid: uid,
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _CommunityTile extends StatelessWidget {
  const _CommunityTile({required this.c, required this.carName, required this.mine, required this.liked, required this.uid});
  final Configuration c;
  final String carName, uid;
  final bool mine, liked;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/config/${c.id}'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
          child: Row(children: [
            CarThumb(c.carModelId),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.name.isEmpty ? 'Naamloze build' : c.name, style: t.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text('$carName · ${formatPrice(c.totalPrice)}', style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (mine) Text('Jouw build', style: t.labelSmall?.copyWith(color: scheme.primary)),
              ]),
            ),
            // likes: hartje met het aantal eronder
            InkWell(
              customBorder: const CircleBorder(),
              onTap: mine
                  ? null
                  : () => liked ? Services.configurations.unlike(c.id!, uid) : Services.configurations.like(c.id!, uid),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(liked ? Icons.favorite : Icons.favorite_border,
                      color: liked ? scheme.primary : scheme.onSurface.withValues(alpha: mine ? 0.25 : 0.6)),
                  Text('${c.likes}', style: t.labelSmall),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
