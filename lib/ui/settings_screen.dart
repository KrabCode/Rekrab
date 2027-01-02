import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/browser.dart'
    if (dart.library.js_interop) '../game/browser_web.dart';
import '../game/game.dart';
import '../game/grading.dart';
import '../game/updater.dart';
import '../l10n.dart';
import 'achievements_screen.dart';
import 'back_link.dart';
import 'canvas.dart';
import 'keys_dialog.dart';
import 'mouse_navigation.dart';
import 'name_field.dart';
import 'theme.dart';
import 'update_button.dart';

void openSettings(BuildContext context, Game game, [Updater? updater]) =>
    Navigator.push(
        context,
        ScreenRoute(
            builder: (_) => SettingsScreen(game: game, updater: updater)));

/// With the time it was built. Only `tool/web.ps1` sets it.
const _browserVersion = String.fromEnvironment('VERSION');

/// In the same corner of every screen that has it, next to the achievements and
/// the button for full screen in browsers.
class SettingsButton extends StatelessWidget {
  const SettingsButton(this.game, this.updater, {super.key, this.top = 4});

  static double get width => canFillScreen ? 142 : 94;

  final double top;

  final Game game;
  final Updater? updater;

  @override
  Widget build(BuildContext context) => Positioned(
        top: top,
        right: 6,
        child: Row(
          children: [
            if (canFillScreen) _fullscreen(context),
            IconButton(
              color: mist,
              onPressed: () => openAchievements(context, game),
              icon: Icon(Icons.emoji_events, semanticLabel: t('Achievements')),
            ),
            IconButton(
              color: mist,
              onPressed: () => openSettings(context, game, updater),
              icon: Icon(Icons.settings, semanticLabel: t('Settings')),
            ),
          ],
        ),
      );

  Widget _fullscreen(BuildContext context) {
    // Filling the screen changes its size, which brings the other icon.
    MediaQuery.sizeOf(context);
    return IconButton(
      color: mist,
      onPressed: toggleFillScreen,
      icon: Icon(fillsScreen ? Icons.fullscreen_exit : Icons.fullscreen,
          semanticLabel: t('Full screen')),
    );
  }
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
            builder: (context, shape, _) => Column(
          children: [
            Container(
              color: panel,
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  BackLink(),
                  if (shape != CanvasShape.tall) ...[
                    const SizedBox(width: 24),
                    Text(t('Settings'), style: text.titleMedium),
                  ],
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
              child: SingleChildScrollView(
                child: Center(
                child: Container(
                  width: shape == CanvasShape.tall ? 408 : 560,
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t('Play'), style: text.headlineSmall),
                        const SizedBox(height: 4),
                        _row(t('Name'), [
                          SizedBox(
                              width: 200,
                              child: NameField(game, hero, align: TextAlign.end)),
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
                            game.setKeepAwake,
                            info: t(
                                'May improve the sound of headphones that fall asleep, at the cost of battery. (Krab has a charger if you need one)')),
                        _slider(
                          t('Game speed'),
                          game.speed,
                          (max: 2, divisions: 6, min: .5),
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
                        _slider(
                          t('Coach'),
                          game.coach ? game.effort.index + 1 : 0,
                          (max: 3, divisions: 3, min: 0),
                          t(game.coach ? game.effort.label : 'Off'),
                          (v) => game.setCoach(v.round() == 0
                              ? null
                              : Effort.values[v.round() - 1]),
                          info: t(
                              'How long the coach thinks about your moves after the flop. Slower levels are right more often.\n\nAgainst one Reg, it checks your move against what it learned from a poker solver. Fast gives the same grade as the solver 81% of the time, Medium 85% and Accurate 86%. With several Regs in the pot it is about 75% on every level.\n\nAgainst other types, it tries out every option many times to see which one earns the most against them. Slower levels try more often, so luck matters less. On the river against one opponent it calculates every option instead.\n\nBefore the flop, the level hardly matters.'),
                        ),
                        _toggle(t('Grade as I play'), game.gradesLive,
                            game.coach ? game.setGradeLive : null),
                        _toggle(t('Deal next hand automatically'), game.autoDeal,
                            game.setAutoDeal),
                        _toggle(t('Skip hands folded preflop'), game.skipFolded,
                            game.setSkipFolded),
                        _toggle(t('Refill to 1000 automatically'),
                            game.autoRefill, game.setAutoRefill),
                        if (!kIsWeb) ...[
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
                        ],
                        if (updater case final updater?) ...[
                          const SizedBox(height: 10),
                          Text(t('Updates'), style: text.headlineSmall),
                          const SizedBox(height: 4),
                          _toggle(t('Update automatically'), game.autoUpdate,
                              game.setAutoUpdate),
                          _row(t('Version {}', [updater.version]),
                              [UpdateButton(updater)]),
                        ],
                        if (_browserVersion.isNotEmpty)
                          _row(t('Version {}', [_browserVersion]), const []),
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
                            if (!onPhone)
                              OutlinedButton(
                              onPressed: () => openKeys(context, game),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                child: Row(
                                  children: [
                                    const Icon(Icons.keyboard, size: 20),
                                    const SizedBox(width: 8),
                                    Text(t('Keys')),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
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
          ValueChanged<double> onChanged,
          {VoidCallback? onEnd, String? info}) =>
      _row(
        label,
        [
          Flexible(
            flex: 3,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 300),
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
          ),
          SizedBox(
              width: 52,
              child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(text))),
        ],
        info: info,
      );

  Widget _toggle(String label, bool value, ValueChanged<bool>? onChanged,
          {String? info}) =>
      MergeSemantics(
        child: _row(label, [Switch(value: value, onChanged: onChanged)],
            info: info),
      );

  Widget _row(String label, List<Widget> control, {String? info}) => Builder(
      builder: (context) => Container(
        // Room for a finger on a phone.
        height: isTall(context) ? 46 : 35,
        decoration:
            const BoxDecoration(border: Border(bottom: BorderSide(color: line))),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: Row(
                children: [
                  Flexible(
                      child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(label,
                              style: const TextStyle(fontSize: 16)))),
                  if (info != null)
                    Tooltip(
                      message: info,
                      triggerMode: TooltipTriggerMode.tap,
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(Icons.info_outline, size: 18, color: mist),
                      ),
                    ),
                ],
              ),
            ),
            ...control,
          ],
        ),
      ));
}
