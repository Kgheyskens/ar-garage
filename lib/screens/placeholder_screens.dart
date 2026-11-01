import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../services.dart';
import '../widgets/app_scaffold.dart';

// Schermen die in fase 2+ worden uitgewerkt. Elk heeft al zijn route,
// zodat de navigatie klopt en het werk netjes kan worden verdeeld.

class _Todo extends StatelessWidget {
  const _Todo(this.what);
  final String what;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('TODO\n$what', textAlign: TextAlign.center),
        ),
      );
}

class ConfigurationDetailScreen extends StatelessWidget {
  const ConfigurationDetailScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Build')),
        body: _Todo('Detail van build $id:\nmodel, onderdelen, prijs, stats\n'
            'knoppen: openen in AR, racen, favoriet, delen, verwijderen'),
      );
}

class TrackSelectScreen extends StatelessWidget {
  const TrackSelectScreen({super.key});

  @override
  Widget build(BuildContext context) => const AppScaffold(
        index: 2,
        title: 'Kies een circuit',
        body: _Todo('Lijst met Services.catalog.tracks()\n+ je beste tijd per circuit\n→ /race/:trackId'),
      );
}

class ArRaceScreen extends StatelessWidget {
  const ArRaceScreen({super.key, required this.trackId});
  final String trackId;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('AR Race')),
        body: _Todo('Fase 4 (Kay): loadScene Race, build kiezen,\nImage Target $trackId, joystick → steer,\nlapCompleted → Services.race.addLapTime'),
      );
}

class LeaderboardScreen extends StatelessWidget {
  const LeaderboardScreen({super.key, required this.trackId});
  final String trackId;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Leaderboard')),
        body: _Todo('Services.race.leaderboard("$trackId")'),
      );
}

class CommunityScreen extends StatelessWidget {
  const CommunityScreen({super.key});

  @override
  Widget build(BuildContext context) => const AppScaffold(
        index: 3,
        title: 'Community',
        body: _Todo('Services.configurations.public()\nliken + openen in AR'),
      );
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = Services.auth.currentUser;
    return Scaffold(
      appBar: AppBar(title: const Text('Profiel')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            leading: const Icon(Icons.person),
            title: Text(user?.displayName ?? '—'),
            subtitle: Text(user?.email ?? ''),
          ),
          ListTile(
            leading: const Icon(Icons.developer_mode),
            title: const Text('Unity-modus'),
            subtitle: Text(kMockUnity ? 'Mock (zonder Unity-export)' : 'Echte Unity'),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () async {
              await Services.auth.signOut();
              if (context.mounted) context.go('/login');
            },
            icon: const Icon(Icons.logout),
            label: const Text('Uitloggen'),
          ),
        ],
      ),
    );
  }
}
