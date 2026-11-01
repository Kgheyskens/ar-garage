import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../logic/totals.dart';
import '../models/models.dart';
import '../services.dart';
import '../widgets/app_scaffold.dart';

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
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Nog niemand heeft een build gedeeld.\nZet "Delen met de community" aan bij een van je builds.',
                        textAlign: TextAlign.center),
                  ),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final c = items[i];
                  final mine = c.userId == uid;
                  final liked = c.likedBy.contains(uid);
                  return Card(
                    child: ListTile(
                      onTap: () => context.push('/config/${c.id}'),
                      leading: const Icon(Icons.directions_car_filled),
                      title: Text(c.name.isEmpty ? 'Naamloze build' : c.name),
                      subtitle: Text('${cars[c.carModelId]?.displayName ?? c.carModelId} · ${formatPrice(c.totalPrice)}'
                          '${mine ? ' · jouw build' : ''}'),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text('${c.likes}'),
                        IconButton(
                          icon: Icon(liked ? Icons.favorite : Icons.favorite_border),
                          onPressed: mine
                              ? null
                              : () => liked
                                  ? Services.configurations.unlike(c.id!, uid)
                                  : Services.configurations.like(c.id!, uid),
                        ),
                      ]),
                    ),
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
