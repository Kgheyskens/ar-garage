import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/season.dart';
import 'season_chrome.dart';
import 'season_overlay.dart';

/// Gedeelde scaffold met de hoofdnavigatie, aangekleed volgens het thema:
/// titelbalk, slinger eronder, strook boven de navigatie en een animatie over de inhoud.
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
        final themed = s != Season.none;
        return Scaffold(
          appBar: AppBar(
            title: Text(themed ? '$title ${s.emoji}' : title),
            foregroundColor: themed ? seasonAppBarForeground(s) : null,
            flexibleSpace: themed ? SeasonAppBarBackground(season: s) : null,
            // vaste hoogte: AppBar.bottom krijgt geen begrensde hoogte mee
            bottom: themed
                ? PreferredSize(
                    preferredSize: const Size.fromHeight(26),
                    child: SizedBox(height: 26, width: double.infinity, child: SeasonGarland(key: ValueKey('g$s'), season: s)),
                  )
                : null,
            actions: [...actions, IconButton(icon: const Icon(Icons.person_outline), onPressed: () => context.push('/profile'))],
          ),
          // animatie (sneeuw, vleermuizen, bloesem, ...) bovenop de inhoud, zonder aanrakingen te blokkeren
          body: Stack(children: [Positioned.fill(child: body), const Positioned.fill(child: SeasonOverlay())]),
          floatingActionButton: fab,
          bottomNavigationBar: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (themed) IgnorePointer(child: SizedBox(height: 36, width: double.infinity, child: SeasonGround(key: ValueKey('b$s'), season: s))),
              NavigationBar(
                selectedIndex: index,
                onDestinationSelected: (i) => context.go(_routes[i]),
                destinations: const [
                  NavigationDestination(icon: Icon(Icons.garage_outlined), label: 'Garage'),
                  NavigationDestination(icon: Icon(Icons.directions_car_outlined), label: 'Catalogus'),
                  NavigationDestination(icon: Icon(Icons.flag_outlined), label: 'Race'),
                  NavigationDestination(icon: Icon(Icons.people_outline), label: 'Community'),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
