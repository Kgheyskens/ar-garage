import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import 'season.dart';

/// Achtergrondmuziek in de "lobby" (de gewone schermen), per thema:
/// assets/music/<thema>.mp3, of lobby.mp3 zonder thema. Elke track lust naadloos.
///
/// - Stopt in AR (garage en race hebben hun eigen geluid in Unity) en als de app naar de achtergrond gaat.
/// - Volume: de volumeknoppen van de gsm (mediavolume); in Instellingen kan je de muziek nog extra zachter zetten.
/// - Een track vervangen door een eigen bestand? Zet het met dezelfde naam in assets/music/.
class LobbyMusic {
  LobbyMusic._();
  static final instance = LobbyMusic._();

  final _player = AudioPlayer(playerId: 'lobby');
  String? _loaded;
  bool _enabled = true, _inAr = false, _background = false, _started = false;
  double _volume = 1.0;

  Future<void> init() async {
    if (_started) return;
    _started = true;
    try {
      // als gewone media afspelen: dan regelen de volumeknoppen van de gsm de muziek
      // (zie ook MainActivity.kt: volumeControlStream = STREAM_MUSIC)
      await _player.setAudioContext(AudioContext(
        android: const AudioContextAndroid(
          contentType: AndroidContentType.music,
          usageType: AndroidUsageType.media,
          audioFocus: AndroidAudioFocus.gain,
        ),
      ));
      await _player.setReleaseMode(ReleaseMode.loop);
    } catch (e) {
      debugPrint('[Music] $e');
    }
    seasonNotifier.addListener(_update);
    _update();
  }

  /// Uit Instellingen.
  void configure({required bool enabled, required double volume}) {
    _enabled = enabled;
    _volume = volume.clamp(0.0, 1.0);
    _player.setVolume(_volume);
    _update();
  }

  /// AR-garage of race open: muziek pauzeren (Unity heeft eigen geluid).
  void setInAr(bool v) {
    _inAr = v;
    _update();
  }

  /// App naar de achtergrond / terug.
  void setBackground(bool v) {
    _background = v;
    _update();
  }

  static String _file(Season s) => s == Season.none ? 'lobby' : s.name;

  Future<void> _update() async {
    if (!_started) return;
    try {
      if (!_enabled || _inAr || _background) {
        await _player.pause();
        return;
      }
      final file = 'music/${_file(currentSeason)}.mp3';
      if (_loaded != file) {
        _loaded = file;
        await _player.stop();
        await _player.setVolume(_volume);
        await _player.play(AssetSource(file));
      } else if (_player.state != PlayerState.playing) {
        await _player.resume();
      }
    } catch (e) {
      debugPrint('[Music] $e');
    }
  }
}
