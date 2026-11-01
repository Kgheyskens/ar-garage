import 'package:flutter/material.dart';

import '../logic/totals.dart';
import '../models/models.dart';
import '../services.dart';

/// Snelste ronde per speler op één circuit.
class LeaderboardScreen extends StatelessWidget {
  const LeaderboardScreen({super.key, required this.trackId});

  final String trackId;

  @override
  Widget build(BuildContext context) {
    final uid = Services.auth.currentUser!.uid;
    return Scaffold(
      appBar: AppBar(
        title: FutureBuilder<Track?>(
          future: Services.catalog.track(trackId),
          builder: (_, s) => Text(s.data?.name ?? 'Leaderboard'),
        ),
      ),
      body: StreamBuilder<List<LapTime>>(
        stream: Services.race.leaderboard(trackId),
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Fout: ${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final laps = snap.data!;
          if (laps.isEmpty) return const Center(child: Text('Nog geen rondetijden. Wees de eerste!'));
          return ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: laps.length,
            itemBuilder: (_, i) {
              final lap = laps[i];
              final me = lap.userId == uid;
              return ListTile(
                tileColor: me ? Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.4) : null,
                leading: CircleAvatar(child: Text('${i + 1}')),
                title: Text(lap.displayName.isEmpty ? 'Anonieme racer' : lap.displayName),
                subtitle: me ? const Text('Jij') : null,
                trailing: Text(formatLap(lap.lapMs), style: Theme.of(context).textTheme.titleMedium),
              );
            },
          );
        },
      ),
    );
  }
}
