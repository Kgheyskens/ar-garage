import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services.dart';
import '../theme/app_icon.dart';
import '../theme/music.dart';
import '../theme/season.dart';
import 'controls_test_screen.dart';

/// Instellingen: hoe je stuurt en gas geeft, gevoeligheid, kant, en beeldkwaliteit in de race.
/// Met "Proberen" test je de besturing op volledig scherm, liggend zoals in de race.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  ControlSettings? _s;
  String get _uid => Services.auth.currentUser!.uid;

  @override
  void initState() {
    super.initState();
    Services.settings.get(_uid).then((s) {
      if (mounted) setState(() => _s = s);
    });
  }

  void _set(ControlSettings s) {
    setState(() => _s = s);
    applySeasonSettings(theme: s.theme, car: s.themeCar, icon: s.themeIcon, decor: s.themeDecor);
    LobbyMusic.instance.configure(enabled: s.music, volume: s.musicVolume);
    Services.settings.save(_uid, s);
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return Scaffold(
      appBar: AppBar(title: const Text('Instellingen')),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              _header('Sturen'),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'joystick', icon: Icon(Icons.radio_button_checked), label: Text('Joystick')),
                  ButtonSegment(value: 'wheel', icon: Icon(Icons.trip_origin), label: Text('Stuur')),
                  ButtonSegment(value: 'buttons', icon: Icon(Icons.swap_horiz), label: Text('Knoppen')),
                ],
                selected: {s.steering},
                onSelectionChanged: (v) => _set(s.copyWith(steering: v.first)),
              ),
              _hint(switch (s.steering) {
                'wheel' => 'Leg je duim op het stuur en draai het rond.',
                'buttons' => 'Twee knoppen: ingedrukt = vol naar links of rechts.',
                _ => 'De joystick staat vast. Je hele stuurhelft telt: hoe verder van het midden, hoe harder je stuurt.',
              }),
              _header('Gas en rem'),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'pedals', icon: Icon(Icons.crop_portrait), label: Text('Pedalen')),
                  ButtonSegment(value: 'slider', icon: Icon(Icons.height), label: Text('Schuiver')),
                ],
                selected: {s.throttle},
                onSelectionChanged: (v) => _set(s.copyWith(throttle: v.first)),
              ),
              _hint(s.throttle == 'slider'
                  ? 'Duw omhoog om gas te geven, omlaag om te remmen. Hoe verder, hoe meer.'
                  : 'Twee knoppen: GAS en REM ingedrukt houden.'),
              _header('Gevoeligheid sturen: ${(s.sensitivity * 100).round()} %'),
              Slider(
                value: s.sensitivity,
                min: 0.5,
                max: 1.5,
                divisions: 10,
                label: '${(s.sensitivity * 100).round()} %',
                onChanged: (v) => setState(() => _s = s.copyWith(sensitivity: v)),
                onChangeEnd: (v) => _set(s.copyWith(sensitivity: v)),
              ),
              const SizedBox(height: 8),
              const Text('Bots (computer-tegenstanders)'),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'easy', label: Text('Makkelijk')),
                  ButtonSegment(value: 'normal', label: Text('Normaal')),
                  ButtonSegment(value: 'hard', label: Text('Moeilijk')),
                ],
                selected: {s.botLevel},
                onSelectionChanged: (v) => _set(s.copyWith(botLevel: v.first)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Trillen'),
                subtitle: const Text('Bij een crash, op kerbs en grind, bij de start en na elke ronde'),
                value: s.haptics,
                onChanged: (v) => _set(s.copyWith(haptics: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Kanten omwisselen'),
                subtitle: const Text('Sturen rechts, gas en rem links'),
                value: s.swapSides,
                onChanged: (v) => _set(s.copyWith(swapSides: v)),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => ControlsTestScreen(settings: s)),
                  ),
                  icon: const Icon(Icons.screen_rotation),
                  label: const Text('Proberen'),
                ),
              ),
              _hint('Je scherm draait naar liggend, zoals in de race, zodat je de besturing echt kan testen.'),
              _header('Beeldkwaliteit in de race'),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'auto', label: Text('Automatisch')),
                  ButtonSegment(value: 'low', label: Text('Vlot')),
                  ButtonSegment(value: 'high', label: Text('Mooi')),
                ],
                selected: {s.quality},
                onSelectionChanged: (v) => _set(s.copyWith(quality: v.first)),
              ),
              _hint('Hapert de race op je gsm? Kies "Vlot": minder schaduwen en een iets lagere resolutie. '
                  '"Automatisch" doet dat zelf als de gsm het niet bijhoudt.'),
              _header('Muziek'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Achtergrondmuziek'),
                subtitle: const Text('Een eigen muziekje per thema in de app (niet in AR: daar hoor je de auto)'),
                value: s.music,
                onChanged: (v) => _set(s.copyWith(music: v)),
              ),
              if (s.music) ...[
                _hint('Harder of zachter zet je met de volumeknoppen van je gsm. Met deze schuif zet je de muziek '
                    'extra zachter dan de rest (bv. het geluid in de race).'),
                Row(children: [
                  const Icon(Icons.volume_down, size: 20),
                  Expanded(
                    child: Slider(
                      value: s.musicVolume,
                      divisions: 10,
                      label: '${(s.musicVolume * 100).round()} %',
                      onChanged: (v) => _set(s.copyWith(musicVolume: v)),
                    ),
                  ),
                  const Icon(Icons.volume_up, size: 20),
                ]),
              ],
              _header('Thema'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (value, label) in const [
                  ('auto', 'Automatisch'),
                  ('off', 'Uit'),
                  ('christmas', '🎄 Kerst'),
                  ('halloween', '🎃 Halloween'),
                  ('easter', '🐣 Pasen'),
                  ('toon', '💥 Toon'),
                  ('desert', '🌵 Woestijn'),
                  ('cars', '🏁 Cars'),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: s.theme == value,
                    onSelected: (_) => _set(s.copyWith(theme: value)),
                  ),
              ]),
              _hint(s.theme == 'auto'
                  ? 'Volgt de kalender: kerst (${Season.christmas.period}), halloween (${Season.halloween.period}) '
                      'en pasen (${Season.easter.period}). Nu: ${resolveSeason('auto').label.toLowerCase()}. '
                      'Toon, Woestijn en Cars zijn vaste thema\'s die je zelf kiest.'
                  : 'Het thema verandert de kleuren van de app, de garage, de circuits en (als je wil) je auto en het app-icoon.'),
              const SizedBox(height: 16),
              Text('Decoratie op de schermen', style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'calm', label: Text('Rustig')),
                  ButtonSegment(value: 'party', label: Text('Feestelijk')),
                  ButtonSegment(value: 'off', label: Text('Uit')),
                ],
                selected: {s.themeDecor},
                onSelectionChanged: (v) => _set(s.copyWith(themeDecor: v.first)),
              ),
              _hint(switch (s.themeDecor) {
                'party' => 'Slingers, een versierde strook onderaan en volop sneeuw, vleermuizen of bloesem.',
                'off' => 'Enkel de kleuren van het thema, geen versiering.',
                _ => 'Een zachte themakleur en af en toe iets dat op de achtergrond voorbij zweeft.',
              }),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Versiering op je auto'),
                subtitle: const Text('Rendiergewei, heksenhoed of konijnenoren in AR en in de race'),
                value: s.themeCar,
                onChanged: (v) => _set(s.copyWith(themeCar: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('App-icoon in thema'),
                subtitle: Text(AppIcon.supported
                    ? 'Het icoon wisselt als je de app verlaat (kan een paar seconden duren).'
                    : 'Werkt enkel in een release-build op Android.'),
                value: s.themeIcon,
                onChanged: (v) => _set(s.copyWith(themeIcon: v)),
              ),
            ]),
    );
  }

  Widget _header(String t) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Text(t, style: Theme.of(context).textTheme.titleMedium),
      );

  Widget _hint(String t) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(t, style: Theme.of(context).textTheme.bodySmall),
      );
}
