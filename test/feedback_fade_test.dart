import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/ui/table_screen.dart';
import 'package:rekrab/ui/theme.dart';

import 'lineup.dart';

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

  testWidgets('an opponent thinks until the grade has been read',
      (tester) async {
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
    await tester.runAsync(() => (FontLoader('Bahnschrift')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load());
    const decision = Decision(
      street: Street.preflop,
      board: [],
      pot: 10,
      toCall: 5,
      chosen: 'Raise to 500',
      best: 'Raise to 500',
      grade: Grade.good,
      reason: 'Test reason',
    );
    final graded = Completer<Decision>();
    final game =
        Game(random: Random(1), grader: (_, __, ___, ____) => graded.future)
          ..setResultPause(10);
    await tester.pumpWidget(MaterialApp(
        theme: buildTheme(), home: TableScreen(game: game)));
    game.sitDown();
    while (!game.heroToAct) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    game.act(PlayerAction.raise(game.hand!.maxRaiseTo(hero)));
    Future<void> wait(int seconds) async {
      for (var i = 0; i < seconds * 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await wait(20);
    expect(game.handRunning, isTrue);
    expect(find.text('Grading'), findsOneWidget);
    graded.complete(decision);
    await wait(9);
    expect(game.handRunning, isTrue);
    expect(find.text('Test reason'), findsOneWidget);
    await wait(12);
    expect(game.handRunning, isFalse);
    expect(find.text('Test reason'), findsNothing);
    game.leave();
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a hand plays on after a fold while its grade stays up',
      (tester) async {
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
    await tester.runAsync(() => (FontLoader('Bahnschrift')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load());
    final game = Game(
        random: Random(1),
        grader: (_, __, ___, ____) async => const Decision(
              street: Street.preflop,
              board: [],
              pot: 10,
              toCall: 5,
              chosen: 'Fold',
              best: 'Fold',
              grade: Grade.good,
              reason: 'Test reason',
            ))
      ..setResultPause(60);
    await tester.pumpWidget(MaterialApp(
        theme: buildTheme(), home: TableScreen(game: game)));
    game.sitDown();
    while (!game.heroToAct) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    game.act(const PlayerAction.fold());
    var waited = 0;
    while (game.handRunning) {
      await tester.pump(const Duration(milliseconds: 100));
      waited++;
    }
    expect(waited, lessThan(400));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Test reason'), findsOneWidget);
    await tester.pump(const Duration(seconds: 60));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Test reason'), findsNothing);
    expect(find.text('Preflop'), findsOneWidget);
    game.leave();
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a held grade stops a folded hand and the next deal',
      (tester) async {
    final game = Game(
        random: Random(1),
        grader: (_, __, ___, ____) async => const Decision(
              street: Street.preflop,
              board: [],
              pot: 10,
              toCall: 5,
              chosen: 'Fold',
              best: 'Fold',
              grade: Grade.good,
              reason: 'Test reason',
            ))
      ..setAutoDeal(true)
      ..setResultPause(5);
    await tester.pumpWidget(MaterialApp(
        theme: buildTheme(), home: TableScreen(game: game)));
    Future<void> wait(int seconds) async {
      for (var i = 0; i < seconds * 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    for (final skip in [false, true]) {
      game
        ..setSkipFolded(skip)
        ..sitDown();
      while (!game.heroToAct) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      game.act(const PlayerAction.fold());
      await wait(1);
      final hand = game.hand!;
      game.hold(game.decisions.last);
      await wait(60);
      expect(game.hand, same(hand));
      expect(find.text('Test reason'), findsOneWidget);
      // Held again before the table went on.
      game
        ..release()
        ..hold(game.decisions.last);
      await wait(60);
      expect(game.hand, same(hand));
      game.release();
      var waited = 0;
      while (identical(game.hand, hand)) {
        await wait(1);
        expect(++waited, lessThan(60));
      }
      game.leave();
      await wait(20);
    }
  });

  testWidgets('a queued action waits until the last grade has been read',
      (tester) async {
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
    await tester.runAsync(() => (FontLoader('Bahnschrift')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load());
    var graded = 0;
    final game = Game(
        random: Random(1),
        grader: (_, __, ___, ____) async => Decision(
              street: Street.preflop,
              board: const [],
              pot: 10,
              toCall: 5,
              chosen: 'Call 5',
              best: 'Call 5',
              grade: Grade.good,
              reason: 'Reason ${++graded}',
            ))
      ..setUseTypes(true)
      ..setAllTypes(PlayerType.station)
      ..setResultPause(60);
    await tester.pumpWidget(MaterialApp(
        theme: buildTheme(), home: TableScreen(game: game)));

    /// Calls, then has another call queued when the turn comes back.
    Future<void> hold() async {
      game.sitDown();
      while (true) {
        await tester.pump(const Duration(milliseconds: 100));
        if (game.heroToAct && game.queued != null) return;
        if (!game.handRunning) {
          game.deal();
        } else if (game.heroToAct) {
          game.act(const PlayerAction.call());
        } else if (game.reading && game.canQueue && game.queued == null) {
          game.choose(const PlayerAction.call());
        }
      }
    }

    int acted() => game.hand!.events
        .where((e) => e.seat == hero && e.kind != EventKind.blind)
        .length;

    await hold();
    final before = acted();
    await tester.pump(const Duration(seconds: 1));
    expect(acted(), before);
    expect(find.text('Reason $graded'), findsOneWidget);
    expect(find.textContaining('(undo)'), findsOneWidget);
    while (game.reading) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump();
    expect(acted(), before + 1);
    game.leave();
    await tester.pump(const Duration(seconds: 65));

    // Undone, the turn is an ordinary one, and only one action is played.
    await hold();
    final again = acted();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.pump();
    expect(game.queued, isNull);
    expect(game.heroToAct, isTrue);
    expect(acted(), again);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    expect(acted(), again + 1);
    game.leave();
    await tester.pump(const Duration(seconds: 65));
  });
}
