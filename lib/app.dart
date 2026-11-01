import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'screens/ar_garage_screen.dart';
import 'screens/catalog_screen.dart';
import 'screens/garage_screen.dart';
import 'screens/login_screen.dart';
import 'screens/placeholder_screens.dart';
import 'services.dart';

class ArGarageApp extends StatefulWidget {
  const ArGarageApp({super.key});

  @override
  State<ArGarageApp> createState() => _ArGarageAppState();
}

class _ArGarageAppState extends State<ArGarageApp> {
  late final _authRefresh = _StreamListenable(Services.auth.authStateChanges());

  late final _router = GoRouter(
    initialLocation: '/',
    refreshListenable: _authRefresh,
    redirect: (context, state) {
      final loggedIn = Services.auth.currentUser != null;
      final atLogin = state.matchedLocation == '/login';
      if (!loggedIn && !atLogin) return '/login';
      if (loggedIn && atLogin) return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/', builder: (_, __) => const GarageScreen()),
      GoRoute(path: '/catalog', builder: (_, __) => const CatalogScreen()),
      GoRoute(path: '/tracks', builder: (_, __) => const TrackSelectScreen()),
      GoRoute(path: '/community', builder: (_, __) => const CommunityScreen()),
      GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen()),
      GoRoute(
        path: '/ar-garage/:carId',
        builder: (_, s) => ArGarageScreen(
          carId: s.pathParameters['carId']!,
          configurationId: s.uri.queryParameters['config'],
        ),
      ),
      GoRoute(path: '/config/:id', builder: (_, s) => ConfigurationDetailScreen(id: s.pathParameters['id']!)),
      GoRoute(path: '/race/:trackId', builder: (_, s) => ArRaceScreen(trackId: s.pathParameters['trackId']!)),
      GoRoute(path: '/leaderboard/:trackId', builder: (_, s) => LeaderboardScreen(trackId: s.pathParameters['trackId']!)),
    ],
  );

  @override
  void dispose() {
    _authRefresh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'AR Garage',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFE63946), brightness: Brightness.dark),
      ),
      routerConfig: _router,
    );
  }
}

/// Laat GoRouter opnieuw redirecten wanneer de login-status verandert.
class _StreamListenable extends ChangeNotifier {
  _StreamListenable(Stream<dynamic> stream) {
    _sub = stream.listen((_) => notifyListeners());
  }
  late final StreamSubscription<dynamic> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
