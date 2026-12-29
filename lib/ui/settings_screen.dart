import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/game.dart';
import '../game/updater.dart';
import '../l10n.dart';
import 'back_link.dart';
import 'canvas.dart';
import 'keys_dialog.dart';
import 'name_field.dart';
import 'theme.dart';
import 'update_button.dart';

void openSettings(BuildContext context, Game game, [Updater? updater]) =>
    Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => SettingsScreen(game: game, updater: updater)));

/// In the same corner of every screen that has it.
class SettingsButton extends StatelessWidget {
  const SettingsButton(this.game, this.updater, {super.key});

  final Game game;
  final Updater? updater;

  @override
  Widget build(BuildContext context) => Positioned(
        top: 4,
        right: 6,
        child: IconButton(
          color: mist,
          onPressed: () => openSettings(context, game, updater),
          icon: Icon(Icons.settings, semanticLabel: t('Settings')),
        ),
      );
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.game, this.updater});

  final Game game;
  final Updater? updater;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: FocusScope(
        autofocus: true,
        onKeyEvent: (_, event) {
          if (event is! KeyDownEvent ||
              event.logicalKey != LogicalKeyboardKey.escape) {
            return KeyEventResult.ignored;
          }
          Navigator.pop(context);
          return KeyEventResult.handled;
        },
        child: ListenableBuilder(
        listenable: game,
        builder: (context, _) => ScaledCanvas(
            child: Column(
          children: [
            Container(
              color: panel,
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  BackLink(),
                  const SizedBox(width: 24),
                  Text(t('Settings'), style: text.titleMedium),
                  const Spacer(),
                  for (final l in Language.values)
                    TextButton(
                      style: TextButton.styleFrom(
                          foregroundColor: l == language ? foam : mist),
                      onPressed: () => game.setLanguage(l),
                      child: Text(l.label),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: Container(
                  width: 560,
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t('Play'), style: text.headlineSmall),
                        const SizedBox(height: 4),
                        _row(t('Name'), [
                          SizedBox(
                              width: 300,
                              child: NameField(game, hero, atEnd: true)),
                        ]),
                        _slider(
                          t('Master volume'),
                          game.volume,
                          (max: 1, divisions: 20, min: 0),
                          '${(game.volume * 100).round()}%',
                          game.setVolume,
                          onEnd: game.saveVolume,
                        ),
                        _toggle(t('Keep Bluetooth awake'), game.keepAwake,
                            game.setKeepAwake),
                        _slider(
                          t('Game speed'),
                          game.speed,
                          (max: 3, divisions: 10, min: .5),
                          '${game.speed}x',
                          game.setSpeed,
                        ),
                        _slider(
                          t('Result pause'),
                          game.resultPause,
                          (max: 10, divisions: 20, min: 0),
                          '${game.resultPause} s',
                          game.setResultPause,
                        ),
                        _toggle(t('Grade as I play'), game.gradeLive,
                            game.setGradeLive),
                        _toggle(t('Deal next hand automatically'), game.autoDeal,
                            game.setAutoDeal),
                        _toggle(t('Skip hands folded preflop'), game.skipFolded,
                            game.setSkipFolded),
                        _toggle(t('Opponent types'), game.useTypes,
                            game.setUseTypes),
                        const SizedBox(height: 10),
                        Text(t('Window'), style: text.headlineSmall),
                        const SizedBox(height: 4),
                        _toggle(t('Always on top'), game.alwaysOnTop,
                            game.setAlwaysOnTop),
                        _slider(
                          t('Opacity'),
                          game.opacity,
                          (max: 1, divisions: 14, min: minOpacity),
                          '${(game.opacity * 100).round()}%',
                          game.setOpacity,
                        ),
                        if (updater case final updater?) ...[
                          const SizedBox(height: 10),
                          Text(t('Updates'), style: text.headlineSmall),
                          const SizedBox(height: 4),
                          _toggle(t('Update automatically'), game.autoUpdate,
                              game.setAutoUpdate),
                          _row(t('Version {}', [updater.version]),
                              [UpdateButton(updater)]),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            TextButton(
                              style: TextButton.styleFrom(
                                  foregroundColor: crabRed,
                                  padding: EdgeInsets.zero),
                              onPressed: () => _clear(context),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                child: Text(t('Clear data')),
                              ),
                            ),
                            const Spacer(),
                            OutlinedButton(
                              onPressed: () => openKeys(context, game),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                child: Text(t('Keys')),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                ),
              ),
            ),
          ],
        )),
      )),
    );
  }

  Future<void> _clear(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('Clear data?')),
        content: Text(t(
            'Bankroll, winnings and all hands. This cannot be undone.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(t('Cancel'))),
          FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: crabRed, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(context, true),
              child: Text(t('Clear data'))),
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
        height: 35,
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
