import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../data/repositories.dart' show NotEnoughCredits;
import '../logic/totals.dart';
import '../models/models.dart';
import '../services.dart';
import '../unity/ar_view.dart';
import '../unity/scene_loader.dart';
import '../widgets/garage_scanner.dart';
import '../unity/unity_bridge.dart';
import '../unity/unity_message.dart';
import '../widgets/btn_text.dart';
import '../theme/season.dart';
import '../theme/music.dart';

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
  final Map<String, String> _partColors = {}; // slot → "#RRGGBB" of "paint" (gratis)
  String? _paintFinish; // gekozen afwerking van de lak (gratis); null = die van de kleur
  String? get _finish => _paintFinish ?? _color?.finish;
  String _activeSlot = 'color';
  bool _tracked = false;
  bool _loaded = false; // auto is de garage binnengereden (carLoaded)
  bool _saving = false;
  bool _decor = true; // mini-garage rond de auto
  Wallet _wallet = const Wallet();
  StreamSubscription<Wallet>? _walletSub;

  @override
  void initState() {
    super.initState();
    LobbyMusic.instance.setInAr(true); // in AR geen lobbymuziek
    _sub = _bridge.messages.listen(_onUnity);
    final uid = Services.auth.currentUser!.uid;
    Services.wallet.ensure(uid);
    _walletSub = Services.wallet.watch(uid).listen((w) {
      if (mounted) setState(() => _wallet = w);
    });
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
        _partColors.addAll(existing.partColors);
        _paintFinish = existing.paintFinish;
      }
    });

    // De build pas sturen als Unity de Garage-scène geladen heeft (zie _sceneReady).
    _scene.start();
  }

  void _sceneReady() {
    if (!mounted) return;
    setState(() {});
    // eerst het seizoensthema (garage- en autoversiering), dan de build
    _bridge.send(UnityMessage(MsgType.setTheme, seasonNotifier.value.unityPayload));
    if (_car != null) _bridge.send(UnityMessage(MsgType.loadConfiguration, _configPayload()));
  }

  Map<String, dynamic> _configPayload() => {
        'carAssetKey': _car!.assetKey,
        'colorHex': _color?.hex,
        'colorFinish': _finish,
        'parts': {for (final e in _selected.entries) e.key: e.value.assetKey},
        'partColors': _partColors,
      };

  void _onUnity(UnityMessage m) {
    switch (m.type) {
      case MsgType.sceneReady:
        _scene.handle(m);
      case MsgType.targetFound:
        if (m.payload['kind'] == 'car') setState(() => _tracked = true);
      case MsgType.carLoaded:
        setState(() => _loaded = true);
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
    _bridge.send(UnityMessage(MsgType.applyColor, {'hex': c.hex, 'finish': _finish}));
  }

  void _pickPaintFinish(String? finish) {
    setState(() => _paintFinish = finish);
    if (_color != null) _bridge.send(UnityMessage(MsgType.applyColor, {'hex': _color!.hex, 'finish': _finish}));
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

  /// Kleur van een onderdeel (gratis). null = originele kleur van het onderdeel.
  void _pickPartColor(String slot, String? value) {
    setState(() {
      if (value == null) {
        _partColors.remove(slot);
      } else {
        _partColors[slot] = value;
      }
    });
    _bridge.send(UnityMessage(MsgType.applyPartColor, {'slot': slot, 'hex': value}));
  }

  /// Wat in deze build nog niet gekocht is.
  List<Part> get _unownedParts => _selected.values.where((p) => !_wallet.ownsPart(p)).toList();
  bool get _colorUnowned => _color != null && !_wallet.ownsColor(_color!);
  double get _toPay =>
      _unownedParts.fold<double>(0, (a, p) => a + p.price) + (_colorUnowned ? _color!.extraPrice : 0);

  /// Koopt één onderdeel of kleur meteen (knop in de garage).
  Future<void> _buy({Part? part, CarColor? color}) async {
    try {
      await Services.wallet.buy(Services.auth.currentUser!.uid,
          parts: [if (part != null) part], colors: [if (color != null) color]);
      if (mounted) _snack('Gekocht: ${part?.name ?? color?.name}');
    } on NotEnoughCredits catch (e) {
      _notEnough(e);
    }
  }

  void _notEnough(NotEnoughCredits e) => _snack(
      'Niet genoeg geld: je hebt ${formatPrice(e.available.toDouble())}, nodig ${formatPrice(e.needed.toDouble())}. Race om te verdienen!');

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _save() async {
    // een build bewaren kan enkel met een auto die je bezit (bekijken mag altijd, bv. uit de community)
    if (_car != null && !_wallet.ownsCar(_car!)) {
      _snack('Koop de ${_car!.displayName} eerst vrij in de catalogus (${formatPrice(_car!.unlockPrice.toDouble())}).');
      return;
    }
    // eerst alles kopen wat nog niet van jou is
    if (_toPay > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Nog niet alles gekocht'),
          content: Text([
            for (final p in _unownedParts) '• ${p.name}  ${formatPrice(p.price)}',
            if (_colorUnowned) '• Kleur ${_color!.name}  ${formatPrice(_color!.extraPrice)}',
            '',
            'Totaal ${formatPrice(_toPay)} · saldo ${formatPrice(_wallet.credits.toDouble())}',
          ].join('\n')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const BtnText('Annuleren')),
            FilledButton(
              onPressed: _toPay <= _wallet.credits ? () => Navigator.pop(ctx, true) : null,
              child: const BtnText('Kopen en opslaan'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      try {
        await Services.wallet.buy(Services.auth.currentUser!.uid, parts: _unownedParts, colors: [if (_colorUnowned) _color!]);
      } on NotEnoughCredits catch (e) {
        _notEnough(e);
        return;
      }
    }
    if (!mounted) return;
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
      // enkel kleuren bewaren van slots waar ook echt een onderdeel op zit
      partColors: {for (final e in _partColors.entries) if (_selected.containsKey(e.key)) e.key: e.value},
      paintFinish: _paintFinish,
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
          TextButton(onPressed: () => Navigator.pop(ctx), child: const BtnText('Annuleren')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const BtnText('Opslaan')),
        ],
      ),
    );
  }

  @override
  void dispose() {
    LobbyMusic.instance.setInAr(false);
    _scene.dispose();
    _walletSub?.cancel();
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
        actions: [
          IconButton(
            tooltip: _decor ? 'Garage verbergen' : 'Garage tonen',
            icon: Icon(_decor ? Icons.garage : Icons.garage_outlined),
            onPressed: () {
              setState(() => _decor = !_decor);
              _bridge.send(UnityMessage(MsgType.setDiorama, {'on': _decor}));
            },
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Chip(
                avatar: const Icon(Icons.account_balance_wallet_outlined, size: 18),
                label: Text(formatPrice(_wallet.credits.toDouble())),
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: ArView(bridge: _bridge, mockTargetName: car?.modelTargetName ?? 'MT_car_porsche', loading: !_scene.ready),
          ),
          if (car != null)
            Positioned.fill(
              child: GarageScanner(
                cameraReady: _scene.ready,
                tracked: _tracked,
                loaded: _loaded,
                targetName: car.modelTargetName,
              ),
            ),
          if (car != null && _tracked && _loaded) Align(alignment: Alignment.bottomCenter, child: _panel(car)),
          if (car != null && !_tracked && _loaded)
            const Align(
              alignment: Alignment(0, 0.5),
              child: Card(child: Padding(padding: EdgeInsets.all(14), child: Text('Auto kwijt — richt je camera terug op je print'))),
            ),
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
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Waarde', style: Theme.of(context).textTheme.labelSmall),
                  Text(formatPrice(t.price), style: Theme.of(context).textTheme.titleLarge),
                ]),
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
              if (_activeSlot == 'color') SizedBox(height: 40, child: _paintFinishRow()),
              if (kColorableSlots.contains(_activeSlot) && _selected[_activeSlot] != null) ...[
                const SizedBox(height: 4),
                SizedBox(height: 40, child: _partColorRow(_activeSlot)),
                SizedBox(height: 40, child: _partFinishRow(_activeSlot)),
              ],
              ..._buyBar(),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: Icon(_toPay > 0 ? Icons.shopping_cart_outlined : Icons.save_outlined),
                label: BtnText(_toPay > 0 ? 'Kopen en opslaan (${formatPrice(_toPay)})' : 'Opslaan'),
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

  /// "Kopen"-balk voor het onderdeel/de kleur die je nu bekijkt, als die nog niet van jou is.
  List<Widget> _buyBar() {
    Part? part = _activeSlot == 'color' ? null : _selected[_activeSlot];
    final color = _activeSlot == 'color' ? _color : null;
    final unowned = (part != null && !_wallet.ownsPart(part)) || (color != null && !_wallet.ownsColor(color));
    if (!unowned) return const [];
    final name = part?.name ?? color!.name;
    final price = part?.price ?? color!.extraPrice;
    final affordable = price <= _wallet.credits;
    return [
      const SizedBox(height: 8),
      Row(children: [
        const Icon(Icons.lock_outline, size: 18),
        const SizedBox(width: 6),
        Expanded(child: Text('$name · ${formatPrice(price)}', overflow: TextOverflow.ellipsis)),
        FilledButton.tonal(
          onPressed: affordable ? () => _buy(part: part, color: color) : null,
          child: BtnText(affordable ? 'Kopen' : 'Te duur'),
        ),
      ]),
    ];
  }

  Widget _options() {
    if (_activeSlot == 'color') {
      return ListView(
        scrollDirection: Axis.horizontal,
        children: [
          if (currentSeason == Season.cars)
            const Padding(
              padding: EdgeInsets.only(right: 10),
              child: Center(child: Text('Cars-thema: de auto houdt\nzijn eigen kleuren', style: TextStyle(fontSize: 11))),
            ),
          // limited-edition laks: enkel zichtbaar als je ze gewonnen hebt (seizoensuitdagingen)
          for (final c in _colors.where((c) => !c.limited || _wallet.ownsColor(c)))
            GestureDetector(
              onTap: () => _pickColor(c),
              child: Container(
                width: 48,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  // chroom/parelmoer: glanzend verloop, anders gewoon de kleur
                  color: c.finish == 'chrome' || c.finish == 'pearl' ? null : _hex(c.hex),
                  gradient: c.finish == 'chrome' || c.finish == 'pearl'
                      ? LinearGradient(colors: [_hex(c.hex), Colors.white, _hex(c.hex)])
                      : null,
                  border: Border.all(color: _color?.id == c.id ? Colors.white : Colors.white24, width: _color?.id == c.id ? 3 : 1),
                ),
                child: !_wallet.ownsColor(c)
                    ? const Icon(Icons.lock, size: 16, color: Colors.white70)
                    : c.limited
                        ? const Icon(Icons.star, size: 16, color: Color(0xFFFFC300))
                        : null,
              ),
            ),
        ],
      );
    }
    // limited-edition onderdelen: enkel als je ze gewonnen hebt; ⚡ = SUPERboost (stats boven 100)
    final options = _parts.where((p) => p.slot == _activeSlot && (!p.limited || _wallet.ownsPart(p))).toList()
      ..sort((a, b) => a.price.compareTo(b.price));
    return ListView(
      scrollDirection: Axis.horizontal,
      children: [
        _optionChip('Standaard', true, _selected[_activeSlot] == null, () => _pickPart(_activeSlot, null)),
        for (final p in options)
          _optionChip(
              p.superBoost
                  ? '⚡ ${p.name}'
                  : p.limited
                      ? '★ ${p.name}'
                      : _wallet.ownsPart(p)
                          ? p.name
                          : '${p.name} · ${formatPrice(p.price)}',
              _wallet.ownsPart(p),
              _selected[_activeSlot]?.id == p.id, () => _pickPart(_activeSlot, p)),
      ],
    );
  }

  /// Afwerking van de lak (gratis): de afwerking van de kleur zelf, of glans/metallic/mat/chroom/parel/glitter.
  Widget _paintFinishRow() => ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final (key, label) in kPartFinishes)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Center(
                child: ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  avatar: key == 'glitter' ? const Icon(Icons.auto_awesome, size: 14) : null,
                  label: Text(key == null ? 'Standaard' : label),
                  selected: _paintFinish == key,
                  onSelected: (_) => _pickPaintFinish(key),
                ),
              ),
            ),
        ],
      );

  /// Afwerking voor de gekozen onderdeelkleur (enkel bij een kleur uit het palet).
  Widget _partFinishRow(String slot) {
    final current = _partColors[slot];
    final enabled = current != null && current != kPartColorPaint;
    final (hex, finish) = enabled ? splitPartColor(current!) : ('', null);
    return ListView(
      scrollDirection: Axis.horizontal,
      children: [
        for (final (key, label) in kPartFinishes)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Center(
              child: ChoiceChip(
                visualDensity: VisualDensity.compact,
                avatar: key == 'glitter' ? const Icon(Icons.auto_awesome, size: 14) : null,
                label: Text(label),
                selected: enabled && finish == key,
                onSelected: enabled ? (_) => _pickPartColor(slot, key == null ? hex : '$hex|$key') : null,
              ),
            ),
          ),
      ],
    );
  }

  /// Gratis kleurkeuze voor het onderdeel op deze slot: origineel, lakkleur of een kleur uit het palet.
  Widget _partColorRow(String slot) {
    final current = _partColors[slot];
    // de gekozen afwerking blijft behouden als je een andere kleur kiest
    final finish = current == null || current == kPartColorPaint ? null : splitPartColor(current).$2;
    String withFinish(String hex) => finish == null ? hex : '$hex|$finish';
    final currentHex = current == null || current == kPartColorPaint ? null : splitPartColor(current).$1;
    Widget dot({required String tooltip, required bool selected, required VoidCallback onTap, Color? color, Gradient? gradient, Widget? child}) =>
        Tooltip(
          message: tooltip,
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              width: 34,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                gradient: gradient,
                border: Border.all(color: selected ? Colors.white : Colors.white24, width: selected ? 3 : 1),
              ),
              child: child,
            ),
          ),
        );
    return ListView(
      scrollDirection: Axis.horizontal,
      children: [
        const Center(child: Padding(padding: EdgeInsets.only(right: 8), child: Icon(Icons.palette_outlined, size: 20))),
        dot(
          tooltip: 'Originele kleur',
          selected: current == null,
          onTap: () => _pickPartColor(slot, null),
          gradient: const SweepGradient(colors: [Colors.black, Colors.white, Colors.black]),
          child: const Icon(Icons.restart_alt, size: 16, color: Colors.redAccent),
        ),
        dot(
          tooltip: 'Zelfde kleur als je auto',
          selected: current == kPartColorPaint,
          onTap: () => _pickPartColor(slot, kPartColorPaint),
          color: _color != null ? _hex(_color!.hex) : Colors.grey,
          child: const Icon(Icons.directions_car, size: 16, color: Colors.white),
        ),
        for (final (name, hex) in kPartPalette)
          dot(
            tooltip: name,
            selected: currentHex == hex,
            onTap: () => _pickPartColor(slot, withFinish(hex)),
            color: _hex(hex),
          ),
      ],
    );
  }

  Widget _optionChip(String label, bool owned, bool selected, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Center(
          child: ChoiceChip(
            avatar: owned ? null : const Icon(Icons.lock_outline, size: 16),
            label: Text(label),
            selected: selected,
            onSelected: (_) => onTap(),
          ),
        ),
      );

  Color _hex(String hex) => Color(int.parse(hex.replaceFirst('#', ''), radix: 16) | 0xFF000000);
}
