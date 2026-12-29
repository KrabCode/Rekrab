import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/ui/playing_card.dart';
import 'package:rekrab/ui/table_screen.dart';
import 'package:rekrab/ui/theme.dart';

import 'lineup.dart';

void main() {
  testWidgets('a win by folding names the folder and hides the cards',
      (tester) async {
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
    await tester.runAsync(() => (FontLoader('Bahnschrift')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load());
    var found = false;
    for (var seed = 0; seed < 40 && !found; seed++) {
      final game = Game(random: Random(seed))
        ..setUseTypes(true)
        ..setAllTypes(PlayerType.nit)
        ..setGradeLive(false);
      await tester.pumpWidget(MaterialApp(
          key: ValueKey(seed),
          theme: buildTheme(),
          home: TableScreen(game: game)));
      game.sitDown();
      while (game.handRunning) {
        await tester.pump(const Duration(milliseconds: 200));
        if (!game.heroToAct) continue;
        final h = game.hand!;
        game.act(h.canRaise(hero)
            ? PlayerAction.raise(h.maxRaiseTo(hero))
            : const PlayerAction.call());
      }
      await tester.pump();
      final h = game.hand!;
      final folder = h.lastFolder;
      if (folder != null && folder != hero) {
        found = true;
        final hole = h.seats[folder].hole;
        for (final card in hole) {
          expect(
              find.byWidgetPredicate((w) => w is PlayingCard && w.card == card),
              findsNothing);
        }
        expect(find.textContaining('${playerNames[folder]} folds'),
            findsOneWidget);
      }
      game.leave();
      await tester.pump(const Duration(seconds: 6));
    }
    expect(found, isTrue);
  });
}
