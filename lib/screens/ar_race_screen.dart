import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../logic/totals.dart';
import '../models/models.dart';
import '../services.dart';
import '../unity/ar_view.dart';
import '../unity/scene_loader.dart';
import '../unity/unity_bridge.dart';
import '../unity/unity_message.dart';
import '../widgets/race_controls.dart';
import '../widgets/btn_text.dart';
import '../theme/season.dart';
import '../theme/music.dart';

enum _Phase { loading, scanning, ready, rotate, entering, waiting, countdown, racing, finished }

/// AR Race:
/// 1. scan de poster (Image Target) → mini-circuit met jouw auto op de poster (staand, AR)
/// 2. "draai je gsm" → de app gaat liggend
/// 3. de duik: Unity bouwt het circuit op ware grootte en de camera zakt naar achter je auto
/// 4. startlichten, racen met joystick + pedalen, HUD met tijden/snelheid/minimap
/// 5. finish → rondetijden naar Firestore (lapTimes), daarna opnieuw of terug naar AR
///
/// PvP (pvpCode != null): na de duik wacht je op de grid (waiting) tot iedereen live is en de host start.
/// Tijdens de race gaan je posities via Firestore naar de anderen en komen hun auto's in jouw Unity
/// (loadOpponent / opponentSamples, zie CONTRACT.md).
class ArRaceScreen extends StatefulWidget {
  const ArRaceScreen({super.key, required this.trackId, this.configurationId, this.pvpCode});

  final String trackId;
  final String? configurationId;
  final String? pvpCode;

  @override
  State<ArRaceScreen> createState() => _ArRaceScreenState();
}

class _ArRaceScreenState extends State<ArRaceScreen> with SingleTickerProviderStateMixin {
  late final UnityBridge _bridge = Services.createUnityBridge();
  late final SceneLoader _scene = SceneLoader(_bridge, 'Race', onReady: _sceneReady);
  StreamSubscription<UnityMessage>? _sub;
  late final AnimationController _rotateAnim =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  _Phase _phase = _Phase.loading;
  String? _error;
  Track? _track;
  Configuration? _config;
  UnityMessage? _pendingConfig;

  bool _trackVisible = false;
  String? _wrongTarget; // naam van een andere poster die de camera ziet

  // live-race
  int _lights = 0;
  bool _showGo = false;
  final List<int> _laps = [];
  int? _totalMs, _bestLapMs;
  int? _prevBestMs; // je beste ronde op dit circuit vóór deze race (voor de PR-bonus)
  RaceReward? _reward;
  int _kmh = 0;
  Offset? _carUV; // positie van de auto in postercoördinaten (minimap)
  Offset? _ghostUV;
  // ghost: tegen je eigen record of tegen het circuitrecord
  GhostRun? _myGhost, _recordGhost;
  // tegenstanders: bots (computer) | record | mine (ghost) | off (alleen)
  String _ghostMode = 'bots';
  int? _racePos, _raceOf; // positie tegen de bots (telemetrie)
  int? _fps; // beelden per seconde in Unity (enkel getoond in een debug-build)
  Widget? _controlsView;
  List<Map<String, dynamic>> _standings = const []; // einduitslag tegen de bots
  GhostRun? get _ghost => switch (_ghostMode) {
        'record' => _recordGhost ?? _myGhost,
        'mine' => _myGhost,
        _ => null,
      };
  List<Offset> _trackUV = const [];
  final Stopwatch _lapWatch = Stopwatch();
  Timer? _ticker;

  bool get _live => _phase.index >= _Phase.entering.index;

  // ---- PvP
  bool get _pvp => widget.pvpCode != null;
  String get _uid => Services.auth.currentUser!.uid;
  PvpRace? _race;
  StreamSubscription<PvpRace?>? _raceSub;
  StreamSubscription? _posSub;
  int _startedRound = 0; // de laatste ronde (race) die wij gestart zijn
  final List<int> _pvpBuf = []; // je laatste ~20 samples (1 s), gaan elke 0,5 s naar Firestore
  double _myProgress = 0;
  bool _pvpDirty = false;
  Timer? _pvpTimer;
  final Map<String, String> _sentOpponents = {}; // uid → naam, al naar Unity gestuurd
  final Map<String, double> _progress = {}; // uid → voortgang in rondes (voor P1/P2)
  Map<String, Offset> _oppUV = {};
  int? _pvpRewardRound;
  List<Challenge> _challenges = [];
  ControlSettings _controls = const ControlSettings(); // Profiel ▸ Instellingen // uitdagingen voor deze auto op dit circuit
  bool get _isHost => _race?.hostUid == _uid;

  @override
  void initState() {
    super.initState();
    LobbyMusic.instance.setInAr(true); // in AR geen lobbymuziek
    _sub = _bridge.messages.listen(_onUnity);
    _load();
  }

