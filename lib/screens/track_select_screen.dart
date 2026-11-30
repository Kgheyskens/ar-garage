import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../logic/totals.dart';
import '../models/models.dart';
import '../services.dart';
import '../widgets/app_scaffold.dart';
import '../widgets/btn_text.dart';

/// Lijst met circuits + je beste tijd. Kies een circuit, dan een build, en race.
class TrackSelectScreen extends StatelessWidget {
  const TrackSelectScreen({super.key, this.configurationId});

  /// Al gekozen build (bv. vanuit het detailscherm). Null = vragen bij het kiezen.
  final String? configurationId;

  Future<String?> _pickBuild(BuildContext context) async =>
      configurationId ??
      await showModalBottomSheet<String>(context: context, showDragHandle: true, builder: (_) => const _BuildPicker());

  /// De build zoals Unity hem nodig heeft om jou bij de anderen te tonen.
  Future<Map<String, dynamic>> _carOf(String configId) async {
    final c = (await Services.configurations.get(configId))!;
    final color = (await Services.catalog.colors()).where((x) => x.id == c.colorId).firstOrNull;
    return {
      'carAssetKey': c.carModelId,
      'colorHex': color?.hex,
      'colorFinish': c.paintFinish ?? color?.finish,
      'parts': c.parts,
      'partColors': c.partColors,
    };
  }

  /// PvP: nieuwe lobby op dit circuit.
  Future<void> _hostPvp(BuildContext context, Track track) async {
    final configId = await _pickBuild(context);
    if (configId == null || !context.mounted) return;
    final code = await Services.pvp.create(Services.auth.currentUser!, track.id, await _carOf(configId));
    if (context.mounted) context.push('/race/${track.id}?config=$configId&pvp=$code');
  }

  /// PvP: meedoen met de code van een vriend.
  Future<void> _joinPvp(BuildContext context) async {
    final ctrl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Meedoen met een PvP-race'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 4,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Code (4 tekens)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const BtnText('Annuleren')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim().toUpperCase()), child: const BtnText('Verder')),
        ],
      ),
    );
    if (code == null || code.length != 4 || !context.mounted) return;
    final configId = await _pickBuild(context);
    if (configId == null || !context.mounted) return;
    try {
      final race = await Services.pvp.join(Services.auth.currentUser!, code, await _carOf(configId));
      if (context.mounted) context.push('/race/${race.trackId}?config=$configId&pvp=${race.code}');
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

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
      actions: [
        IconButton(
          tooltip: 'Uitdagingen',
          onPressed: () => context.push('/challenges'),
          icon: const Icon(Icons.emoji_events_outlined),
        ),
        IconButton(
          tooltip: 'Meedoen met een PvP-code',
          onPressed: () => _joinPvp(context),
          icon: const Icon(Icons.group_add_outlined),
        ),
      ],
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
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final t = tracks[i];
                  final myBest = best[t.id];
                  final t2 = Theme.of(context).textTheme;
                  final scheme = Theme.of(context).colorScheme;
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(t.name, style: t2.titleMedium),
                              const SizedBox(height: 2),
                              Text(
                                [
                                  if (t.country.isNotEmpty) t.country,
                                  if (t.realLengthKm > 0) '${t.realLengthKm.toStringAsFixed(3).replaceAll('.', ',')} km',
                                  '${t.laps} rondes',
                                ].join(' · '),
                                style: t2.bodySmall,
                              ),
                            ]),
                          ),
                          _DifficultyChip(t.difficulty),
                        ]),
                        const SizedBox(height: 10),
                        Row(children: [
                          Icon(Icons.timer_outlined, size: 16, color: scheme.onSurface.withValues(alpha: 0.5)),
                          const SizedBox(width: 6),
                          Text(myBest == null ? 'Nog geen tijd' : 'Beste ronde ${formatLap(myBest)}',
                              style: t2.bodyMedium?.copyWith(color: myBest == null ? Colors.white54 : null)),
                          if (t.anyPoster) ...[
                            const Spacer(),
                            Text('Live · elke poster', style: t2.labelSmall?.copyWith(color: scheme.primary)),
                          ],
                        ]),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => _start(context, t),
                              icon: const Icon(Icons.flag),
                              label: const BtnText('Racen'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: 'PvP-race starten',
                            onPressed: () => _hostPvp(context, t),
                            icon: const Icon(Icons.people_outline),
                          ),
                          IconButton.filledTonal(
                            tooltip: 'Leaderboard',
                            onPressed: () => context.push('/leaderboard/${t.id}'),
                            icon: const Icon(Icons.leaderboard_outlined),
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

class _DifficultyChip extends StatelessWidget {
  const _DifficultyChip(this.difficulty);
  final String difficulty;

  @override
  Widget build(BuildContext context) {
    final color = switch (difficulty) {
      'makkelijk' => const Color(0xFF2ECC71),
      'gemiddeld' => const Color(0xFFF1C40F),
      'moeilijk' => const Color(0xFFE67E22),
      _ => const Color(0xFFE74C3C), // extreem
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(difficulty, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12)),
      ]),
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
