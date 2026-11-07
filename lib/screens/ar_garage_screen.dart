import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../logic/totals.dart';
import '../models/models.dart';
import '../services.dart';
import '../unity/ar_view.dart';
import '../unity/scene_loader.dart';
import '../unity/unity_bridge.dart';
import '../unity/unity_message.dart';

/// AR Garage: Unity-view met een Flutter-overlay om de auto aan te passen.
/// Flutter houdt de keuzes bij en stuurt ze naar Unity (zie CONTRACT.md).
class ArGarageScreen extends StatefulWidget {
  const ArGarageScreen({super.key, required this.carId, this.configurationId});

  final String carId;
  final String? configurationId;

  @override
  State<ArGarageScreen> createState() => _ArGarageScreenState();
}

class _ArGarageScreenState extends State<ArGarageScreen> {
  late final UnityBridge _bridge = Services.createUnityBridge();
  late final SceneLoader _scene = SceneLoader(_bridge, 'Garage', onReady: _sceneReady);
  StreamSubscription<UnityMessage>? _sub;

  CarModel? _car;
  List<Part> _parts = [];
  List<CarColor> _colors = [];
  Configuration? _existing;

  CarColor? _color;
  final Map<String, Part> _selected = {}; // slot → onderdeel
  String _activeSlot = 'color';
  bool _tracked = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _sub = _bridge.messages.listen(_onUnity);
    _load();
  }

  Future<void> _load() async {
    final car = await Services.catalog.carModel(widget.carId);
    final parts = await Services.catalog.partsFor(widget.carId);
    final colors = await Services.catalog.colors();
    final existing = widget.configurationId == null ? null : await Services.configurations.get(widget.configurationId!);
    if (!mounted || car == null) return;

    setState(() {
      _car = car;
      _parts = parts;
      _colors = colors;
      _existing = existing;
      _color = colors.where((c) => c.id == existing?.colorId).firstOrNull ?? colors.firstOrNull;
      if (existing != null) {
        for (final e in existing.parts.entries) {
          final p = parts.where((p) => p.assetKey == e.value).firstOrNull;
          if (p != null) _selected[e.key] = p;
        }
      }
    });

    // De build pas sturen als Unity de Garage-scène geladen heeft (zie _sceneReady).
    _scene.start();
  }

  void _sceneReady() {
    if (!mounted) return;
    setState(() {});
    if (_car != null) _bridge.send(UnityMessage(MsgType.loadConfiguration, _configPayload()));
  }

  Map<String, dynamic> _configPayload() => {
        'carAssetKey': _car!.assetKey,
        'colorHex': _color?.hex,
        'parts': {for (final e in _selected.entries) e.key: e.value.assetKey},
      };

  void _onUnity(UnityMessage m) {
    switch (m.type) {
      case MsgType.sceneReady:
        _scene.handle(m);
      case MsgType.targetFound:
        if (m.payload['kind'] == 'car') setState(() => _tracked = true);
      case MsgType.targetLost:
        if (m.payload['kind'] == 'car') setState(() => _tracked = false);
      case MsgType.partTapped:
        setState(() => _activeSlot = m.payload['slot'] as String);
      // configurationState: Unity bevestigt wat er gemonteerd is. Flutter is
      // eigenaar van de keuzes, dus hier is (voorlopig) niets te doen.
    }
  }

  void _pickColor(CarColor c) {
    setState(() => _color = c);
    _bridge.send(UnityMessage(MsgType.applyColor, {'hex': c.hex}));
  }

  void _pickPart(String slot, Part? p) {
    setState(() {
      if (p == null) {
        _selected.remove(slot);
      } else {
        _selected[slot] = p;
      }
    });
    _bridge.send(UnityMessage(MsgType.applyPart, {'slot': slot, 'assetKey': p?.assetKey}));
  }

  Future<void> _save() async {
    final name = await _askName();
    if (name == null) return;
    setState(() => _saving = true);
    final uid = Services.auth.currentUser!.uid;
    // Build van iemand anders (uit de community)? Dan bewaren we een eigen kopie.
    final own = _existing != null && _existing!.userId == uid;
    final t = computeTotals(_car!, _color, _selected.values);
    final id = await Services.configurations.save(Configuration(
      id: own ? _existing!.id : null,
      userId: uid,
      name: name,
      carModelId: _car!.id,
      colorId: _color?.id ?? '',
      parts: {for (final e in _selected.entries) e.key: e.value.assetKey},
      totalPrice: t.price,
      stats: t.stats,
      isFavorite: own && _existing!.isFavorite,
      isPublic: own && _existing!.isPublic,
    ));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Build bewaard in je garage')));
    context.pushReplacement('/config/$id');
  }

  Future<String?> _askName() {
    final ctrl = TextEditingController(text: _existing?.name ?? '${_car!.model} build');
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Build opslaan'),
        content: TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(labelText: 'Naam')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuleren')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Opslaan')),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _scene.dispose();
    _sub?.cancel();
    _bridge.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final car = _car;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.black38,
        title: Text(car?.displayName ?? 'AR Garage'),
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: ArView(bridge: _bridge, mockTargetName: car?.modelTargetName ?? 'MT_car_porsche', loading: !_scene.ready),
          ),
          if (car != null && !_tracked)
            Align(
              alignment: const Alignment(0, 0.4),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Richt je camera op het autootje (${car.modelTargetName})'),
                ),
              ),
            ),
          if (car != null && _tracked) Align(alignment: Alignment.bottomCenter, child: _panel(car)),
        ],
      ),
    );
  }

  Widget _panel(CarModel car) {
    final t = computeTotals(car, _color, _selected.values);
    final slotsHere = kSlots.where((s) => _parts.any((p) => p.slot == s)).toList();
    return Material(
      color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.92),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Text(formatPrice(t.price), style: Theme.of(context).textTheme.titleLarge),
                const Spacer(),
                Text('Grip ${t.stats.grip.round()} · Snelheid ${t.stats.topSpeed.round()} · Acc ${t.stats.acceleration.round()}',
                    style: Theme.of(context).textTheme.bodySmall),
              ]),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  _slotChip('color', 'Kleur'),
                  for (final s in slotsHere) _slotChip(s, kSlotLabels[s] ?? s),
                ]),
              ),
              const SizedBox(height: 8),
              SizedBox(height: 56, child: _options()),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Opslaan'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _slotChip(String slot, String label) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: _activeSlot == slot,
          onSelected: (_) => setState(() => _activeSlot = slot),
        ),
      );

  Widget _options() {
    if (_activeSlot == 'color') {
      return ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final c in _colors)
            GestureDetector(
              onTap: () => _pickColor(c),
              child: Container(
                width: 48,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: _hex(c.hex),
                  shape: BoxShape.circle,
                  border: Border.all(color: _color?.id == c.id ? Colors.white : Colors.transparent, width: 3),
                ),
              ),
            ),
        ],
      );
    }
    final options = _parts.where((p) => p.slot == _activeSlot).toList();
    return ListView(
      scrollDirection: Axis.horizontal,
      children: [
        _optionChip('Standaard', _selected[_activeSlot] == null, () => _pickPart(_activeSlot, null)),
        for (final p in options)
          _optionChip('${p.name} (+${formatPrice(p.price)})', _selected[_activeSlot]?.id == p.id, () => _pickPart(_activeSlot, p)),
      ],
    );
  }

  Widget _optionChip(String label, bool selected, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Center(child: ChoiceChip(label: Text(label), selected: selected, onSelected: (_) => onTap())),
      );

  Color _hex(String hex) => Color(int.parse(hex.replaceFirst('#', ''), radix: 16) | 0xFF000000);
}
