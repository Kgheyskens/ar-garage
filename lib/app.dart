import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'screens/ar_garage_screen.dart';
import 'screens/ar_race_screen.dart';
import 'screens/catalog_screen.dart';
import 'screens/challenges_screen.dart';
import 'screens/community_screen.dart';
import 'screens/configuration_detail_screen.dart';
import 'screens/garage_screen.dart';
import 'screens/leaderboard_screen.dart';
import 'screens/login_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/track_select_screen.dart';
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
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/', builder: (_, _) => const GarageScreen()),
      GoRoute(path: '/catalog', builder: (_, _) => const CatalogScreen()),
      GoRoute(
        path: '/tracks',
        builder: (_, s) => TrackSelectScreen(configurationId: s.uri.queryParameters['config']),
      ),
      GoRoute(path: '/community', builder: (_, _) => const CommunityScreen()),
      GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
      GoRoute(
        path: '/ar-garage/:carId',
        builder: (_, s) => ArGarageScreen(
          carId: s.pathParameters['carId']!,
          configurationId: s.uri.queryParameters['config'],
        ),
      ),
      GoRoute(path: '/config/:id', builder: (_, s) => ConfigurationDetailScreen(id: s.pathParameters['id']!)),
      GoRoute(
        path: '/race/:trackId',
        builder: (_, s) => ArRaceScreen(
          trackId: s.pathParameters['trackId']!,
          configurationId: s.uri.queryParameters['config'],
          pvpCode: s.uri.queryParameters['pvp'],
        ),
      ),
      GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
      GoRoute(path: '/challenges', builder: (_, _) => const ChallengesScreen()),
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
      title: 'StreetForge',
      debugShowCheckedModeBanner: false,
      // Huisstijl uit het StreetForge-logo: rood #F11B1F op bijna-zwart.
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFF11B1F),
          brightness: Brightness.dark,
          primary: const Color(0xFFF11B1F),
          onPrimary: Colors.white,
          surface: const Color(0xFF121212),
        ),
        scaffoldBackgroundColor: const Color(0xFF0A0A0A),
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
