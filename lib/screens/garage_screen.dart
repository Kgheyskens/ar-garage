import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../logic/totals.dart';
import '../models/models.dart';
import '../services.dart';
import '../widgets/app_scaffold.dart';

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
            return const Center(child: Text('Nog geen builds. Kies een auto in de catalogus.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final c = items[i];
              return Card(
                child: ListTile(
                  leading: Icon(c.isFavorite ? Icons.star : Icons.directions_car),
                  title: Text(c.name.isEmpty ? 'Naamloze build' : c.name),
                  subtitle: Text('${formatPrice(c.totalPrice)} · ${c.parts.length} onderdelen'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/config/${c.id}'),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
