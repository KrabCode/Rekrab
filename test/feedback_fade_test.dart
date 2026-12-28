import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/ui/table_screen.dart';
import 'package:rekrab/ui/theme.dart';

void main() {
  testWidgets('a grade fades in over "Grading"', (tester) async {
    // The default test font is too tall for the cards.
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
    await tester.runAsync(() => (FontLoader('Bahnschrift')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load());
    final graded = Completer<Decision>();
    final game = Game(
        random: Random(1), grader: (_, __, ___, ____) => graded.future);
    await tester.pumpWidget(MaterialApp(
        theme: buildTheme(), home: TableScreen(game: game)));
    game.sitDown();
    while (!game.heroToAct) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    final street = game.hand!.street;
    game.act(const PlayerAction.call());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Grading'), findsOneWidget);

    graded.complete(Decision(
      street: street,
      board: const [],
      pot: 10,
      toCall: 5,
      chosen: 'Call 5',
      best: 'Call 5',
      grade: Grade.good,
      reason: 'Test reason',
    ));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 50));
    double opacity(String text) => tester
        .widget<FadeTransition>(find
            .ancestor(
                of: find.text(text), matching: find.byType(FadeTransition))
            .first)
        .opacity
        .value;
    expect(find.text('Grading'), findsNothing);
    expect(opacity('Test reason'), inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 500));
    expect(opacity('Test reason'), 1);

    game.leave();
    await tester.pump(const Duration(seconds: 5));
  });
}
