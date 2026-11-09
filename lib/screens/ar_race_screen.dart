import 'dart:async';
import 'dart:math';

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

enum _Phase { loading, scanning, ready, rotate, entering, countdown, racing, finished }

/// AR Race:
/// 1. scan de poster (Image Target) → mini-circuit met jouw auto op de poster (staand, AR)
/// 2. "draai je gsm" → de app gaat liggend
/// 3. de duik: Unity bouwt het circuit op ware grootte en de camera zakt naar achter je auto
/// 4. startlichten, racen met joystick + pedalen, HUD met tijden/snelheid/minimap
/// 5. finish → rondetijden naar Firestore (lapTimes), daarna opnieuw of terug naar AR
class ArRaceScreen extends StatefulWidget {
  const ArRaceScreen({super.key, required this.trackId, this.configurationId});

  final String trackId;
  final String? configurationId;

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
  String _ghostMode = 'record'; // record | mine | off
  GhostRun? get _ghost => switch (_ghostMode) {
        'record' => _recordGhost ?? _myGhost,
        'mine' => _myGhost,
        _ => null,
      };
  List<Offset> _trackUV = const [];
  final Stopwatch _lapWatch = Stopwatch();
  Timer? _ticker;

  bool get _live => _phase.index >= _Phase.entering.index;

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
    final color = colors.where((c) => c.id == config.colorId).firstOrNull;
    final uid = Services.auth.currentUser!.uid;
    await Services.wallet.ensure(uid);
    _prevBestMs = (await Services.race.myBestLaps(uid).first)[track.id];
    _myGhost = await Services.ghosts.mine(uid, track.id);
    _recordGhost = await Services.ghosts.record(track.id);
    if (_recordGhost == null) _ghostMode = _myGhost != null ? 'mine' : 'off';
    if (!mounted) return;

    setState(() {
      _track = track;
      _config = config;
      _phase = _Phase.scanning;
    });

