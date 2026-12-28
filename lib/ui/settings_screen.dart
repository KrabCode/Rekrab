import 'package:flutter/material.dart';

import '../game/game.dart';
import 'canvas.dart';
import 'theme.dart';

void openSettings(BuildContext context, Game game) => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => SettingsScreen(game: game)));

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.game});

  final Game game;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: ScaledCanvas(
        child: Column(
          children: [
            Container(
              color: panel,
              height: 92,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Back')),
                  const SizedBox(width: 24),
                  Text('Settings', style: text.titleMedium),
                ],
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: Container(
                  width: 560,
                  padding: const EdgeInsets.only(top: 48),
                  child: ListenableBuilder(
                    listenable: game,
                    builder: (context, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Audio', style: text.headlineSmall),
                        const SizedBox(height: 12),
                        _volume(),
                        const SizedBox(height: 40),
                        Text('Play', style: text.headlineSmall),
                        const SizedBox(height: 12),
                        _toggle('Grade as I play', game.gradeLive,
                            game.setGradeLive),
                        _toggle('Deal next hand automatically', game.autoDeal,
                            game.setAutoDeal),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _volume() => _row(
        'Master volume',
        [
          SizedBox(
            width: 300,
            child: Slider(
              value: game.volume,
              divisions: 20,
              semanticFormatterCallback: (v) => '${(v * 100).round()}%',
              onChanged: game.setVolume,
              onChangeEnd: (_) => game.saveVolume(),
            ),
          ),
          SizedBox(
            width: 52,
            child: Text('${(game.volume * 100).round()}%',
                textAlign: TextAlign.end),
          ),
        ],
      );

  Widget _toggle(String label, bool value, ValueChanged<bool> onChanged) =>
      MergeSemantics(
        child: _row(label, [Switch(value: value, onChanged: onChanged)]),
      );

  Widget _row(String label, List<Widget> control) => Container(
        height: 60,
        decoration:
            const BoxDecoration(border: Border(bottom: BorderSide(color: line))),
        child: Row(
          children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 16))),
            ...control,
          ],
        ),
      );
}
