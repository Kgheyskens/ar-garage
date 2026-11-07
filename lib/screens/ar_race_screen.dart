import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../logic/totals.dart';
import '../models/models.dart';
import '../services.dart';
import '../unity/ar_view.dart';
import '../unity/unity_bridge.dart';
import '../unity/unity_message.dart';
import '../widgets/race_controls.dart';

enum _Phase { loading, scanning, ready, countdown, racing, finished }

/// AR Race: scan de racetrack (Image Target), race met je build,
/// rondetijden gaan naar Firestore (lapTimes).
class ArRaceScreen extends StatefulWidget {
  const ArRaceScreen({super.key, required this.trackId, this.configurationId});

  final String trackId;
  final String? configurationId;

  @override
  State<ArRaceScreen> createState() => _ArRaceScreenState();
}

class _ArRaceScreenState extends State<ArRaceScreen> {
  late final UnityBridge _bridge = Services.createUnityBridge();
  StreamSubscription<UnityMessage>? _sub;

  _Phase _phase = _Phase.loading;
  String? _error;
  Track? _track;
  Configuration? _config;

  bool _trackVisible = false;
  bool _chase = false; // true = 3rd-person camera achter de auto, false = AR (camera van de gsm)
  String? _wrongTarget; // naam van een andere poster die de camera ziet
  int _countdown = 3;
  Timer? _countdownTimer;
  final List<int> _laps = [];
  int? _totalMs;
  int? _bestLapMs;

  @override
  void initState() {
    super.initState();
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
    final hex = colors.where((c) => c.id == config.colorId).firstOrNull?.hex;
    if (!mounted) return;

    setState(() {
      _track = track;
      _config = config;
      _phase = _Phase.scanning;
    });

    // carModelId == assetKey van de auto (zie CONTRACT.md §2).
    // Pas versturen als Unity de Race-scène geladen heeft (sceneReady), anders gaat het verloren.
    _pendingConfig = UnityMessage(MsgType.loadConfiguration, {
      'trackId': track.id, // enkel de track met dit id rijdt (er staan er meerdere in de scène)
      'carAssetKey': config.carModelId,
      'colorHex': hex,
      'parts': config.parts,
      'stats': config.stats.toMap(),
    });
    _bridge.send(const UnityMessage(MsgType.loadScene, {'scene': 'Race'}));
  }

  UnityMessage? _pendingConfig;

  void _onUnity(UnityMessage m) {
    switch (m.type) {
      case MsgType.sceneReady:
        if (m.payload['scene'] == 'Race' && _pendingConfig != null) _bridge.send(_pendingConfig!);
      case MsgType.targetFound:
        if (m.payload['kind'] != 'track') return;
        final name = m.payload['name'] as String?;
        if (name != _track!.imageTargetName) {
          setState(() => _wrongTarget = name);
          return;
        }
        setState(() {
          _wrongTarget = null;
          _trackVisible = true;
          if (_phase == _Phase.scanning) _phase = _Phase.ready;
        });
      case MsgType.targetLost:
        if (m.payload['kind'] != 'track') return;
        final name = m.payload['name'] as String?;
        setState(() {
          if (name == _wrongTarget) _wrongTarget = null;
          if (name == _track!.imageTargetName) _trackVisible = false;
        });
      case MsgType.lapCompleted:
        final ms = (m.payload['ms'] as num).toInt();
        setState(() => _laps.add(ms));
        _saveLap(ms);
      case MsgType.raceFinished:
        setState(() {
          _phase = _Phase.finished;
          _totalMs = (m.payload['totalMs'] as num?)?.toInt();
          _bestLapMs = (m.payload['bestLapMs'] as num?)?.toInt();
        });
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

  void _setChase(bool on) {
    setState(() => _chase = on);
    _bridge.send(UnityMessage(MsgType.setCameraMode, {'mode': on ? 'chase' : 'ar'}));
  }

  void _startCountdown() {
    _setChase(true); // racen doe je standaard achter je auto, zoals in een racegame
    setState(() {
      _phase = _Phase.countdown;
      _countdown = 3;
      _laps.clear();
      _totalMs = null;
      _bestLapMs = null;
    });
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_countdown <= 1) {
        t.cancel();
        setState(() => _phase = _Phase.racing);
        _bridge.send(UnityMessage(MsgType.startRace, {'laps': _track!.laps}));
      } else {
        setState(() => _countdown--);
      }
    });
  }

  void _steer(double x, double y) =>
      _bridge.send(UnityMessage(MsgType.steer, {'x': x, 'y': y}));

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _sub?.cancel();
    _bridge.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(appBar: AppBar(), body: Center(child: Text(_error!)));
    }
    final track = _track;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.black38,
        title: Text(track?.name ?? 'AR Race'),
        actions: [
          if (_phase.index >= _Phase.ready.index)
            IconButton(
              tooltip: _chase ? 'AR-weergave' : 'Achter de auto',
              icon: Icon(_chase ? Icons.view_in_ar : Icons.videocam_outlined),
              onPressed: () => _setChase(!_chase),
            ),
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
            mockTargetName: track?.imageTargetName ?? 'IT_track',
            mockTargetKind: 'track',
          ),
        ),
        if (_phase == _Phase.loading) const Center(child: CircularProgressIndicator()),
        if (_wrongTarget != null && !_trackVisible)
          _hint('Dit is een andere poster. Scan ${track?.name}.')
        else if (_phase == _Phase.scanning)
          _hint('Richt je camera op de poster van ${track?.name}'),
        if (!_chase && _phase.index >= _Phase.ready.index && _phase != _Phase.finished && !_trackVisible)
          _hint('Track uit beeld: richt terug op de poster'),
        if (_phase == _Phase.ready) _readyPanel(),
        if (_phase == _Phase.countdown)
          Center(
            child: Text('$_countdown',
                style: const TextStyle(fontSize: 120, fontWeight: FontWeight.bold, color: Colors.white)),
          ),
        if (_phase == _Phase.racing) ...[
          Positioned(top: 100, right: 16, child: _lapCounter()),
          Align(alignment: Alignment.bottomCenter, child: RaceControls(onInput: _steer)),
        ],
        if (_phase == _Phase.finished) _resultPanel(),
      ]),
    );
  }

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
                  Text('${_config?.name} · ${_track?.laps} rondes', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _startCountdown,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Start race'),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget _lapCounter() => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('Ronde ${(_laps.length + 1).clamp(1, _track!.laps)}/${_track!.laps}',
                style: Theme.of(context).textTheme.titleMedium),
            for (var i = 0; i < _laps.length; i++) Text('R${i + 1}  ${formatLap(_laps[i])}'),
          ]),
        ),
      );

  Widget _resultPanel() => Align(
        alignment: Alignment.bottomCenter,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Finish!', style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  if (_totalMs != null) Text('Totaal: ${formatLap(_totalMs!)}', textAlign: TextAlign.center),
                  if (_bestLapMs != null) Text('Beste ronde: ${formatLap(_bestLapMs!)}', textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: _startCountdown, child: const Text('Opnieuw')),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => context.push('/leaderboard/${_track!.id}'),
                    child: const Text('Leaderboard'),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}
