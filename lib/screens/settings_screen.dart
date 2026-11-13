import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services.dart';
import '../widgets/race_controls.dart';

/// Instellingen: hoe je stuurt en gas geeft, gevoeligheid, kant, en beeldkwaliteit in de race.
/// Onderaan een proefvak: probeer de besturing meteen uit.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  ControlSettings? _s;
  double _x = 0, _y = 0;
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
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Kanten omwisselen'),
                subtitle: const Text('Sturen rechts, gas en rem links'),
                value: s.swapSides,
                onChanged: (v) => _set(s.copyWith(swapSides: v)),
              ),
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
              _header('Proberen'),
              Text('Stuur ${(_x * 100).round()} %   ·   ${_y > 0 ? 'Gas ${(_y * 100).round()} %' : _y < 0 ? 'Rem ${(-_y * 100).round()} %' : 'Los'}'),
              const SizedBox(height: 8),
              // zelfde verhouding als een liggende gsm
              AspectRatio(
                aspectRatio: 2.1,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    color: const Color(0xFF2A3A2A),
                    child: RaceControls(
                      key: ValueKey(s.toMap().toString()),
                      settings: s,
                      onInput: (x, y) {
                        if (!mounted) return;
                        setState(() {
                          _x = x;
                          _y = y;
                        });
                      },
                    ),
                  ),
                ),
              ),
              _hint('Het proefvak is kleiner dan je scherm in de race; daar heb je meer ruimte.'),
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
