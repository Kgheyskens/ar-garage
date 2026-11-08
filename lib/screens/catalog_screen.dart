import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../logic/totals.dart';
import '../models/models.dart';
import '../services.dart';
import '../widgets/app_scaffold.dart';

class CatalogScreen extends StatelessWidget {
  const CatalogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      index: 1,
      title: 'Catalogus',
      body: StreamBuilder<List<CarModel>>(
        stream: Services.catalog.carModels(),
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Fout: ${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final cars = snap.data!;
          if (cars.isEmpty) return const Center(child: Text('Geen auto\'s gevonden. Is de seed-data geladen?'));
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: cars.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final car = cars[i];
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.directions_car_filled, size: 36),
                  title: Text(car.displayName),
                  subtitle: Text('Vanaf ${formatPrice(car.basePrice)} · scan ${car.modelTargetName}'),
                  trailing: FilledButton.tonal(
                    onPressed: () => context.push('/ar-garage/${car.id}'),
                    child: const Text('Ga naar de garage'),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
