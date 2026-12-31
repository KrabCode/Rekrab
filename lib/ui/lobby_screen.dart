import 'package:flutter/material.dart';

import '../bots/reads.dart';
import '../game/browser.dart'
    if (dart.library.js_interop) '../game/browser_web.dart';
import '../game/game.dart';
import '../game/updater.dart';
import '../l10n.dart';
import 'canvas.dart';
import 'crab_button.dart';
import 'name_field.dart';
import 'portrait.dart';
import 'review_screen.dart';
import 'seats_table.dart';
import 'settings_screen.dart';
import 'stats_screen.dart';
import 'table_screen.dart';
import 'theme.dart';
import 'types_dialog.dart';
import 'update_button.dart';
import 'winnings_chart.dart';

class LobbyScreen extends StatelessWidget {
  const LobbyScreen({super.key, required this.game, this.updater});

  final Game game;
  final Updater? updater;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: ListenableBuilder(
          listenable: Listenable.merge([game, updater]),
          builder: (context, _) => ScaledCanvas(
            builder: (context, shape, _) => shape == CanvasShape.tall
                ? _tall(context)
                : Row(
              children: [
                Container(
                  width: 400,
                  color: panel,
                  padding: const EdgeInsets.all(48),
                  child: _you(context),
                ),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(56, 48, 56, 48),
                        child: _tableSetup(context),
                      ),
                      SettingsButton(game, updater),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  /// Everything under each other, with the button to play always in reach.
  Widget _tall(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Stack(
      children: [
        Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(right: SettingsButton.width),
                      child: _title(text),
                    ),
                    const Text('Bankroll'),
                    _bankroll(text.displayLarge!.copyWith(
                        fontSize: 48, fontWeight: FontWeight.w300)),
                    if (game.nets.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      WinningsChart(game.nets, rekrabs: game.rekrabs),
                    ],
                    const SizedBox(height: 16),
                    _history(context),
                    _install(),
                    if (updater case final updater?
                        when updater.newVersion != null) ...[
                      const SizedBox(height: 12),
                      UpdateButton(updater),
                    ],
                    const SizedBox(height: 20),
                    Text('Stakes', style: text.headlineSmall),
                    const SizedBox(height: 8),
                    for (final row in const [(0, 1), (2, 3)])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Expanded(child: _stakes(context, row.$1)),
                            const SizedBox(width: 8),
                            Expanded(child: _stakes(context, row.$2)),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 48,
                      child: Row(
                        children: [
                          Text(t('Opponents'),
                              maxLines: 1, style: text.headlineSmall),
                          ..._typesHelp(context),
                          const Spacer(),
                          ..._reset(),
                        ],
                      ),
                    ),
                    MergeSemantics(
                      child: Row(
                        children: [
                          Expanded(child: Text(t('Opponent types'))),
                          Switch(
                              value: game.useTypes,
                              onChanged: game.setUseTypes),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (game.useTypes)
                      for (var seat = 1; seat < 6; seat++) ...[
                        SizedBox(
                          height: 40,
                          child: Row(
                            children: [
                              Portrait(seat, size: 36),
                              const SizedBox(width: 10),
                              Expanded(child: NameField(game, seat)),
                            ],
                          ),
                        ),
                        _types(seat, 64),
                        const SizedBox(height: 8),
                      ]
                    else
                      SeatsTable(game, tall: true),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: _sitDown(context),
            ),
          ],
        ),
        SettingsButton(game, updater),
      ],
    );
  }

  Widget _title(TextTheme text) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(game.heroNamed ? game.nameOf(hero) : 'Rekrab',
            maxLines: 1, style: text.displayLarge),
      );

