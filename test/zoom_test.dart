import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/main.dart';

void main() {
  late Game game;

  Future<void> open(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    game = Game(
        random: Random(2),
        grader: (view, action, types, random) async =>
            review(view, action, types, random, rollouts: 5));
    await tester.pumpWidget(RekrabApp(game: game));
  }

  Future<void> ctrl(WidgetTester tester, LogicalKeyboardKey key,
      {PhysicalKeyboardKey? at}) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(key, physicalKey: at);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  double titleHeight(WidgetTester tester) =>
      tester.getRect(find.text('Rekrab')).height;

  testWidgets('keys zoom in, out and back', (tester) async {
    await open(tester);
    final normal = titleHeight(tester);
    await ctrl(tester, LogicalKeyboardKey.equal);
    expect(game.zoom, 1.1);
    expect(titleHeight(tester), closeTo(normal * 1.1, .5));
    await ctrl(tester, LogicalKeyboardKey.numpadAdd);
    expect(game.zoom, 1.25);
    await ctrl(tester, LogicalKeyboardKey.digit0);
    expect(game.zoom, 1);
    await ctrl(tester, LogicalKeyboardKey.minus);
    expect(titleHeight(tester), closeTo(normal * .9, .5));
    // Some layouts print a letter where the US one has 0.
    await ctrl(tester, LogicalKeyboardKey.keyE,
        at: PhysicalKeyboardKey.digit0);
    expect(game.zoom, 1);
    for (var i = 0; i < 20; i++) {
      await ctrl(tester, LogicalKeyboardKey.equal);
    }
    expect(game.zoom, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scroll zooms only with ctrl, and pans when zoomed in',
      (tester) async {
    await open(tester);
    final mouse = TestPointer(1, PointerDeviceKind.mouse)
      ..hover(const Offset(640, 360));
    Future<void> scroll(double dy) async {
      await tester.sendEventToBinding(mouse.scroll(Offset(0, dy)));
      await tester.pumpAndSettle();
    }

    await scroll(-50);
    expect(game.zoom, 1);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await scroll(-50);
    await scroll(-50);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(game.zoom, 1.25);
    final before = tester.getTopLeft(find.text('Rekrab')).dy;
    await scroll(40);
    expect(game.zoom, 1.25);
    expect(tester.getTopLeft(find.text('Rekrab')).dy, before - 40);
  });

  testWidgets('works at the table without touching the hand', (tester) async {
    await open(tester);
    await tester.tap(find.textContaining('Sit down'));
    await tester.pump(const Duration(seconds: 1));
    await ctrl(tester, LogicalKeyboardKey.equal);
    expect(game.zoom, 1.1);
    await tester.ensureVisible(find.text('Leave table'));
    await tester.pump();
    await tester.tap(find.text('Leave table'));
    await tester.pumpAndSettle();
    if (find.byType(AlertDialog).evaluate().isNotEmpty) {
      await tester.tap(find.widgetWithText(FilledButton, 'Leave table'));
    }
    await tester.pumpAndSettle();
    expect(find.text('Stakes'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });
}
