import 'dart:io';
import 'dart:math';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/ui/chips.dart';
import 'package:rekrab/ui/table_screen.dart';
import 'package:rekrab/ui/theme.dart';

void main() {
  Finder chips() => find.descendant(
      of: find.byType(RefillSlide), matching: find.byType(PokerChip));

  testWidgets('chips slide in once when the hero refills', (tester) async {
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
    await tester.runAsync(() => (FontLoader('Bahnschrift')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load());
    var sounds = 0;
    final game = Game(random: Random(1), onRefill: () => sounds++)
      ..setGradeLive(false)
      ..stack = 1400
      ..sitDown();
    await tester.pumpWidget(
        MaterialApp(theme: buildTheme(), home: TableScreen(game: game)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(chips(), findsNothing);

    while (game.handRunning) {
      if (game.heroToAct) game.act(const PlayerAction.fold());
      if (game.heroToAct) game.act(const PlayerAction.call());
      await tester.pump(const Duration(milliseconds: 200));
    }
    game
      ..tableStack = 120
      ..rebuy();
    expect(game.refills, {hero: 880});
    expect(sounds, 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(chips(), findsWidgets);
    if (Platform.environment['REKRAB_SHOTS'] case final shots?) {
      await tester.runAsync(() async {
        final view = tester.renderObject<RenderRepaintBoundary>(
            find.byType(RepaintBoundary).first);
        final png = await (await view.toImage())
            .toByteData(format: ImageByteFormat.png);
        File('$shots/14_refill.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
    await tester.pump(const Duration(seconds: 1));
    expect(chips(), findsNothing);
    game.setSpeed(2);
    await tester.pump(const Duration(milliseconds: 100));
    expect(chips(), findsNothing);
    expect(sounds, 1);
    game.leave();
    await tester.pump(const Duration(seconds: 6));
  });

  test('bots only show a refill after losing everything', () async {
    var sounds = 0, shown = 0, quiet = 0;
    final game = Game(random: Random(3), pace: 0, onRefill: () => sounds++)
      ..setGradeLive(false)
      ..sitDown();
    for (var n = 0; n < 150; n++) {
      while (game.handRunning) {
        if (game.heroToAct) {
          game.act(game.hand!.toCall(hero) > 0
              ? const PlayerAction.fold()
              : const PlayerAction.call());
        }
        await Future<void>.delayed(Duration.zero);
      }
      final broke = {
        for (final (i, s) in game.hand!.seats.indexed)
          if (i != hero && s.stack == 0) i: game.stakes.buyIn
      };
      final before = sounds;
      game
        ..rekrab()
        ..rebuy();
      final own = sounds - before;
      game.deal();
      expect(sounds, before + own + (broke.isEmpty ? 0 : 1));
      if (broke.isEmpty) {
        quiet++;
      } else {
        shown++;
        expect(game.refills, broke);
      }
    }
    expect(shown, greaterThan(0));
    expect(quiet, greaterThan(shown));
    game.leave();
    game.sitDown();
    expect(game.refills, isEmpty);
    game.leave();
  });
}
