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
                  padding: const EdgeInsets.only(top: 28),
                  child: ListenableBuilder(
                    listenable: game,
                    builder: (context, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Audio', style: text.headlineSmall),
                        const SizedBox(height: 4),
                        _slider(
                          'Master volume',
                          game.volume,
                          (max: 1, divisions: 20, min: 0),
                          '${(game.volume * 100).round()}%',
                          game.setVolume,
                          onEnd: game.saveVolume,
                        ),
                        const SizedBox(height: 28),
                        Text('Play', style: text.headlineSmall),
                        const SizedBox(height: 4),
                        _slider(
                          'Game speed',
                          game.speed,
                          (max: 3, divisions: 10, min: .5),
                          '${game.speed}x',
                          game.setSpeed,
                        ),
                        _toggle('Grade as I play', game.gradeLive,
                            game.setGradeLive),
                        _toggle('Deal next hand automatically', game.autoDeal,
                            game.setAutoDeal),
                        const SizedBox(height: 28),
                        Text('Window', style: text.headlineSmall),
                        const SizedBox(height: 4),
                        _toggle('Always on top', game.alwaysOnTop,
                            game.setAlwaysOnTop),
                        const SizedBox(height: 28),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                              foregroundColor: crabRed,
                              side: const BorderSide(color: crabRed)),
                          onPressed: () => _clear(context),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Text('Clear data'),
                          ),
                        ),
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

  Future<void> _clear(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear data?'),
        content: const Text('Bankroll, winnings and all hands. '
            'This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: crabRed, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Clear data')),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    game.clearData();
    Navigator.popUntil(context, (route) => route.isFirst);
  }

  Widget _slider(String label, double value,
          ({double min, double max, int divisions}) range, String text,
          ValueChanged<double> onChanged, {VoidCallback? onEnd}) =>
      _row(
        label,
        [
          SizedBox(
            width: 300,
            child: Slider(
              value: value,
              min: range.min,
              max: range.max,
              divisions: range.divisions,
              semanticFormatterCallback: (_) => text,
              onChanged: onChanged,
              onChangeEnd: (_) => onEnd?.call(),
            ),
          ),
          SizedBox(width: 52, child: Text(text, textAlign: TextAlign.end)),
        ],
      );

  Widget _toggle(String label, bool value, ValueChanged<bool> onChanged) =>
      MergeSemantics(
        child: _row(label, [Switch(value: value, onChanged: onChanged)]),
      );

  Widget _row(String label, List<Widget> control) => Container(
        height: 56,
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
