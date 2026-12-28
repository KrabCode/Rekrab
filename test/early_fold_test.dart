import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/game.dart';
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
        expect(game.queued?.to, 20);
        expect(find.text('Raise to 20 (undo)'), findsOneWidget);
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
        await tester.tap(find.text('Raise to 25 (R)'));
        await tester.pump();
        expect(game.queued?.to, 25);

        while (h.currentBet == 5 && !h.finished && !game.heroToAct) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        final mine = h.events.where((e) => e.seat == hero && e.kind != EventKind.blind);
        if (mine.isNotEmpty) {
          played++;
          expect(mine.single.to, 25);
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
        while (h.currentBet == 5 && !h.finished && !game.heroToAct) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pump();
        if (game.heroToAct && h.currentBet == 5) {
          kept++;
          expect(find.text('Raise to 25 (R)'), findsOneWidget);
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
}
