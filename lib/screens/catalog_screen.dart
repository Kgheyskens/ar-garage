import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../data/repositories.dart' show NotEnoughCredits;
import '../logic/totals.dart';
import '../models/models.dart';
import '../services.dart';
import '../theme/season.dart';
import '../widgets/app_scaffold.dart';
import '../widgets/stat_bars.dart';
import '../widgets/btn_text.dart';

/// Catalogus als carrousel: swipe tussen de auto's, de naam staat eronder.
/// Je scant altijd dezelfde geprinte auto (Model Target van de Porsche); het model dat je hier
/// kiest, zet Unity op die print (GarageController valt terug op het eerste target).
class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final _pages = PageController(viewportFraction: 0.82);
  double _page = 0;
  Wallet _wallet = const Wallet();
  StreamSubscription<Wallet>? _walletSub;
  bool _buying = false;

  @override
  void initState() {
    super.initState();
    _pages.addListener(() => setState(() => _page = _pages.page ?? 0));
    final uid = Services.auth.currentUser!.uid;
    Services.wallet.ensure(uid);
    _walletSub = Services.wallet.watch(uid).listen((w) {
      if (mounted) setState(() => _wallet = w);
    });
  }

  @override
  void dispose() {
    _walletSub?.cancel();
    _pages.dispose();
    super.dispose();
  }

  Future<void> _unlock(CarModel car) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${car.displayName} vrijkopen?'),
        content: Text('Prijs ${formatPrice(car.unlockPrice.toDouble())} · saldo ${formatPrice(_wallet.credits.toDouble())}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const BtnText('Annuleren')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const BtnText('Vrijkopen')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _buying = true);
    try {
      await Services.wallet.buyCar(Services.auth.currentUser!.uid, car);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('🔓 ${car.displayName} staat in je garage!')));
    } on NotEnoughCredits catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Nog ${formatPrice((e.needed - e.available).toDouble())} te kort. Race om te verdienen!')));
      }
    } finally {
      if (mounted) setState(() => _buying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      index: 1,
      title: 'Catalogus',
      actions: [
        Center(
          child: Chip(
            visualDensity: VisualDensity.compact,
            avatar: const Icon(Icons.account_balance_wallet_outlined, size: 16),
            label: Text(formatPrice(_wallet.credits.toDouble())),
          ),
        ),
      ],
      body: StreamBuilder<List<CarModel>>(
        stream: Services.catalog.carModels(),
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Fout: ${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final cars = snap.data!;
          if (cars.isEmpty) return const Center(child: Text('Geen auto\'s gevonden. Is de seed-data geladen?'));
          final current = cars[_page.round().clamp(0, cars.length - 1)];
          return Column(children: [
            const SizedBox(height: 12),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                itemCount: cars.length,
                itemBuilder: (context, i) {
                  // kaart in het midden groot, de buren iets kleiner en vager
                  final d = (_page - i).abs().clamp(0.0, 1.0);
                  return Transform.scale(
                    scale: 1 - 0.12 * d,
                    child: Opacity(opacity: 1 - 0.45 * d, child: _CarCard(car: cars[i], owned: _wallet.ownsCar(cars[i]))),
                  );
                },
              ),
            ),
            // bolletjes: waar ben je in de carrousel
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < cars.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: current == cars[i] ? 18 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: current == cars[i] ? Theme.of(context).colorScheme.primary : Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
              child: SizedBox(
                width: double.infinity,
                child: _wallet.ownsCar(current)
                    ? FilledButton.icon(
                        onPressed: () => context.push('/ar-garage/${current.id}'),
                        icon: const Icon(Icons.garage_outlined),
                        label: const BtnText('Naar de garage'),
                      )
                    : FilledButton.icon(
                        onPressed: _buying || current.unlockPrice > _wallet.credits ? null : () => _unlock(current),
                        icon: const Icon(Icons.lock_open),
                        label: BtnText(current.unlockPrice > _wallet.credits
                            ? 'Nog ${formatPrice((current.unlockPrice - _wallet.credits).toDouble())} te kort'
                            : 'Vrijkopen · ${formatPrice(current.unlockPrice.toDouble())}'),
                      ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

class _CarCard extends StatelessWidget {
  const _CarCard({required this.car, required this.owned});
  final CarModel car;
  final bool owned;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Container(
        // zachte spot achter de auto, in de tinten van het thema
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.25),
            radius: 0.85,
            colors: [Color.alphaBlend(scheme.primary.withValues(alpha: 0.08), scheme.surfaceContainerHighest), scheme.surfaceContainer],
          ),
        ),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(car.brand.toUpperCase(), style: text.labelMedium?.copyWith(letterSpacing: 2.5, color: Colors.white54)),
            const Spacer(),
            if (!owned)
              Chip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.lock_outline, size: 16),
                label: Text(formatPrice(car.unlockPrice.toDouble())),
              ),
          ]),
          const SizedBox(height: 8),
          Expanded(
            child: Center(
              // render van het model: assets/cars/<assetKey>.png (tools/models/render.py met CUTOUT=1)
              child: ColorFiltered(
                // nog niet vrijgekocht: auto donkerder
                colorFilter: owned ? const ColorFilter.mode(Colors.transparent, BlendMode.dst) : const ColorFilter.mode(Color(0x99000000), BlendMode.srcATop),
                // in het actieve thema (bv. met kerstgewei, of de skin van het Cars-thema); anders de gewone render
                child: Image.asset(
                  carImage(car.assetKey),
                  key: ValueKey(carImage(car.assetKey)),
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => Image.asset(
                    'assets/cars/${car.assetKey}.png',
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Icon(Icons.directions_car_filled, size: 120, color: Colors.white38),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // de naam onder de auto
          Text(car.displayName, style: text.headlineSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text('Vanaf ${formatPrice(car.basePrice)}', style: text.bodyMedium?.copyWith(color: Colors.white60)),
          const SizedBox(height: 14),
          StatBars(stats: car.baseStats),
        ]),
      ),
    );
  }
}
