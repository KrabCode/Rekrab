import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/game/hand_record.dart';
import 'package:rekrab/ui/hand_bricks.dart';
import 'package:rekrab/ui/playing_card.dart';
import 'package:rekrab/ui/reveal_card.dart';
import 'package:rekrab/ui/table_screen.dart';
import 'package:rekrab/ui/theme.dart';

void main() {
  testWidgets('a card turns over in place, once', (tester) async {
    Future<void> show() => tester.pumpWidget(
        const MaterialApp(home: Center(child: RevealCard(7, width: 62))));
    int? face() => tester.widget<PlayingCard>(find.byType(PlayingCard)).card;

    await show();
    final still = tester.getRect(find.byType(RevealCard));
    await tester.pump(const Duration(milliseconds: 80));
    expect(face(), isNull);
    expect(tester.getRect(find.byType(RevealCard)), still);
    await tester.pump(const Duration(milliseconds: 160));
    expect(face(), 7);
    await tester.pumpAndSettle();
    await show();
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.getRect(find.byType(PlayingCard)), still);
  });

  testWidgets('every grade lights up the bottom bar', (tester) async {
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
    await tester.runAsync(() => (FontLoader('Bahnschrift')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load());
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<void> shot(String name) async {
      expect(tester.takeException(), isNull);
      final shots = Platform.environment['REKRAB_SHOTS'];
      if (shots == null) return;
      final view = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('shot')));
      await tester.runAsync(() async {
        final png = await (await view.toImage())
            .toByteData(format: ui.ImageByteFormat.png);
        File('$shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    for (final grade in Grade.values) {
      final game = Game(
          random: Random(1),
          grader: (view, action, types, random) async => Decision(
                street: Street.preflop,
                board: const [],
                pot: 10,
                toCall: 5,
                chosen: 'Call 5',
                best: 'Raise to 15',
                grade: grade,
                reason: 'Test reason. ' * 30,
              ));
      await tester.pumpWidget(RepaintBoundary(
          key: const ValueKey('shot'),
          child: MaterialApp(
              key: ValueKey(grade),
              theme: buildTheme(),
              home: TableScreen(game: game))));
      game.sitDown();
      while (!game.heroToAct) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      game.act(const PlayerAction.call());
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      if (grade == Grade.blunder) await shot('24_glow_running');
      await tester.pump(const Duration(milliseconds: 300));
      await shot('25_glow_${grade.name}');
      await tester.pump(const Duration(milliseconds: 1500));
      if (grade == Grade.mistake) await shot('26_glow_held');
      if (grade == Grade.good) {
        while (game.hand!.board.isEmpty) {
          if (game.heroToAct) game.act(const PlayerAction.call());
          await tester.pump(const Duration(milliseconds: 20));
        }
        await tester.pump(const Duration(milliseconds: 200));
        await shot('23_flop_turning');
      }
      game.leave();
      await tester.pump(const Duration(seconds: 5));
    }
  });

  testWidgets('the light waits for the grade to get its colour',
      (tester) async {
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
    await tester.runAsync(() => (FontLoader('Bahnschrift')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load());
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final graded = Completer<Decision>();
    final game =
        Game(random: Random(1), grader: (_, __, ___, ____) => graded.future);
    await tester.pumpWidget(RepaintBoundary(
        key: const ValueKey('shot'),
        child:
            MaterialApp(theme: buildTheme(), home: TableScreen(game: game))));

    /// Red minus green on the bar's edge, and its brightness.
    Future<(int, int)> edge(String name) async {
      final view = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('shot')));
      return (await tester.runAsync(() async {
        final image = await view.toImage();
        if (Platform.environment['REKRAB_SHOTS'] case final shots?) {
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
        }
        final data = (await image.toByteData())!;
        const at = (552 * 1280 + 100) * 4;
        final red = data.getUint8(at), green = data.getUint8(at + 1);
        return (red - green, red + green);
      }))!;
    }

    game.sitDown();
    while (!game.heroToAct) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final (_, dark) = await edge('28_dark');
    game.act(const PlayerAction.call());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    final (neutral, lit) = await edge('29_glow_waiting');
    expect(lit, greaterThan(dark + 60));
    expect(neutral, lessThan(10));
    await tester.pump(const Duration(milliseconds: 1500));
    expect((await edge('29_glow_waiting')).$2, lit);

    graded.complete(const Decision(
      street: Street.preflop,
      board: [],
      pot: 10,
      toCall: 5,
      chosen: 'Call 5',
      best: 'Fold',
      grade: Grade.blunder,
      reason: 'Test reason',
    ));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final (red, bright) = await edge('30_glow_resolved');
    expect(red, greaterThan(50));
    await tester.pump(const Duration(milliseconds: 1500));
    final (tint, faded) = await edge('31_glow_faded');
    expect(tint, greaterThan(10));
    expect(faded, inExclusiveRange(dark, bright));
    game.leave();
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('bricks show the last five hands by their worst grade',
      (tester) async {
    HandRecord hand(int number, List<Grade> grades) => HandRecord(
          number: number,
          date: DateTime(2026),
          stakes: '2/5',
          position: 'BB',
          hole: const [1, 0],
          board: const [],
          net: number,
          log: const [],
          decisions: [
            for (final g in grades)
              Decision(
                  street: Street.preflop,
                  board: const [],
                  pot: 7,
                  toCall: 5,
                  chosen: 'Fold',
                  best: 'Fold',
                  grade: g,
                  reason: '')
          ],
        );
    final history = [
      hand(6, []),
      hand(5, [Grade.good]),
      hand(4, [Grade.good, Grade.blunder, Grade.close]),
      hand(3, [Grade.mistake]),
      hand(2, [Grade.close]),
      hand(1, [Grade.good]),
    ];
    HandRecord? opened;
    await tester.pumpWidget(MaterialApp(
        home: Material(
            child: HandBricks(history,
                playing: true, onOpen: (h) => opened = h))));
    final colors = [
      for (final box in tester
          .widgetList<AnimatedContainer>(find.byType(AnimatedContainer)))
        (box.decoration! as BoxDecoration).color
    ];
    Color of(Grade g) => Color.lerp(background, gradeColor(g), .8)!;
    expect(colors, [
      of(Grade.close),
      of(Grade.mistake),
      of(Grade.blunder),
      of(Grade.good),
      raised,
      line,
    ]);
    await tester.tap(find.text('+4'));
    expect(opened, history[2]);
  });

  testWidgets('the result sits in the middle of its brick', (tester) async {
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
    await tester.runAsync(() => (FontLoader('Bahnschrift')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load());
    for (final net in [18, -5, 0, -1234]) {
      final hand = HandRecord(
        number: 1,
        date: DateTime(2026),
        stakes: '2/5',
        position: 'BB',
        hole: const [1, 0],
        board: const [],
        net: net,
        log: const [],
        decisions: const [],
      );
      await tester.pumpWidget(MaterialApp(
          theme: buildTheme(),
          home: Center(
              child: RepaintBoundary(
                  key: const ValueKey('shot'),
                  child: Material(
                      child: HandBricks([hand],
                          playing: false, onOpen: (_) {}))))));
      await tester.pumpAndSettle();
      const scale = 8;
      final view = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('shot')));
      final (ink, size) = (await tester.runAsync(() async {
        final image = await view.toImage(pixelRatio: scale.toDouble());
        final data = (await image.toByteData())!;
        var box = Rect.zero;
        for (var y = 0; y < image.height; y++) {
          for (var x = 0; x < image.width; x++) {
            // The text is by far the brightest thing there.
            if (data.getUint8((y * image.width + x) * 4) < 150) continue;
            final dot = Rect.fromLTWH(x / scale, y / scale, 1 / scale, 1 / scale);
            box = box.isEmpty ? dot : box.expandToInclude(dot);
          }
        }
        return (box, view.size);
      }))!;
      final off = ink.center - size.center(Offset.zero);
      expect(off.distance, lessThan(.6), reason: '$net is off by $off');
    }
  });
}