  Future<void> _load() async {
    final track = await Services.catalog.track(widget.trackId);
    final config = widget.configurationId == null ? null : await Services.configurations.get(widget.configurationId!);
    if (!mounted) return;
    if (track == null || config == null) {
      setState(() => _error = track == null ? 'Circuit niet gevonden.' : 'Kies eerst een build om mee te racen.');
      return;
    }
    final colors = await Services.catalog.colors();
    final color = colors.where((c) => c.id == config.colorId).firstOrNull;
    final uid = Services.auth.currentUser!.uid;
    await Services.wallet.ensure(uid);
    _prevBestMs = (await Services.race.myBestLaps(uid).first)[track.id];
    // seizoensuitdagingen tellen enkel als dat thema nu actief is
    _challenges = (await Services.catalog.challengesFor(track.id, config.carModelId))
        .where((c) => !c.seasonal || c.season == currentSeason.name)
        .toList();
    _controls = await Services.settings.get(uid);
    _myGhost = await Services.ghosts.mine(uid, track.id);
    _recordGhost = await Services.ghosts.record(track.id);
    if (_pvp) {
      _ghostMode = 'off'; // in PvP geen ghost
      _raceSub = Services.pvp.watch(widget.pvpCode!).listen(_onRace);
      _posSub = Services.pvp.positions(widget.pvpCode!).listen(_onPositions);
    }
    if (!mounted) return;

    setState(() {
      _track = track;
      _config = config;
      _phase = _Phase.scanning;
    });

    // carModelId == assetKey van de auto (zie CONTRACT.md §2).
    // Pas versturen als Unity de Race-scène geladen heeft (sceneReady), anders gaat het verloren.
    _pendingConfig = UnityMessage(MsgType.loadConfiguration, {
      // poster-circuit: enkel die poster doet mee. Extra circuit: eender welke poster + layoutId
      'trackId': track.anyPoster ? null : track.id,
      'layoutId': track.layoutId,
      'carAssetKey': config.carModelId,
      'colorHex': color?.hex,
      'colorFinish': config.paintFinish ?? color?.finish,
      'parts': config.parts,
      'partColors': config.partColors,
      'stats': config.stats.toMap(),
    });
    _scene.start();
  }

  void _sceneReady() {
    if (!mounted) return;
    setState(() {});
    // seizoensthema: versiering op het circuit en je auto, andere lucht
    _bridge.send(UnityMessage(MsgType.setTheme, seasonNotifier.value.unityPayload));
    _bridge.send(const UnityMessage(MsgType.setCameraMode, {'mode': 'ar'}));
    _bridge.send(_pendingConfig!);
  }

  // ------------------------------------------------------------------ berichten van Unity

