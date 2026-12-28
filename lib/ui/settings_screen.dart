import 'package:flutter/material.dart';

import '../game/game.dart';
import '../game/updater.dart';
import 'canvas.dart';
import 'theme.dart';
import 'update_button.dart';

void openSettings(BuildContext context, Game game, [Updater? updater]) =>
    Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => SettingsScreen(game: game, updater: updater)));

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.game, this.updater});

  final Game game;
  final Updater? updater;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: ScaledCanvas(
        child: Column(
          children: [
            Container(
              color: panel,
              height: 56,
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
                  padding: const EdgeInsets.only(top: 8),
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
                        const SizedBox(height: 10),
                        Text('Play', style: text.headlineSmall),
                        const SizedBox(height: 4),
                        _slider(
                          'Game speed',
                          game.speed,
                          (max: 3, divisions: 10, min: .5),
                          '${game.speed}x',
                          game.setSpeed,
                        ),
                        _slider(
                          'Result pause',
                          game.resultPause,
                          (max: 10, divisions: 20, min: 0),
                          '${game.resultPause} s',
                          game.setResultPause,
                        ),
                        _toggle('Grade as I play', game.gradeLive,
                            game.setGradeLive),
                        _toggle('Deal next hand automatically', game.autoDeal,
                            game.setAutoDeal),
                        _toggle('Skip hands folded preflop', game.skipFolded,
                            game.setSkipFolded),
                        const SizedBox(height: 10),
                        Text('Window', style: text.headlineSmall),
                        const SizedBox(height: 4),
                        _toggle('Always on top', game.alwaysOnTop,
                            game.setAlwaysOnTop),
                        _slider(
                          'Opacity',
                          game.opacity,
                          (max: 1, divisions: 14, min: minOpacity),
                          '${(game.opacity * 100).round()}%',
                          game.setOpacity,
                        ),
                        if (updater case final updater?) ...[
                          const SizedBox(height: 10),
                          Text('Updates', style: text.headlineSmall),
                          const SizedBox(height: 4),
                          _toggle('Update automatically', game.autoUpdate,
                              game.setAutoUpdate),
                          _row('Version ${updater.version}',
                              [UpdateButton(updater)]),
                        ],
                        const SizedBox(height: 10),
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
    updater?.forget();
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
        height: 40,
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
