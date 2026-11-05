import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../logic/totals.dart';
import '../models/models.dart';
import '../services.dart';
import '../widgets/app_scaffold.dart';

/// Lijst met circuits + je beste tijd. Kies een circuit, dan een build, en race.
class TrackSelectScreen extends StatelessWidget {
  const TrackSelectScreen({super.key, this.configurationId});

  /// Al gekozen build (bv. vanuit het detailscherm). Null = vragen bij het kiezen.
  final String? configurationId;

  Future<void> _start(BuildContext context, Track track) async {
    var configId = configurationId;
    configId ??= await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (_) => const _BuildPicker(),
    );
    if (configId == null || !context.mounted) return;
    context.push('/race/${track.id}?config=$configId');
  }

  @override
  Widget build(BuildContext context) {
    final uid = Services.auth.currentUser!.uid;
    return AppScaffold(
      index: 2,
      title: 'Kies een circuit',
      body: StreamBuilder<Map<String, int>>(
        stream: Services.race.myBestLaps(uid),
        builder: (context, bestSnap) {
          final best = bestSnap.data ?? const <String, int>{};
          return StreamBuilder<List<Track>>(
            stream: Services.catalog.tracks(),
            builder: (context, snap) {
              if (snap.hasError) return Center(child: Text('Fout: ${snap.error}'));
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final tracks = snap.data!;
              if (tracks.isEmpty) return const Center(child: Text('Geen circuits gevonden.'));
              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: tracks.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final t = tracks[i];
                  final myBest = best[t.id];
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(t.name, style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text([
                          if (t.country.isNotEmpty) t.country,
                          if (t.realLengthKm > 0) '${t.realLengthKm.toStringAsFixed(3).replaceAll('.', ',')} km',
                          '${t.laps} rondes',
                          t.difficulty,
                        ].join(' · ')),
                        Text(myBest == null ? 'Nog geen tijd gereden' : 'Jouw beste ronde: ${formatLap(myBest)}'),
                        const SizedBox(height: 12),
                        Row(children: [
                          FilledButton.icon(
                            onPressed: () => _start(context, t),
                            icon: const Icon(Icons.flag),
                            label: const Text('Racen'),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: () => context.push('/leaderboard/${t.id}'),
                            icon: const Icon(Icons.leaderboard_outlined),
                            label: const Text('Leaderboard'),
                          ),
                        ]),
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

/// Bottom sheet: kies een van je eigen builds om mee te racen.
class _BuildPicker extends StatelessWidget {
  const _BuildPicker();

  @override
  Widget build(BuildContext context) {
    final uid = Services.auth.currentUser!.uid;
    return StreamBuilder<List<Configuration>>(
      stream: Services.configurations.mine(uid),
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox(height: 160, child: Center(child: CircularProgressIndicator()));
        final items = snap.data!;
        if (items.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Text('Je hebt nog geen builds. Maak er eerst een in de catalogus.'),
          );
        }
        return ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Met welke build race je?'),
            ),
            for (final c in items)
              ListTile(
                leading: Icon(c.isFavorite ? Icons.star : Icons.directions_car),
                title: Text(c.name.isEmpty ? 'Naamloze build' : c.name),
                subtitle: Text('Grip ${c.stats.grip.round()} · Snelheid ${c.stats.topSpeed.round()} · Acc ${c.stats.acceleration.round()}'),
                onTap: () => Navigator.pop(context, c.id),
              ),
            const SizedBox(height: 16),
          ],
        );
      },
    );
  }
}
