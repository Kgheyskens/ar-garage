import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../logic/totals.dart';
import '../models/models.dart';
import '../services.dart';
import '../widgets/stat_bars.dart';
import '../widgets/btn_text.dart';

/// Detail van één build: model, onderdelen, prijs, stats en acties.
class ConfigurationDetailScreen extends StatefulWidget {
  const ConfigurationDetailScreen({super.key, required this.id});

  final String id;

  @override
  State<ConfigurationDetailScreen> createState() => _ConfigurationDetailScreenState();
}

class _ConfigurationDetailScreenState extends State<ConfigurationDetailScreen> {
  StreamSubscription<Configuration?>? _sub;
  Configuration? _config;
  bool _loaded = false;

  CarModel? _car;
  Map<String, Part> _partsByKey = {};
  Map<String, CarColor> _colorsById = {};

  @override
  void initState() {
    super.initState();
    _sub = Services.configurations.watch(widget.id).listen((c) async {
      final first = !_loaded;
      setState(() {
        _config = c;
        _loaded = true;
      });
      if (first && c != null) await _loadCatalog(c.carModelId);
    });
  }

  Future<void> _loadCatalog(String carId) async {
    final car = await Services.catalog.carModel(carId);
    final parts = await Services.catalog.partsFor(carId);
    final colors = await Services.catalog.colors();
    if (!mounted) return;
    setState(() {
      _car = car;
      _partsByKey = {for (final p in parts) p.assetKey: p};
      _colorsById = {for (final c in colors) c.id: c};
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _delete(Configuration c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Build verwijderen?'),
        content: Text('"${c.name}" wordt definitief verwijderd.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const BtnText('Annuleren')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const BtnText('Verwijderen')),
        ],
      ),
    );
    if (ok != true) return;
    await Services.configurations.delete(c.id!);
    if (mounted) context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final c = _config;
    if (!_loaded) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (c == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('Deze build bestaat niet meer.')));
    }

    final uid = Services.auth.currentUser!.uid;
    final isOwner = c.userId == uid;
    final liked = c.likedBy.contains(uid);
    final color = _colorsById[c.colorId];
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(c.name.isEmpty ? 'Build' : c.name),
        actions: [
          if (isOwner)
            IconButton(
              tooltip: c.isFavorite ? 'Geen favoriet meer' : 'Favoriet',
              icon: Icon(c.isFavorite ? Icons.star : Icons.star_border),
              onPressed: () => Services.configurations.setFavorite(c.id!, !c.isFavorite),
            ),
          if (isOwner)
            IconButton(
              tooltip: 'Verwijderen',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(c),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(_car?.displayName ?? c.carModelId, style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(formatPrice(c.totalPrice), style: theme.textTheme.headlineMedium),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Rijeigenschappen', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                StatBars(stats: c.stats),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(children: [
              ListTile(
                leading: CircleAvatar(backgroundColor: color == null ? Colors.grey : _hex(color.hex)),
                title: const Text('Kleur'),
                subtitle: Text(color?.name ?? c.colorId),
              ),
              for (final slot in kSlots)
                ListTile(
                  leading: const Icon(Icons.build_outlined),
                  title: Text(kSlotLabels[slot] ?? slot),
                  subtitle: Text(c.parts[slot] == null
                      ? 'Standaard'
                      : '${_partsByKey[c.parts[slot]]?.name ?? c.parts[slot]!}${_colorLabel(c.partColors[slot])}'),
                ),
            ]),
          ),
          const SizedBox(height: 8),
          if (isOwner)
            Card(
              child: SwitchListTile(
                title: const Text('Delen met de community'),
                subtitle: Text(c.isPublic ? '${c.likes} likes' : 'Alleen jij ziet deze build'),
                value: c.isPublic,
                onChanged: (v) => Services.configurations.setPublic(c.id!, v),
              ),
            ),
          if (!isOwner)
            Card(
              child: ListTile(
                leading: Icon(liked ? Icons.favorite : Icons.favorite_border),
                title: Text('${c.likes} likes'),
                trailing: TextButton(
                  onPressed: () =>
                      liked ? Services.configurations.unlike(c.id!, uid) : Services.configurations.like(c.id!, uid),
                  child: BtnText(liked ? 'Unlike' : 'Like'),
                ),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => context.push('/ar-garage/${c.carModelId}?config=${c.id}'),
            icon: const Icon(Icons.garage_outlined),
            label: BtnText(isOwner ? 'Ga naar de garage' : 'Bekijken in de garage'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => context.push('/tracks?config=${c.id}'),
            icon: const Icon(Icons.flag_outlined),
            label: const BtnText('Racen met deze build'),
          ),
        ],
      ),
    );
  }

  Color _hex(String hex) => Color(int.parse(hex.replaceFirst('#', ''), radix: 16) | 0xFF000000);

  /// " · rood" / " · lakkleur" voor een gekozen onderdeelkleur.
  String _colorLabel(String? value) {
    if (value == null) return '';
    if (value == kPartColorPaint) return ' · lakkleur';
    final (hex, finish) = splitPartColor(value);
    final name = kPartPalette.where((e) => e.$2 == hex).map((e) => e.$1).firstOrNull ?? hex;
    final f = kPartFinishes.where((e) => e.$1 == finish && finish != null).map((e) => ' ${e.$2.toLowerCase()}').firstOrNull ?? '';
    return ' · ${name.toLowerCase()}$f';
  }
}
