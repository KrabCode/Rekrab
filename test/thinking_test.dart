import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/ui/table_screen.dart';
import 'package:rekrab/ui/theme.dart';
import 'package:rekrab/ui/thinking.dart';

void main() {
  testWidgets('names slide past while "is thinking" stays put', (tester) async {
    Future<void> show(String? name) => tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Align(
                alignment: Alignment.centerRight, child: Thinking(name)))));
    double top(String text) => tester.getTopLeft(find.text(text)).dy;

    await show('Finn');
    final still = tester.getRect(find.text('is thinking'));
    final rest = top('Finn');
    expect(rest, still.top);

    await show('Marlow');
    await tester.pump(const Duration(milliseconds: 125));
    expect(top('Finn'), lessThan(rest));
    expect(top('Marlow'), greaterThan(rest));
    expect(tester.getRect(find.text('is thinking')), still);

    await tester.pumpAndSettle();
    expect(find.text('Finn'), findsNothing);
    expect(top('Marlow'), rest);
    expect(tester.getRect(find.text('is thinking')), still);

    await show(null);
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity,
        0);
  });

  testWidgets('names slide at the table while players act', (tester) async {
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
    await tester.runAsync(() => (FontLoader('Bahnschrift')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load());
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = Game(random: Random(5));
    await tester.pumpWidget(
        MaterialApp(theme: buildTheme(), home: TableScreen(game: game)));
    game.sitDown();
    await tester.pump();
    final still = tester.getRect(find.text('is thinking'));
    expect(still.center.dy, closeTo(573, 2));
    expect(still.right, closeTo(1280 - 28, 1));
    var turns = 0, slides = 0;
    var seat = game.hand!.toAct;
    while (!game.heroToAct) {
      await tester.pump(const Duration(milliseconds: 20));
      if (game.hand!.toAct == seat || game.heroToAct) continue;
      seat = game.hand!.toAct;
      turns++;
      await tester.pump(const Duration(milliseconds: 120));
      final names = find.descendant(
          of: find.descendant(
              of: find.byType(Thinking),
              matching: find.byType(AnimatedSwitcher)),
          matching: find.byType(Text));
      if (names.evaluate().length == 2) slides++;
      expect(tester.getRect(find.text('is thinking')), still);
    }
    expect(turns, greaterThan(1));
    expect(slides, turns);
    game.leave();
    await tester.pump(const Duration(seconds: 5));
  });
}
