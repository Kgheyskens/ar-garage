import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../logic/totals.dart';
import '../models/models.dart';
import '../services.dart';
import '../theme/season.dart';
import '../widgets/btn_text.dart';

/// Uitdagingen: met een bepaalde auto een circuit rijden onder een doeltijd. Beloning één keer.
/// Voltooien gebeurt automatisch na de finish in ArRaceScreen.
/// Seizoensuitdagingen (kerst, halloween, pasen) zijn enkel speelbaar tijdens dat thema en geven
/// limited-edition laks en onderdelen (sommige met SUPERboost: stats boven 100).
class ChallengesScreen extends StatefulWidget {
  const ChallengesScreen({super.key});

  @override
  State<ChallengesScreen> createState() => _ChallengesScreenState();
}

class _ChallengesScreenState extends State<ChallengesScreen> {
  Wallet _wallet = const Wallet();
  StreamSubscription<Wallet>? _walletSub;
  Map<String, CarModel> _cars = {};
  Map<String, Track> _tracks = {};
  Map<String, String> _partNames = {}, _colorNames = {};
  Set<String> _superParts = {};

  @override
  void initState() {
    super.initState();
    final uid = Services.auth.currentUser!.uid;
    _walletSub = Services.wallet.watch(uid).listen((w) {
      if (mounted) setState(() => _wallet = w);
    });
    Services.catalog.carModels().first.then((cs) {
      if (mounted) setState(() => _cars = {for (final c in cs) c.id: c});
    });
    Services.catalog.tracks().first.then((ts) {
      if (mounted) setState(() => _tracks = {for (final t in ts) t.id: t});
    });
    // namen van de limited-edition beloningen
    Services.catalog.allParts().then((ps) {
      if (mounted) {
        setState(() {
          _partNames = {for (final p in ps) p.id: p.name};
          _superParts = {for (final p in ps.where((p) => p.superBoost)) p.id};
        });
      }
    });
    Services.catalog.colors().then((cs) {
      if (mounted) setState(() => _colorNames = {for (final c in cs) c.id: c.name});
    });
  }

  @override
  void dispose() {
    _walletSub?.cancel();
    super.dispose();
  }

  /// Een build van de juiste auto kiezen en racen.
  Future<void> _race(Challenge c) async {
    final car = _cars[c.carId];
    if (car != null && !_wallet.ownsCar(car)) {
      _snack('Koop eerst de ${car.displayName} vrij in de catalogus.');
      return;
    }
    final builds = (await Services.configurations.mine(Services.auth.currentUser!.uid).first)
        .where((b) => b.carModelId == c.carId)
        .toList();
    if (!mounted) return;
    if (builds.isEmpty) {
      _snack('Maak eerst een build met de ${car?.displayName ?? c.carId} in de garage.');
      return;
    }
    final id = builds.length == 1
        ? builds.first.id
        : await showModalBottomSheet<String>(
            context: context,
            showDragHandle: true,
            builder: (ctx) => ListView(shrinkWrap: true, children: [
              const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text('Met welke build?')),
              for (final b in builds)
                ListTile(
                  title: Text(b.name.isEmpty ? 'Naamloze build' : b.name),
                  subtitle: Text('Grip ${b.stats.grip.round()} · Snelheid ${b.stats.topSpeed.round()} · Acc ${b.stats.acceleration.round()}'),
                  onTap: () => Navigator.pop(ctx, b.id),
                ),
              const SizedBox(height: 16),
            ]),
          );
    if (id != null && mounted) context.push('/race/${c.trackId}?config=$id');
  }

  void _snack(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Uitdagingen')),
      body: StreamBuilder<List<Challenge>>(
        stream: Services.catalog.challenges(),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final all = snap.data!;
          final season = currentSeason;
          final normal = all.where((c) => !c.seasonal).toList();
          final active = all.where((c) => c.season == season.name).toList();
          final later = all.where((c) => c.seasonal && c.season != season.name).toList();
          final done = all.where((c) => _wallet.challenges.contains(c.id)).length;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('$done / ${all.length} voltooid', style: Theme.of(context).textTheme.titleMedium),
              if (active.isNotEmpty) ...[
                const SizedBox(height: 12),
                _header('${season.emoji} ${season.label}-uitdagingen · limited edition',
                    'Alleen nu te winnen: speciale laks en onderdelen. ⚡ = SUPERboost, stats boven 100.'),
                for (final c in active) _tile(c, _wallet.challenges.contains(c.id)),
              ],
              const SizedBox(height: 12),
              _header('Uitdagingen', null),
              for (final c in normal) _tile(c, _wallet.challenges.contains(c.id)),
              if (later.isNotEmpty) ...[
                const SizedBox(height: 12),
                _header('Komt later terug', 'Seizoensuitdagingen van een ander seizoen.'),
                for (final c in later) _tile(c, _wallet.challenges.contains(c.id), locked: true),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _header(String title, String? sub) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          if (sub != null) Text(sub, style: Theme.of(context).textTheme.bodySmall),
        ]),
      );

  /// "⚡ Zuurstok-vleugel, Kerstrood glitter"
  String _rewards(Challenge c) => [
        for (final p in c.rewardParts) '${_superParts.contains(p) ? '⚡' : '★'} ${_partNames[p] ?? p}',
        for (final col in c.rewardColors) '🎨 ${_colorNames[col] ?? col}',
      ].join(', ');

  Widget _tile(Challenge c, bool done, {bool locked = false}) {
    final car = _cars[c.carId];
    final track = _tracks[c.trackId];
    final period = Season.values.where((s) => s.name == c.season).firstOrNull?.period;
    return Opacity(
      opacity: locked && !done ? 0.5 : 1,
      child: Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          SizedBox(
            width: 86,
            height: 56,
            child: Image.asset(carImage(c.carId),
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => Image.asset('assets/cars/${c.carId}.png',
                    fit: BoxFit.contain, errorBuilder: (_, _, _) => const Icon(Icons.directions_car_filled, size: 40))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.title, style: Theme.of(context).textTheme.titleMedium),
              Text('${car?.displayName ?? c.carId} · ${track?.name ?? c.trackId} · ${c.laps} rondes'),
              Text('Doel: onder ${formatLap(c.targetMs)}  ·  + ${formatPrice(c.reward.toDouble())}',
                  style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
              if (c.seasonal)
                Text(_rewards(c), style: const TextStyle(color: Color(0xFFFFC300), fontWeight: FontWeight.w600)),
              if (locked && period != null) Text('Speelbaar: $period', style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
          done
              ? const Icon(Icons.check_circle, color: Color(0xFF2ECC71), size: 32)
              : locked
                  ? const Icon(Icons.lock_clock, size: 28)
                  : FilledButton.tonal(onPressed: () => _race(c), child: const BtnText('Racen')),
        ]),
      ),
    ));
  }
}