  void _onUnity(UnityMessage m) {
    final p = m.payload;
    switch (m.type) {
      case MsgType.sceneReady:
        _scene.handle(m);
      case MsgType.targetFound:
        if (p['kind'] != 'track') return;
        final name = p['name'] as String?;
        if (!_track!.matchesPoster(name)) {
          setState(() => _wrongTarget = name);
          return;
        }
        setState(() {
          _wrongTarget = null;
          _trackVisible = true;
          if (_phase == _Phase.scanning) _phase = _Phase.ready;
        });
      case MsgType.targetLost:
        if (p['kind'] != 'track') return;
        final name = p['name'] as String?;
        setState(() {
          if (name == _wrongTarget) _wrongTarget = null;
          if (_track!.matchesPoster(name)) _trackVisible = false;
        });
      case MsgType.liveReady:
        final pts = (p['points'] as List?) ?? const [];
        setState(() {
          _trackUV = [for (final q in pts) Offset((q[0] as num).toDouble(), (q[1] as num).toDouble())];
          if (!_pvp) {
            _phase = _Phase.countdown;
            _lights = 0;
          }
        });
        if (_pvp) {
          _toWaiting();
        } else {
          _sendGhost();
          _sendBots();
          _bridge.send(UnityMessage(MsgType.startRace, {'laps': _track!.laps}));
        }
      case MsgType.raceHaptic:
        final strength = (p['strength'] as num?)?.toDouble() ?? 0.5;
        if (p['kind'] == 'crash') {
          _haptic(strength > 0.45 ? HapticFeedback.heavyImpact : HapticFeedback.mediumImpact);
        } else {
          _haptic(strength > 0.5 ? HapticFeedback.lightImpact : HapticFeedback.selectionClick, minGapMs: 110);
        }
      case MsgType.raceCountdown:
        final go = p['go'] == true;
        _haptic(go ? HapticFeedback.heavyImpact : HapticFeedback.selectionClick);
        setState(() {
          _lights = (p['lights'] as num?)?.toInt() ?? 0;
          if (go) {
            _phase = _Phase.racing;
            _showGo = true;
            _lapWatch
              ..reset()
              ..start();
            // HUD (rondetijd) 10× per seconde verversen is genoeg; elke rebuild kost op een zwakke gsm
            _ticker ??= Timer.periodic(const Duration(milliseconds: 100), (_) => setState(() {}));
          }
        });
        if (go) {
          Future.delayed(const Duration(milliseconds: 900), () {
            if (mounted) setState(() => _showGo = false);
          });
        }
      case MsgType.raceTelemetry:
        _kmh = (p['kmh'] as num?)?.toInt() ?? 0;
        final u = (p['u'] as num?)?.toDouble(), v = (p['v'] as num?)?.toDouble();
        if (u != null && v != null) _carUV = Offset(u, v);
        final gu = (p['gu'] as num?)?.toDouble(), gv = (p['gv'] as num?)?.toDouble();
        _ghostUV = gu != null && gv != null ? Offset(gu, gv) : null;
        _racePos = (p['pos'] as num?)?.toInt();
        _fps = (p['fps'] as num?)?.toInt();
        _raceOf = (p['of'] as num?)?.toInt();
        _oppUV = {
          for (final o in (p['opp'] as List?) ?? const [])
            (o as List)[0] as String: Offset((o[1] as num).toDouble(), (o[2] as num).toDouble()),
        };
      case MsgType.pvpSamples:
        _pvpBuf.addAll(((p['samples'] as List?) ?? const []).map((e) => (e as num).toInt()));
        if (_pvpBuf.length > 80) _pvpBuf.removeRange(0, _pvpBuf.length - 80);
        _myProgress = (p['progress'] as num?)?.toDouble() ?? _myProgress;
        _pvpDirty = true;
      case MsgType.ghostRecorded:
        _saveGhost(p);
      case MsgType.lapCompleted:
        _haptic(HapticFeedback.mediumImpact);
        final ms = (p['ms'] as num).toInt();
        setState(() => _laps.add(ms));
        _lapWatch
          ..reset()
          ..start();
        _saveLap(ms);
      case MsgType.raceFinished:
        _lapWatch.stop();
        _haptic(HapticFeedback.heavyImpact);
        Future.delayed(const Duration(milliseconds: 180), () => _haptic(HapticFeedback.heavyImpact));
        final best = (p['bestLapMs'] as num?)?.toInt();
        final pb = best != null && (_prevBestMs == null || best < _prevBestMs!);
        // tegen de bots: einduitslag en jouw plaats (podiumbonus)
        final standings = [for (final e in (p['standings'] as List?) ?? const []) Map<String, dynamic>.from(e as Map)];
        final mine = standings.indexWhere((e) => e['you'] == true);
        final reward = RaceReward(_laps.length, pb, mine >= 0 ? mine + 1 : null);
        if (pb) _prevBestMs = best;
        setState(() {
          _standings = standings;
          _phase = _Phase.finished;
          _totalMs = (p['totalMs'] as num?)?.toInt();
          _bestLapMs = best;
          _reward = reward;
        });
        Services.wallet.reward(Services.auth.currentUser!.uid, reward.total).catchError((e) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Beloning niet bewaard: $e')));
        });
        _checkChallenges();
        if (_pvp && _totalMs != null) {
          _flushPvp();
          _pvpTimer?.cancel();
          Services.pvp.finish(widget.pvpCode!, _uid, _totalMs!);
        }
    }
  }

  /// Trillen (Instellingen ▸ Trillen). minGapMs: niet vaker dan dit (kerbs sturen veel berichten).
  DateTime _lastHaptic = DateTime.fromMillisecondsSinceEpoch(0);

  void _haptic(Future<void> Function() kind, {int minGapMs = 0}) {
    if (!_controls.haptics) return;
    final now = DateTime.now();
    if (now.difference(_lastHaptic).inMilliseconds < minGapMs) return;
    _lastHaptic = now;
    kind();
  }

  /// Uitdaging gehaald? (zelfde auto, dit circuit, totale tijd onder het doel)
  Future<void> _checkChallenges() async {
    final total = _totalMs;
    if (total == null) return;
    for (final c in _challenges) {
      if (total > c.targetMs || _laps.length < c.laps) continue;
      final fresh = await Services.wallet.completeChallenge(_uid, c);
      if (fresh) {
        _haptic(HapticFeedback.heavyImpact);
        _snack(c.seasonal
            ? '🏆 ${c.title} gehaald! + ${formatPrice(c.reward.toDouble())} en limited edition: kijk in de garage ★'
            : '🏆 Uitdaging "${c.title}" gehaald! + ${formatPrice(c.reward.toDouble())}');
      }
    }
  }

  // ------------------------------------------------------------------ PvP

  void _onRace(PvpRace? r) {
    if (!mounted) return;
    if (r == null) {
      // de host heeft de lobby gesloten
      if (_race != null) _snack('De host heeft de PvP-race gestopt.');
      setState(() => _race = null);
      return;
    }
    setState(() => _race = r);
    _syncOpponents(r);
    // host heeft gestart
    if (r.status == 'racing' && r.round > _startedRound && _phase == _Phase.waiting) {
      _startedRound = r.round;
      _beginPvpRace();
    }
    // host wil een rematch: terug naar de grid
    if (r.status == 'lobby' && _phase == _Phase.finished) _toWaiting();
    // iedereen binnen? Dan krijgt de snelste de winstbonus (één keer per race)
    if (_phase == _Phase.finished && _pvpRewardRound != _startedRound && r.players.length >= 2 && r.players.every((p) => p.finishedMs != null)) {
      _pvpRewardRound = _startedRound;
      final winner = ([...r.players]..sort((a, b) => a.finishedMs!.compareTo(b.finishedMs!))).first;
      if (winner.uid == _uid) {
        Services.wallet.reward(_uid, kPvpWinBonus);
        _snack('🏆 Je wint de PvP-race! + ${formatPrice(kPvpWinBonus.toDouble())}');
      }
    }
  }

  /// Nieuwe spelers naar Unity sturen (hun build), vertrokken spelers weghalen.
  void _syncOpponents(PvpRace r) {
    final me = r.player(_uid);
    if (me == null) return;
    final others = {for (final p in r.players) if (p.uid != _uid) p.uid: p};
    if (_sentOpponents.keys.any((uid) => !others.containsKey(uid))) {
      _bridge.send(const UnityMessage(MsgType.clearOpponents, {}));
      _sentOpponents.clear();
    }
    for (final p in others.values) {
      if (_sentOpponents.containsKey(p.uid)) continue;
      _sentOpponents[p.uid] = p.name;
      _bridge.send(UnityMessage(MsgType.loadOpponent, {'uid': p.uid, 'name': p.name, 'mySlot': me.slot, ...p.car}));
    }
  }

  void _onPositions(List<({String uid, int round, List<int> samples, double progress})> list) {
    for (final e in list) {
      if (e.uid == _uid || e.round != _startedRound) continue;
      _progress[e.uid] = e.progress;
      _bridge.send(UnityMessage(MsgType.opponentSamples, {'uid': e.uid, 'samples': e.samples}));
    }
  }

  /// Op de grid, klaar om te starten (live = true in Firestore).
  void _toWaiting() {
    setState(() {
      _phase = _Phase.waiting;
      _lights = 0;
      _laps.clear();
      _totalMs = null;
      _bestLapMs = null;
      _reward = null;
      _progress.clear();
    });
    Services.pvp.setLive(widget.pvpCode!, _uid, true);
  }

  void _beginPvpRace() {
    _pvpBuf.clear();
    _myProgress = 0;
    _pvpTimer?.cancel();
    _pvpTimer = Timer.periodic(const Duration(milliseconds: 500), (_) => _flushPvp());
    setState(() {
      _phase = _Phase.countdown;
      _lights = 0;
    });
    _bridge.send(const UnityMessage(MsgType.loadGhost, {'samples': <int>[]}));
    _bridge.send(UnityMessage(MsgType.startRace, {'laps': _track!.laps}));
  }

  void _flushPvp() {
    if (!_pvpDirty) return;
    _pvpDirty = false;
    Services.pvp.pushPositions(widget.pvpCode!, _uid, _startedRound, List.of(_pvpBuf), _myProgress);
  }

  /// Je plaats in de race (1 = eerste) op basis van de voortgang van iedereen.
  int get _position => 1 + _progress.values.where((v) => v > _myProgress).length;

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _sendGhost() {
    final g = _ghost;
    _bridge.send(UnityMessage(MsgType.loadGhost, g == null
        ? {'samples': <int>[]}
        : {
            'samples': g.samples,
            'lapLength': g.lapLength,
            'colorHex': g.uid == Services.auth.currentUser?.uid ? '#7FD1FF' : '#FFD54F',
            'car': g.car, // de auto (en onderdelen) waarmee deze tijd gereden is
          }));
  }

  Future<void> _saveGhost(Map<String, dynamic> p) async {
    final user = Services.auth.currentUser!;
    final run = GhostRun(
      uid: user.uid,
      displayName: user.displayName ?? '',
      trackId: _track!.id,
      totalMs: (p['totalMs'] as num).toInt(),
      laps: (p['laps'] as num?)?.toInt() ?? 0,
      lapLength: (p['lapLength'] as num?)?.toInt() ?? 0,
      samples: List<int>.from((p['samples'] as List).map((e) => (e as num).toInt())),
      car: {
        'carAssetKey': _config!.carModelId,
        'parts': _config!.parts,
        'partColors': _config!.partColors,
      },
    );
    try {
      final r = await Services.ghosts.submit(run);
      if (r.personal) _myGhost = run;
      if (r.record) {
        _recordGhost = run;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('🏆 Nieuw circuitrecord! Jouw race is nu de ghost om te verslaan.')));
        }
      }
    } catch (e) {
      debugPrint('ghost niet bewaard: $e');
    }
  }

  Future<void> _saveLap(int ms) async {
    final user = Services.auth.currentUser!;
    try {
      await Services.race.addLapTime(LapTime(
        userId: user.uid,
        displayName: user.displayName ?? '',
        configurationId: _config!.id!,
        trackId: _track!.id,
        lapMs: ms,
      ));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Rondetijd niet bewaard: $e')));
      }
    }
  }

  // ------------------------------------------------------------------ live in / uit

  Future<void> _goLive() async {
    await SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (!mounted) return;
    setState(() {
      _phase = _Phase.entering;
      _laps.clear();
      _totalMs = null;
      _bestLapMs = null;
      _reward = null;
      _kmh = 0;
      _carUV = null;
    });
    _bridge.send(UnityMessage(MsgType.setCameraMode, {'mode': 'live', 'quality': _controls.quality}));
  }

  void _restart() {
    setState(() {
      _phase = _Phase.countdown;
      _lights = 0;
      _laps.clear();
      _totalMs = null;
      _bestLapMs = null;
      _reward = null;
      _standings = const [];
      _racePos = null;
    });
    _sendGhost();
    _sendBots();
    _bridge.send(UnityMessage(MsgType.startRace, {'laps': _track!.laps}));
  }

  /// Bots aan (5 computer-tegenstanders, snelheid volgens Instellingen) of uit.
  void _sendBots() {
    final on = !_pvp && _ghostMode == 'bots';
    final skill = switch (_controls.botLevel) {
      'easy' => 0.84,
      'hard' => 0.99,
      _ => 0.92,
    };
    _bridge.send(UnityMessage(MsgType.loadBots, {'count': on ? 5 : 0, 'skill': skill, 'names': botNames(currentSeason)}));
  }

  Future<void> _backToAr() async {
    if (_pvp) {
      _pvpTimer?.cancel();
      Services.pvp.setLive(widget.pvpCode!, _uid, false);
    }
    _ticker?.cancel();
    _ticker = null;
    _lapWatch.stop();
    _bridge.send(const UnityMessage(MsgType.steer, {'x': 0, 'y': 0}));
    _bridge.send(const UnityMessage(MsgType.setCameraMode, {'mode': 'ar'}));
    await _portrait();
    if (mounted) setState(() => _phase = _trackVisible ? _Phase.ready : _Phase.scanning);
  }

  Future<void> _portrait() async {
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  void _steer(double x, double y) => _bridge.send(UnityMessage(MsgType.steer, {'x': x, 'y': y}));

  @override
  void dispose() {
    LobbyMusic.instance.setInAr(false);
    if (_pvp) {
      _pvpTimer?.cancel();
      _raceSub?.cancel();
      _posSub?.cancel();
      _bridge.send(const UnityMessage(MsgType.clearOpponents, {}));
      Services.pvp.leave(widget.pvpCode!, _uid, host: _isHost);
    }
    _scene.dispose();
    _ticker?.cancel();
    _rotateAnim.dispose();
    if (_live) _bridge.send(const UnityMessage(MsgType.setCameraMode, {'mode': 'ar'}));
    _portrait();
    _sub?.cancel();
    _bridge.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(appBar: AppBar(), body: Center(child: Text(_error!)));
    }
    final track = _track;
    return PopScope(
      canPop: !_live && _phase != _Phase.rotate,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _backToAr();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        extendBodyBehindAppBar: true,
        appBar: _live
            ? null
            : AppBar(
                backgroundColor: Colors.black38,
                title: Text(track?.name ?? 'AR Race'),
                actions: [
                  if (track != null)
                    IconButton(
                      tooltip: 'Leaderboard',
                      icon: const Icon(Icons.leaderboard_outlined),
                      onPressed: () => context.push('/leaderboard/${track.id}'),
                    ),
                ],
              ),
        body: Stack(children: [
          Positioned.fill(
            child: ArView(
              bridge: _bridge,
              mockTargetName: track == null || track.anyPoster ? 'spa' : track.imageTargetName,
              mockTargetKind: 'track',
              loading: !_scene.ready && _phase != _Phase.loading,
            ),
          ),
          if (_phase == _Phase.loading) const Center(child: CircularProgressIndicator()),
          if (!_live) ..._arOverlay(track),
          if (_phase == _Phase.rotate) _rotatePrompt(),
          if (_live) ..._liveOverlay(),
        ]),
      ),
    );
  }

  // ---- AR (staand)

  List<Widget> _arOverlay(Track? track) => [
        if (_wrongTarget != null && !_trackVisible)
          _hint('Dit is een andere poster. Scan ${track?.name}.')
        else if (_phase == _Phase.scanning)
          _hint(track?.anyPoster == true
              ? 'Richt je camera op eender welke circuitposter om ${track?.name} te starten'
              : 'Richt je camera op de poster van ${track?.name}'),
        if (_phase == _Phase.ready) _readyPanel(),
      ];

  Widget _hint(String text) => Align(
        alignment: const Alignment(0, 0.45),
        child: Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(text))),
      );

  Widget _readyPanel() => Align(
        alignment: Alignment.bottomCenter,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_track?.name ?? '', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text('${_config?.name} · ${_track?.laps} rondes'),
                  const SizedBox(height: 10),
                  if (_pvp) _pvpLobby() else _ghostPicker(),
                  for (final c in _challenges)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                          '${c.seasonal ? '${currentSeason.emoji} Limited edition' : '🏆 Uitdaging'}: onder ${formatLap(c.targetMs)} → + ${formatPrice(c.reward.toDouble())}',
                          style: const TextStyle(color: Color(0xFFFFC300), fontWeight: FontWeight.bold)),
                    ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => setState(() => _phase = _Phase.rotate),
                      icon: const Icon(Icons.sports_score),
                      label: const BtnText('Start race'),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );

  /// PvP: code + wie er meedoet (in het AR-paneel en op de grid).
  Widget _pvpLobby() {
    final r = _race;
    if (r == null) return const Text('PvP-race niet gevonden (gestopt door de host?)');
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text('PvP · code', style: Theme.of(context).textTheme.labelMedium),
      SelectableText(r.code, style: Theme.of(context).textTheme.headlineMedium?.copyWith(letterSpacing: 6, fontWeight: FontWeight.w900)),
      const SizedBox(height: 4),
      for (final p in r.players)
        Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(p.live ? Icons.check_circle : Icons.hourglass_empty, size: 16, color: p.live ? const Color(0xFF2ECC71) : Colors.white54),
          const SizedBox(width: 6),
          Text('${p.slot + 1}. ${p.name}${p.uid == _uid ? ' (jij)' : ''}${p.uid == r.hostUid ? ' · host' : ''}'),
        ]),
      if (r.players.length < 2)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('Geef de code aan je tegenstander (Circuits ▸ Meedoen met code)', style: Theme.of(context).textTheme.bodySmall),
        ),
    ]);
  }

  /// Live, op de grid: wachten tot iedereen klaar is; de host start.
  Widget _waitingPanel() {
    final r = _race;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _pvpLobby(),
              const SizedBox(height: 12),
              if (r != null && _isHost)
                FilledButton.icon(
                  onPressed: r.allLive ? () => Services.pvp.start(r.code, r.round) : null,
                  icon: const Icon(Icons.sports_score),
                  label: BtnText(r.allLive ? 'Start de race' : 'Wachten op iedereen…'),
                )
              else
                const Text('Wachten tot de host start…'),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _ghostPicker() {
    String fmt(GhostRun? g) => g == null ? '—' : formatLap(g.totalMs);
    return Column(children: [
      Text('Tegenstanders', style: Theme.of(context).textTheme.labelMedium),
      const SizedBox(height: 6),
      SegmentedButton<String>(
        showSelectedIcon: false,
        segments: [
          const ButtonSegment(value: 'bots', label: Text('🤖 Bots')),
          ButtonSegment(value: 'record', enabled: _recordGhost != null, label: Text('Record ${fmt(_recordGhost)}')),
          ButtonSegment(value: 'mine', enabled: _myGhost != null, label: Text('Ik ${fmt(_myGhost)}')),
          const ButtonSegment(value: 'off', label: Text('Uit')),
        ],
        selected: {_ghostMode},
        onSelectionChanged: (v) => setState(() => _ghostMode = v.first),
      ),
      if (_ghostMode == 'bots')
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('5 bots (${switch (_controls.botLevel) {
            'easy' => 'makkelijk',
            'hard' => 'moeilijk',
            _ => 'normaal'
          }}) · podium = extra credits', style: Theme.of(context).textTheme.bodySmall),
        ),
      if (_ghostMode == 'record' && _recordGhost != null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('Circuitrecord van ${_recordGhost!.displayName}', style: Theme.of(context).textTheme.bodySmall),
        ),
    ]);
  }

  Widget _rotatePrompt() => Positioned.fill(
        child: ColoredBox(
          color: Colors.black87,
          child: SafeArea(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              AnimatedBuilder(
                animation: _rotateAnim,
                builder: (_, child) {
                  // 0 → 90° draaien, even blijven staan, terug
                  final t = _rotateAnim.value;
                  final a = t < 0.45 ? Curves.easeInOut.transform(t / 0.45) : (t < 0.8 ? 1.0 : 1 - (t - 0.8) / 0.2);
                  return Transform.rotate(angle: -a * pi / 2, child: child);
                },
                child: const Icon(Icons.smartphone, size: 110, color: Colors.white),
              ),
              const SizedBox(height: 28),
              const Text('Draai je gsm liggend',
                  style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 32),
                child: Text('Links stuur je met de joystick, rechts geef je gas en rem.',
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 28),
              FilledButton.icon(
                onPressed: _goLive,
                icon: const Icon(Icons.flag),
                label: const BtnText('Klaar, rijden!'),
              ),
              TextButton(
                onPressed: () => setState(() => _phase = _Phase.ready),
                child: const BtnText('Annuleer', style: TextStyle(color: Colors.white70)),
              ),
            ]),
          ),
        ),
      );

  // ---- live (liggend)

  List<Widget> _liveOverlay() {
    final track = _track!;
    final lapNow = (_laps.length + 1).clamp(1, track.laps);
    return [
      // de duik: zwart dat wegvaagt zodra Unity klaar is
      IgnorePointer(
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 700),
          opacity: _phase == _Phase.entering ? 1 : 0,
          child: Container(
            color: Colors.black,
            alignment: Alignment.center,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const CircularProgressIndicator(color: Colors.white),
              const SizedBox(height: 16),
              Text('Op naar ${track.name}…', style: const TextStyle(color: Colors.white, fontSize: 18)),
            ]),
          ),
        ),
      ),
      // de besturing één keer aanmaken: hetzelfde widget-object wordt bij elke HUD-update overgeslagen
      if (_phase == _Phase.racing || _phase == _Phase.countdown)
        Positioned.fill(child: _controlsView ??= RepaintBoundary(child: RaceControls(onInput: _steer, settings: _controls))),
      SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Stack(children: [
            // terug
            Align(
              alignment: Alignment.topLeft,
              child: _glass(IconButton(
                tooltip: 'Stoppen',
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: _backToAr,
              )),
            ),
            // ronde + tijd
            if (_phase == _Phase.racing || _phase == _Phase.finished)
              Align(
                alignment: Alignment.topCenter,
                child: _glass(Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('RONDE $lapNow/${track.laps}',
                        style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, letterSpacing: 1.5)),
                    if (_pvp && _progress.isNotEmpty)
                      Text('P$_position/${_progress.length + 1}',
                          style: const TextStyle(color: Color(0xFFFFB347), fontSize: 16, fontWeight: FontWeight.w900)),
                    if (!_pvp && _racePos != null && _raceOf != null)
                      Text('P$_racePos/$_raceOf',
                          style: const TextStyle(color: Color(0xFFFFB347), fontSize: 20, fontWeight: FontWeight.w900)),
                    if (_ghost != null)
                      Text('👻 ${_ghost!.displayName.isEmpty ? 'ghost' : _ghost!.displayName} ${formatLap(_ghost!.totalMs)}',
                          style: const TextStyle(color: Color(0xFF7FD1FF), fontSize: 12)),
                    Text(formatLap(_lapWatch.elapsedMilliseconds),
                        style: const TextStyle(
                            color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold, fontFeatures: [FontFeature.tabularFigures()])),
                  ]),
                )),
              ),
            // beste/vorige ronde + minimap
            if (_phase == _Phase.racing)
              Align(
                alignment: Alignment.topRight,
                child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                  if (_trackUV.isNotEmpty)
                    _glass(SizedBox(
                      width: 150,
                      height: 104,
                      child: CustomPaint(painter: _MinimapPainter(_trackUV, _carUV, _ghostUV, _oppUV)),
                    )),
                  if (_laps.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    _glass(Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Text('Beste ${formatLap(_laps.reduce(min))}', style: const TextStyle(color: Colors.white)),
                    )),
                  ],
                ]),
              ),
            // snelheid
            if (_phase == _Phase.racing)
              Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                    Text('$_kmh',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 44,
                            fontWeight: FontWeight.w900,
                            fontStyle: FontStyle.italic,
                            shadows: [Shadow(color: Colors.black54, blurRadius: 8)])),
                    const SizedBox(width: 4),
                    const Text('km/h', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold)),
                    if (!kReleaseMode && _fps != null) ...[
                      const SizedBox(width: 12),
                      Text('$_fps fps', style: TextStyle(color: _fps! < 40 ? Colors.orangeAccent : Colors.white54, fontSize: 12)),
                    ],
                  ]),
                ),
              ),
          ]),
        ),
      ),
      if (_phase == _Phase.waiting) _waitingPanel(),
      if (_phase == _Phase.countdown) Align(alignment: const Alignment(0, -0.55), child: _startLights()),
      if (_showGo)
        const Center(
          child: Text('GO!',
              style: TextStyle(
                  color: Color(0xFF2ECC71),
                  fontSize: 96,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  shadows: [Shadow(color: Colors.black, blurRadius: 16)])),
        ),
      if (_phase == _Phase.finished) _resultPanel(),
    ];
  }

  Widget _glass(Widget child) => DecoratedBox(
        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(14)),
        child: child,
      );

  Widget _startLights() => _glass(Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var k = 1; k <= 5; k++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: k <= _lights ? const Color(0xFFFF2A1F) : const Color(0xFF3A0A08),
                  boxShadow: k <= _lights ? const [BoxShadow(color: Color(0xAAFF2A1F), blurRadius: 14)] : null,
                ),
              ),
            ),
        ]),
      ));

  List<Widget> _pvpStandings(PvpRace r) {
    final sorted = [...r.players]..sort((a, b) => (a.finishedMs ?? 1 << 30).compareTo(b.finishedMs ?? 1 << 30));
    return [
      const SizedBox(height: 10),
      for (var i = 0; i < sorted.length; i++)
        Text(
          '${i + 1}. ${sorted[i].name}${sorted[i].uid == _uid ? ' (jij)' : ''}   '
          '${sorted[i].finishedMs == null ? 'nog onderweg…' : formatLap(sorted[i].finishedMs!)}',
          textAlign: TextAlign.center,
          style: TextStyle(fontWeight: i == 0 && sorted[i].finishedMs != null ? FontWeight.bold : FontWeight.normal),
        ),
      if (!_isHost && r.status == 'racing')
        Text('De host kan een rematch starten', textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
    ];
  }

  /// Podium tegen de bots: de top 3 op treden (2 – 1 – 3), jouw plaats groot, en de volledige uitslag.
  List<Widget> _podium() {
    final me = _standings.indexWhere((e) => e['you'] == true) + 1;
    String ord(int n) => n == 1 ? '1ste' : '${n}de';
    Widget step(int place, double h) {
      if (place > _standings.length) return const Expanded(child: SizedBox());
      final e = _standings[place - 1];
      final you = e['you'] == true;
      const colors = [Color(0xFFFFC300), Color(0xFFC0C0C0), Color(0xFFCD7F32)];
      return Expanded(
        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
          SizedBox(
            height: 34,
            child: Image.asset(carImage('${e['car']}'),
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) =>
                    Image.asset('assets/cars/${e['car']}.png', errorBuilder: (_, _, _) => const Icon(Icons.directions_car, size: 28))),
          ),
          Text(you ? 'Jij' : '${e['name']}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: you ? FontWeight.w900 : FontWeight.w600, color: you ? const Color(0xFFFFB347) : null)),
          const SizedBox(height: 2),
          Container(
            height: h,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(color: colors[place - 1], borderRadius: const BorderRadius.vertical(top: Radius.circular(6))),
            alignment: Alignment.center,
            child: Text('$place', style: const TextStyle(color: Colors.black, fontSize: 22, fontWeight: FontWeight.w900)),
          ),
        ]),
      );
    }

    return [
      const SizedBox(height: 10),
      Text(me <= 3 ? '🏆 Je bent ${ord(me)}!' : 'Je bent ${ord(me)} van ${_standings.length}',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, color: me <= 3 ? const Color(0xFFFFC300) : null)),
      const SizedBox(height: 8),
      SizedBox(
        height: 120,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [step(2, 44), step(1, 62), step(3, 32)]),
      ),
      const SizedBox(height: 6),
      for (var i = 0; i < _standings.length; i++)
        Text(
          '${i + 1}. ${_standings[i]['you'] == true ? 'Jij' : _standings[i]['name']}   '
          '${_standings[i]['estimated'] == true ? '± ' : ''}${formatLap((_standings[i]['ms'] as num).toInt())}',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 12,
              fontWeight: _standings[i]['you'] == true ? FontWeight.bold : FontWeight.normal,
              color: _standings[i]['you'] == true ? const Color(0xFFFFB347) : null),
        ),
    ];
  }

  Widget _resultPanel() => Center(
        child: ConstrainedBox(
          // liggend scherm: niet hoger dan het scherm, anders scrollen (podium + uitslag)
          constraints: BoxConstraints(maxWidth: 440, maxHeight: MediaQuery.sizeOf(context).height - 24),
          child: Card(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('FINISH', style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Wrap(alignment: WrapAlignment.center, spacing: 16, children: [
                  if (_totalMs != null) Text('Totaal ${formatLap(_totalMs!)}'),
                  if (_bestLapMs != null) Text('Beste ronde ${formatLap(_bestLapMs!)}'),
                ]),
                const SizedBox(height: 4),
                Text([for (var i = 0; i < _laps.length; i++) 'R${i + 1} ${formatLap(_laps[i])}'].join('   '),
                    textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
                if (_pvp && _race != null) ..._pvpStandings(_race!),
                if (_standings.isNotEmpty) ..._podium(),
                if (_reward != null) ...[
                  const SizedBox(height: 10),
                  Text('+ ${formatPrice(_reward!.total.toDouble())}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: const Color(0xFF2ECC71), fontWeight: FontWeight.bold)),
                  Text(
                      '${_reward!.laps} rondes × ${formatPrice(RaceReward.perLap.toDouble())} + finish ${formatPrice(RaceReward.finish.toDouble())}'
                      '${_reward!.newPersonalBest ? ' + persoonlijk record ${formatPrice(RaceReward.personalBest.toDouble())} 🏆' : ''}'
                      '${_reward!.podiumBonus > 0 ? ' + podium ${formatPrice(_reward!.podiumBonus.toDouble())}' : ''}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall),
                ],
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        await _backToAr();
                        if (mounted) context.push('/leaderboard/${_track!.id}');
                      },
                      child: const BtnText('Leaderboard'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: OutlinedButton(onPressed: _backToAr, child: const BtnText('Terug'))),
                  const SizedBox(width: 8),
                  if (!_pvp)
                    Expanded(child: FilledButton(onPressed: _restart, child: const BtnText('Opnieuw'))),
                  if (_pvp && _isHost)
                    Expanded(
                        child: FilledButton(
                            onPressed: () async {
                              await Services.pvp.rematch(widget.pvpCode!);
                            },
                            child: const BtnText('Rematch'))),
                ]),
              ]),
            ),
          ),
        ),
      );
}