  Widget _bankroll(TextStyle style) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          children: [
            Text(short(game.stack), style: style),
            if (game.canRekrab) ...[
              const SizedBox(width: 12),
              CrabButton(
                  label: t('Refill chips'),
                  caption: t('Back to {}', [bankroll]),
                  onPressed: game.rekrab),
            ],
          ],
        ),
      );

  List<Widget> _typesHelp(BuildContext context) => [
        if (game.useTypes)
          IconButton(
            color: mist,
            onPressed: () => openTypes(context),
            icon: Icon(Icons.help_outline, semanticLabel: t('Player types')),
          ),
      ];

  List<Widget> _reset() => [
        if (game.useTypes && game.lineupChanged)
          TextButton(onPressed: game.resetLineup, child: Text(t('Reset'))),
      ];

  Widget _you(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title(text),
        if (game.nets.isNotEmpty) ...[
          const SizedBox(height: 20),
          WinningsChart(game.nets, rekrabs: game.rekrabs),
        ],
        const Spacer(),
        const Text('Bankroll'),
        _bankroll(text.displayLarge!.copyWith(fontWeight: FontWeight.w300)),
        const Spacer(),
        _history(context),
        _install(),
      ],
    );
  }

  /// Only there while the browser offers it.
  Widget _install() => ValueListenableBuilder(
        valueListenable: canInstall,
        builder: (context, can, _) => can
            ? Container(
                width: double.infinity,
                padding: const EdgeInsets.only(top: 12),
                child: _button(t('Install'), install),
              )
            : const SizedBox.shrink(),
      );

  Widget _history(BuildContext context) => Row(
          children: [
            Expanded(
              child: _button(t('Review'),
                  game.history.isEmpty ? null : () => openReview(context, game)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _button(t('Stats'),
                  game.history.isEmpty ? null : () => openStats(context, game)),
            ),
          ],
        );

  Widget _button(String label, VoidCallback? onPressed) => OutlinedButton(
        style: OutlinedButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 6)),
        onPressed: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(label, maxLines: 1),
        ),
      );

  Widget _tableSetup(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 36,
          child: Row(
            children: [
              Expanded(child: Text('Stakes', style: text.headlineSmall)),
              if (updater case final updater? when updater.newVersion != null)
                UpdateButton(updater),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (var i = 0; i < allStakes.length; i++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                      right: i < allStakes.length - 1 ? 12 : 0),
                  child: _stakes(context, i),
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 48,
          child: Row(
            children: [
              Text(t('Opponents'), maxLines: 1, style: text.headlineSmall),
              ..._typesHelp(context),
              const Spacer(),
              ..._reset(),
              const SizedBox(width: 12),
              MergeSemantics(
                child: Row(
                  children: [
                    Text(t('Opponent types')),
                    const SizedBox(width: 8),
                    Switch(
                        value: game.useTypes, onChanged: game.setUseTypes),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (game.useTypes)
          for (var seat = 1; seat < 6; seat++) _opponent(context, seat)
        else
          SeatsTable(game),
        const Spacer(),
        _sitDown(context),
      ],
    );
  }

  Widget _sitDown(BuildContext context) => SizedBox(
          width: double.infinity,
          height: 60,
          child: FilledButton(
            onPressed: game.stack == 0 || (updater?.closing ?? false)
                ? null
                : () {
                    game.sitDown();
                    Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) =>
                                TableScreen(game: game, updater: updater)));
                  },
            child: Text(
              game.stack == 0
                  ? t('Out of chips')
                  : t('Sit down at {} with {}',
                      [game.stakes.name, game.fullBuyIn]),
              style: const TextStyle(fontSize: 20),
            ),
          ),
        );

  Widget _stakes(BuildContext context, int index) {
    final stakes = allStakes[index];
    final selected = index == game.stakesIndex;
    final (hands, net) = game.results[stakes.name] ?? (0, 0);
    final color = selected ? ink : foam;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? foam : panel,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => game.setStakes(index),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(stakes.name,
                    style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        color: color)),
                Text('Buy-in ${stakes.buyIn}',
                    style: TextStyle(fontSize: 13, color: selected ? ink : mist)),
                const SizedBox(height: 10),
                Text(
                    hands == 0
                        ? handCount(0)
                        : netIn(signed(net), hands),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: selected ? ink : mist)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _opponent(BuildContext context, int seat) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            const SizedBox(height: 48),
            Portrait(seat, size: 40),
            const SizedBox(width: 12),
            Expanded(child: NameField(game, seat)),
            _types(seat, 76),
          ],
        ),
      );

  Widget _types(int seat, double labels) => SegmentedButton<PlayerType>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            foregroundColor: foam,
            selectedForegroundColor: ink,
            selectedBackgroundColor: typeColor(game.types[seat]!),
            side: const BorderSide(color: line),
          padding: labels < 76 ? EdgeInsets.zero : null,
          ),
          segments: [
            for (final type in PlayerType.values)
              ButtonSegment(
                value: type,
                label: SizedBox(
                    width: labels,
                    child: Text(typeName(type),
                        maxLines: 1,
                      textAlign: TextAlign.center)),
              ),
          ],
          selected: {game.types[seat]!},
          onSelectionChanged: (s) => game.setType(seat, s.first),
        );
}
