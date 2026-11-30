import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'models/models.dart';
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
import 'theme/app_icon.dart';
import 'theme/music.dart';
import 'theme/season.dart';

class ArGarageApp extends StatefulWidget {
  const ArGarageApp({super.key});

  @override
  State<ArGarageApp> createState() => _ArGarageAppState();
}

class _ArGarageAppState extends State<ArGarageApp> with WidgetsBindingObserver {
  late final _authRefresh = _StreamListenable(Services.auth.authStateChanges());
  StreamSubscription<dynamic>? _authSub;
  StreamSubscription<ControlSettings>? _settingsSub;
  ControlSettings _settings = const ControlSettings();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    LobbyMusic.instance.init();
    // thema volgen uit de instellingen van de ingelogde speler (users/{uid}.settings)
    _authSub = Services.auth.authStateChanges().listen((user) {
      _settingsSub?.cancel();
      _settingsSub = user == null
          ? null
          : Services.settings.watch(user.uid).listen((s) {
              _settings = s;
              _applySeason();
            }, onError: (_) {});
    });
  }

  void _applySeason() {
    applySeasonSettings(theme: _settings.theme, car: _settings.themeCar, icon: _settings.themeIcon, decor: _settings.themeDecor);
    LobbyMusic.instance.configure(enabled: _settings.music, volume: _settings.musicVolume);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // terug in de app: datum opnieuw bekijken (kerst kan intussen begonnen zijn)
    if (state == AppLifecycleState.resumed) _applySeason();
    // muziek enkel als de app echt in beeld is
    LobbyMusic.instance.setBackground(state != AppLifecycleState.resumed);
    // app naar de achtergrond: nu kan het icoon veilig wisselen
    if (state == AppLifecycleState.paused) AppIcon.sync(seasonNotifier.value);
  }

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
    WidgetsBinding.instance.removeObserver(this);
    _authSub?.cancel();
    _settingsSub?.cancel();
    _authRefresh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // kleuren volgen het seizoensthema (kerst, halloween, pasen; anders de StreetForge-huisstijl)
    return ValueListenableBuilder<SeasonState>(
      valueListenable: seasonNotifier,
      builder: (_, season, _) => MaterialApp.router(
        title: 'StreetForge',
        debugShowCheckedModeBanner: false,
        // Huisstijl uit het StreetForge-logo: rood #F11B1F op bijna-zwart (zie theme/season.dart).
        theme: themeFor(season.season),
        routerConfig: _router,
      ),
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