/// Minimap: het circuit (postercoördinaten, v naar boven) en een rode stip voor de auto.
class _MinimapPainter extends CustomPainter {
  _MinimapPainter(this.track, this.car, this.ghost, [this.opponents = const {}]);

  final List<Offset> track;
  final Offset? car;
  final Offset? ghost;
  final Map<String, Offset> opponents; // PvP (oranje) en bots (grijs, uid "bot…")

  @override
  void paint(Canvas canvas, Size size) {
    var minX = double.infinity, minY = double.infinity, maxX = -double.infinity, maxY = -double.infinity;
    for (final p in track) {
      minX = min(minX, p.dx);
      maxX = max(maxX, p.dx);
      minY = min(minY, p.dy);
      maxY = max(maxY, p.dy);
    }
    const pad = 10.0;
    final s = min((size.width - 2 * pad) / (maxX - minX), (size.height - 2 * pad) / (maxY - minY));
    final ox = (size.width - (maxX - minX) * s) / 2, oy = (size.height - (maxY - minY) * s) / 2;
    Offset map(Offset p) => Offset(ox + (p.dx - minX) * s, size.height - (oy + (p.dy - minY) * s));

    final path = Path()..moveTo(map(track.first).dx, map(track.first).dy);
    for (final p in track.skip(1)) {
      final q = map(p);
      path.lineTo(q.dx, q.dy);
    }
    path.close();
    canvas.drawPath(
        path,
        Paint()
          ..color = Colors.white70
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round);
    final start = map(track.first);
    canvas.drawCircle(start, 3, Paint()..color = Colors.white);
    if (ghost != null) {
      canvas.drawCircle(map(ghost!), 4.5, Paint()..color = const Color(0xCC7FD1FF));
    }
    for (final e in opponents.entries) {
      final bot = e.key.startsWith('bot');
      canvas.drawCircle(map(e.value), bot ? 4 : 5, Paint()..color = bot ? const Color(0xFFDDDDDD) : const Color(0xFFFFB347));
    }
    if (car != null) {
      final c = map(car!);
      canvas.drawCircle(c, 6, Paint()..color = Colors.black);
      canvas.drawCircle(c, 4.5, Paint()..color = const Color(0xFFF11B1F));
    }
  }

  @override
  bool shouldRepaint(covariant _MinimapPainter old) => true;
}
