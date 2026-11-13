import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../logic/totals.dart';
import '../models/models.dart';
import '../services.dart';
import '../widgets/btn_text.dart';

/// Uitdagingen: met een bepaalde auto een circuit rijden onder een doeltijd. Beloning één keer.
/// Voltooien gebeurt automatisch na de finish in ArRaceScreen.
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
          final list = snap.data!;
          final done = list.where((c) => _wallet.challenges.contains(c.id)).length;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('$done / ${list.length} voltooid', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              for (final c in list) _tile(c, _wallet.challenges.contains(c.id)),
            ],
          );
        },
      ),
    );
  }

  Widget _tile(Challenge c, bool done) {
    final car = _cars[c.carId];
    final track = _tracks[c.trackId];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          SizedBox(
            width: 86,
            height: 56,
            child: Image.asset('assets/cars/${c.carId}.png',
                fit: BoxFit.contain, errorBuilder: (_, _, _) => const Icon(Icons.directions_car_filled, size: 40)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.title, style: Theme.of(context).textTheme.titleMedium),
              Text('${car?.displayName ?? c.carId} · ${track?.name ?? c.trackId} · ${c.laps} rondes'),
              Text('Doel: onder ${formatLap(c.targetMs)}  ·  + ${formatPrice(c.reward.toDouble())}',
                  style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
            ]),
          ),
          done
              ? const Icon(Icons.check_circle, color: Color(0xFF2ECC71), size: 32)
              : FilledButton.tonal(onPressed: () => _race(c), child: const BtnText('Racen')),
        ]),
      ),
    );
  }
}