    // carModelId == assetKey van de auto (zie CONTRACT.md §2).
    // Pas versturen als Unity de Race-scène geladen heeft (sceneReady), anders gaat het verloren.
    _pendingConfig = UnityMessage(MsgType.loadConfiguration, {
      'trackId': track.id,
      'carAssetKey': config.carModelId,
      'colorHex': color?.hex,
      'colorFinish': color?.finish,
      'parts': config.parts,
      'partColors': config.partColors,
      'stats': config.stats.toMap(),
    });
    _scene.start();
  }

  void _sceneReady() {
    if (!mounted) return;
    setState(() {});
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
        if (p['kind'] != 'track') return;
        final name = p['name'] as String?;
        setState(() {
          if (name == _wrongTarget) _wrongTarget = null;
          if (name == _track!.imageTargetName) _trackVisible = false;
        });
      case MsgType.liveReady:
        final pts = (p['points'] as List?) ?? const [];
        setState(() {
          _trackUV = [for (final q in pts) Offset((q[0] as num).toDouble(), (q[1] as num).toDouble())];
          _phase = _Phase.countdown;
          _lights = 0;
        });
        _sendGhost();
        _bridge.send(UnityMessage(MsgType.startRace, {'laps': _track!.laps}));
      case MsgType.raceCountdown:
        final go = p['go'] == true;
        setState(() {
          _lights = (p['lights'] as num?)?.toInt() ?? 0;
          if (go) {
            _phase = _Phase.racing;
            _showGo = true;
            _lapWatch
              ..reset()
              ..start();
            _ticker ??= Timer.periodic(const Duration(milliseconds: 50), (_) => setState(() {}));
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
      case MsgType.ghostRecorded:
        _saveGhost(p);
      case MsgType.lapCompleted:
        final ms = (p['ms'] as num).toInt();
        setState(() => _laps.add(ms));
        _lapWatch
          ..reset()
          ..start();
        _saveLap(ms);
      case MsgType.raceFinished:
        _lapWatch.stop();
        final best = (p['bestLapMs'] as num?)?.toInt();
        final pb = best != null && (_prevBestMs == null || best < _prevBestMs!);
        final reward = RaceReward(_laps.length, pb);
        if (pb) _prevBestMs = best;
        setState(() {
          _phase = _Phase.finished;
          _totalMs = (p['totalMs'] as num?)?.toInt();
          _bestLapMs = best;
          _reward = reward;
        });
        Services.wallet.reward(Services.auth.currentUser!.uid, reward.total).catchError((e) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Beloning niet bewaard: $e')));
        });
    }
  }

  void _sendGhost() {
    final g = _ghost;
    _bridge.send(UnityMessage(MsgType.loadGhost, g == null
        ? {'samples': <int>[]}
        : {'samples': g.samples, 'lapLength': g.lapLength, 'colorHex': g.uid == Services.auth.currentUser?.uid ? '#7FD1FF' : '#FFD54F'}));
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
    _bridge.send(const UnityMessage(MsgType.setCameraMode, {'mode': 'live'}));
  }

  void _restart() {
    setState(() {
      _phase = _Phase.countdown;
      _lights = 0;
      _laps.clear();
      _totalMs = null;
      _bestLapMs = null;
      _reward = null;
    });
    _sendGhost();
    _bridge.send(UnityMessage(MsgType.startRace, {'laps': _track!.laps}));
  }

  Future<void> _backToAr() async {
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
              mockTargetName: track?.imageTargetName ?? 'spa',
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
          _hint('Richt je camera op de poster van ${track?.name}'),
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
                  _ghostPicker(),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => setState(() => _phase = _Phase.rotate),
                      icon: const Icon(Icons.sports_score),
                      label: const Text('Start race'),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget _ghostPicker() {
    String fmt(GhostRun? g) => g == null ? '—' : formatLap(g.totalMs);
    return Column(children: [
      Text('Race tegen een ghost (totale racetijd)', style: Theme.of(context).textTheme.labelMedium),
      const SizedBox(height: 6),
      SegmentedButton<String>(
        showSelectedIcon: false,
        segments: [
          ButtonSegment(value: 'record', enabled: _recordGhost != null, label: Text('Record ${fmt(_recordGhost)}')),
          ButtonSegment(value: 'mine', enabled: _myGhost != null, label: Text('Ik ${fmt(_myGhost)}')),
          const ButtonSegment(value: 'off', label: Text('Uit')),
        ],
        selected: {_ghostMode},
        onSelectionChanged: (v) => setState(() => _ghostMode = v.first),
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
                label: const Text('Klaar, rijden!'),
              ),
              TextButton(
                onPressed: () => setState(() => _phase = _Phase.ready),
                child: const Text('Annuleer', style: TextStyle(color: Colors.white70)),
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
      if (_phase == _Phase.racing || _phase == _Phase.countdown) Positioned.fill(child: RaceControls(onInput: _steer)),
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
                      child: CustomPaint(painter: _MinimapPainter(_trackUV, _carUV, _ghostUV)),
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
                  ]),
                ),
              ),
          ]),
        ),
      ),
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

  Widget _resultPanel() => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Card(
            child: Padding(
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
                if (_reward != null) ...[
                  const SizedBox(height: 10),
                  Text('+ ${formatPrice(_reward!.total.toDouble())}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: const Color(0xFF2ECC71), fontWeight: FontWeight.bold)),
                  Text(
                      '${_reward!.laps} rondes × ${formatPrice(RaceReward.perLap.toDouble())} + finish ${formatPrice(RaceReward.finish.toDouble())}'
                      '${_reward!.newPersonalBest ? ' + persoonlijk record ${formatPrice(RaceReward.personalBest.toDouble())} 🏆' : ''}',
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
                      child: const Text('Leaderboard'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: OutlinedButton(onPressed: _backToAr, child: const Text('Terug'))),
                  const SizedBox(width: 8),
                  Expanded(child: FilledButton(onPressed: _restart, child: const Text('Opnieuw'))),
                ]),
              ]),
            ),
          ),
        ),
      );
}

/// Minimap: het circuit (postercoördinaten, v naar boven) en een rode stip voor de auto.
class _MinimapPainter extends CustomPainter {
  _MinimapPainter(this.track, this.car, this.ghost);

  final List<Offset> track;
  final Offset? car;
  final Offset? ghost;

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
    if (car != null) {
      final c = map(car!);
      canvas.drawCircle(c, 6, Paint()..color = Colors.black);
      canvas.drawCircle(c, 4.5, Paint()..color = const Color(0xFFF11B1F));
    }
  }

  @override
  bool shouldRepaint(covariant _MinimapPainter old) => true;
}
