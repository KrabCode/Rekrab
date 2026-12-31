import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/ui/action_bar.dart';
import 'package:rekrab/ui/table_screen.dart';
import 'package:rekrab/ui/theme.dart';

void main() {
  testWidgets('a fold can be queued before the flop', (tester) async {
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
    await tester.runAsync(() => (FontLoader('Bahnschrift')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load());
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = Game(random: Random(5))..setGradeLive(false);
    await tester.pumpWidget(RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(theme: buildTheme(), home: TableScreen(game: game))));
    game.sitDown();
    await tester.pump();
    expect(game.canQueue, isTrue);
    final early = tester.getRect(find.text('Fold (F)'));

    await tester.tap(find.text('Fold (F)'));
    await tester.pump();
    expect(game.queued?.move, Move.fold);
    expect(game.heroFolded, isFalse);
    final shots = Platform.environment['REKRAB_SHOTS'];
    if (shots != null) {
      await tester.pump(const Duration(milliseconds: 250));
      final view = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('shot')));
      await tester.runAsync(() async {
        final png = await (await view.toImage())
            .toByteData(format: ui.ImageByteFormat.png);
        File('$shots/22_early_fold.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
    await tester.tap(find.text('Fold (undo)'));
    await tester.pump();
    expect(game.queued, isNull);

    while (!game.heroToAct) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump();
    expect(tester.getRect(find.text('Fold (F)')).center.dx,
        closeTo(early.center.dx, 1));
    expect(tester.getRect(find.text('Fold (F)')).center.dy,
        closeTo(early.center.dy, 1));
    game.leave();
    await tester.pump(const Duration(seconds: 5));

    game.sitDown();
    while (!game.canQueue || game.hand!.toCall(hero) == 0) {
      expect(game.heroToAct, isFalse);
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    expect(game.queued?.move, Move.fold);
    while (!game.heroFolded) {
      expect(game.heroToAct, isFalse);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(game.hand!.events.where((e) => e.seat == hero).last.kind,
        EventKind.fold);
    game.leave();
    await tester.pump(const Duration(seconds: 5));
    await tester.runAsync(() => game.graded);
  });

  testWidgets('a raise can be sized and queued while waiting', (tester) async {
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
    await tester.runAsync(() => (FontLoader('Bahnschrift')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load());
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var played = 0, kept = 0, dropped = 0;
    for (var seed = 0; seed < 30; seed++) {
      final game = Game(random: Random(seed))..setGradeLive(false);
      await tester.pumpWidget(MaterialApp(
          key: ValueKey(seed),
          theme: buildTheme(),
          home: TableScreen(game: game)));
      game.sitDown();
      await tester.pump();
      if (game.canQueue) {
        final h = game.hand!;
        await tester.tap(find.text('4 BB'));
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
        await tester.pump();
        expect(game.queued?.to, 40);
        expect(find.text('Raise to 40 (undo)'), findsOneWidget);
        if (Platform.environment['REKRAB_SHOTS'] case final shots?) {
          await tester.pump(const Duration(milliseconds: 200));
          await tester.runAsync(() async {
            final view = tester.renderObject<RenderRepaintBoundary>(
                find.byType(RepaintBoundary).first);
            final png = await (await view.toImage())
                .toByteData(format: ui.ImageByteFormat.png);
            File('$shots/27_queued_raise.png')
                .writeAsBytesSync(png!.buffer.asUint8List());
          });
        }

        // Another size needs choosing again.
        await tester.tap(find.byIcon(Icons.add));
        await tester.pump();
        expect(game.queued, isNull);
        await tester.tap(find.text('Raise to 50 (R)'));
        await tester.pump();
        expect(game.queued?.to, 50);

        while (h.currentBet == 10 && !h.finished && !game.heroToAct) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        final mine = h.events.where((e) => e.seat == hero && e.kind != EventKind.blind);
        if (mine.isNotEmpty) {
          played++;
          expect(mine.single.to, 50);
        } else if (!h.finished) {
          dropped++;
          expect(game.queued, isNull);
        }
      }
      game.leave();
      await tester.pump(const Duration(seconds: 6));

      // A picked size is still there once it is our turn.
      game.sitDown();
      await tester.pump();
      if (game.canQueue) {
        final h = game.hand!;
        await tester.tap(find.text('5 BB'));
        while (h.currentBet == 10 && !h.finished && !game.heroToAct) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pump();
        if (game.heroToAct && h.currentBet == 10) {
          kept++;
          expect(find.text('Raise to 50 (R)'), findsOneWidget);
        }
      }
      game.leave();
      await tester.pump(const Duration(seconds: 6));
    }
    expect(min(played, min(kept, dropped)), greaterThan(0));
  });

  test('a queued check or call never pays a new price', () async {
    var calls = 0, dropped = 0;
    for (var seed = 0; seed < 60; seed++) {
      final game = Game(random: Random(seed), pace: 0)..sitDown();
      final h = game.hand!;
      if (!game.canQueue) continue;
      final price = h.toCall(hero);
      game.choose(const PlayerAction.call());
      while (!h.finished && !game.heroToAct && h.toAct != null) {
        final mine = h.events
            .where((e) => e.seat == hero && e.kind != EventKind.blind);
        if (mine.isNotEmpty) {
          expect(mine.first.added, price);
          calls++;
          break;
        }
        await Future<void>.delayed(Duration.zero);
      }
      if (game.heroToAct) {
        expect(h.currentBet, greaterThan(5));
        dropped++;
      }
      game.leave();
    }
    expect(min(calls, dropped), greaterThan(0));
  });

  testWidgets('check/fold checks for free and folds to a bet', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var checked = 0, folded = 0;
    for (var seed = 0; seed < 60 && min(checked, folded) == 0; seed++) {
      final game = Game(random: Random(seed))..setGradeLive(false);
      await tester.pumpWidget(MaterialApp(
          key: ValueKey(seed),
          theme: buildTheme(),
          home: TableScreen(game: game)));
      game.sitDown();
      await tester.pump();
      final h = game.hand!;
      while (!h.finished && !(game.canQueue && h.toCall(hero) == 0)) {
        if (game.heroToAct) game.act(const PlayerAction.call());
        await tester.pump(const Duration(milliseconds: 100));
      }
      if (!h.finished) {
        await tester.pump();
        expect(find.text('Check/Fold (F)'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
        await tester.pump();
        expect(game.queued?.move, Move.fold);
        final before = h.events.where((e) => e.seat == hero).length;
        while (!h.finished &&
            h.events.where((e) => e.seat == hero).length == before) {
          expect(game.heroToAct, isFalse);
          await tester.pump(const Duration(milliseconds: 100));
        }
        final mine = h.events.where((e) => e.seat == hero);
        if (mine.length > before) {
          switch (mine.last.kind) {
            case EventKind.check:
              checked++;
            case EventKind.fold:
              folded++;
              expect(h.currentBet, greaterThan(0));
            default:
              fail('paid ${mine.last.kind}');
          }
        }
      }
      game.leave();
      await tester.pump(const Duration(seconds: 6));
    }
    expect(min(checked, folded), greaterThan(0));
  });

  testWidgets('the options never leave or move', (tester) async {
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
    await tester.runAsync(() => (FontLoader('Bahnschrift')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load());
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = Game(random: Random(2))
      ..setGradeLive(false)
      ..setSpeed(3);
    await tester.pumpWidget(
        MaterialApp(theme: buildTheme(), home: TableScreen(game: game)));
    game.sitDown();
    await tester.pump();
    final buttons = find.byType(ActionButton);
    List<Rect> places() => [
          for (var i = 0; i < 3; i++) tester.getRect(buttons.at(i)),
          tester.getRect(find.byType(Slider)),
        ];
    final still = places();
    final bar = tester.state(find.byType(ActionBar));
    var folded = 0, over = 0;
    for (var n = 0; n < 12; n++) {
      while (game.handRunning) {
        if (game.heroToAct) {
          final h = game.hand!;
          game.act(n.isOdd && h.toCall(hero) > 0
              ? const PlayerAction.fold()
              : const PlayerAction.call());
        }
        await tester.pump(const Duration(milliseconds: 100));
        expect(places(), still);
        expect(tester.state(find.byType(ActionBar)), same(bar));
        if (game.handRunning && game.heroFolded) {
          folded++;
          // Nothing to press once out of the hand.
          await tester.tap(buttons.at(1), warnIfMissed: false);
          await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
          expect(game.queued, isNull);
          expect(find.text('Skip to the end (Space)'), findsOneWidget);
        }
      }
      over++;
      await tester.pump(const Duration(milliseconds: 300));
      expect(places(), still);
      if (game.canRekrab) game.rekrab();
      if (game.canRebuy) game.rebuy();
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(find.text('Deal next hand (Space)'));
      await tester.pump();
    }
    expect(min(folded, over), greaterThan(0));
    game.leave();
    await tester.pump(const Duration(seconds: 6));
  });
}
