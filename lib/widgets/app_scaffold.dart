import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/season.dart';
import 'season_chrome.dart';
import 'season_overlay.dart';

/// Gedeelde scaffold met de hoofdnavigatie, aangekleed volgens het thema.
/// Hoeveel decoratie hangt af van de instelling "Decoratie" (zie [Decor]):
/// - rustig: zachte themakleur in de titelbalk en een paar deeltjes áchter de inhoud
/// - feestelijk: ook slinger, strook boven de navigatie en deeltjes over de inhoud
/// - uit: enkel de kleuren
class AppScaffold extends StatelessWidget {
  const AppScaffold({super.key, required this.index, required this.title, required this.body, this.fab, this.actions = const []});

  final int index;
  final String title;
  final Widget body;
  final Widget? fab;
  final List<Widget> actions;

  static const _routes = ['/', '/catalog', '/tracks', '/community'];

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SeasonState>(
      valueListenable: seasonNotifier,
      builder: (context, st, _) {
        final s = st.season;
        final themed = s != Season.none && st.decor != Decor.off;
        final party = themed && st.decor == Decor.party;
        return Scaffold(
          appBar: AppBar(
            title: Text(themed ? '$title ${s.emoji}' : title),
            foregroundColor: party ? seasonAppBarForeground(s) : null,
            flexibleSpace: !themed
                ? null
                : party
                    ? SeasonAppBarBackground(season: s)
                    : const SeasonAppBarCalm(),
            // vaste hoogte: AppBar.bottom krijgt geen begrensde hoogte mee
            bottom: party
                ? PreferredSize(
                    preferredSize: const Size.fromHeight(26),
                    child: SizedBox(height: 26, width: double.infinity, child: SeasonGarland(key: ValueKey('g$s'), season: s)),
                  )
                : null,
            actions: [
              ...actions,
              IconButton(tooltip: 'Profiel', icon: const Icon(Icons.account_circle_outlined), onPressed: () => context.push('/profile')),
              const SizedBox(width: 4),
            ],
          ),
          // deeltjes (sneeuw, vleermuizen, ...): rustig = achter de inhoud, feestelijk = erover. Nooit aanraakbaar.
          body: Stack(children: [
            if (themed && !party) const Positioned.fill(child: SeasonOverlay(density: 0.35)),
            Positioned.fill(child: body),
            if (party) const Positioned.fill(child: SeasonOverlay()),
          ]),
          floatingActionButton: fab,
          bottomNavigationBar: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (party) IgnorePointer(child: SizedBox(height: 36, width: double.infinity, child: SeasonGround(key: ValueKey('b$s'), season: s))),
              NavigationBar(
                selectedIndex: index,
                onDestinationSelected: (i) => context.go(_routes[i]),
                destinations: const [
                  NavigationDestination(icon: Icon(Icons.garage_outlined), selectedIcon: Icon(Icons.garage), label: 'Garage'),
                  NavigationDestination(icon: Icon(Icons.directions_car_outlined), selectedIcon: Icon(Icons.directions_car), label: 'Catalogus'),
                  NavigationDestination(icon: Icon(Icons.flag_outlined), selectedIcon: Icon(Icons.flag), label: 'Race'),
                  NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Community'),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
