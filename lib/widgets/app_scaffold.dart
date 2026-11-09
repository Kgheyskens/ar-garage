import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Gedeelde scaffold met de hoofdnavigatie.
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
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [...actions, IconButton(icon: const Icon(Icons.person_outline), onPressed: () => context.push('/profile'))],
      ),
      body: body,
      floatingActionButton: fab,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => context.go(_routes[i]),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.garage_outlined), label: 'Garage'),
          NavigationDestination(icon: Icon(Icons.directions_car_outlined), label: 'Catalogus'),
          NavigationDestination(icon: Icon(Icons.flag_outlined), label: 'Race'),
          NavigationDestination(icon: Icon(Icons.people_outline), label: 'Community'),
        ],
      ),
    );
  }
}
