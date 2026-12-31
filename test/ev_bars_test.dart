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
import 'package:rekrab/ui/ev_bars.dart';
import 'package:rekrab/ui/table_screen.dart';
import 'package:rekrab/ui/theme.dart';

import 'portraits.dart';

void main() {
  for (final (name, size) in const [
    ('wide', Size(1280, 720)),
    ('small', Size(360, 600)),
    ('pixel', Size(412, 785)),
    ('sideways', Size(785, 412)),
  ]) {
    testWidgets('the values show with the grade, $name', (tester) async {
      final font =
          File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
      await tester.runAsync(() => (FontLoader('Bahnschrift')
            ..addFont(Future.value(ByteData.sublistView(font))))
          .load());
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final game = Game(
          random: Random(1),
          grader: (view, _, __, ___) async => const Decision(
                street: Street.flop,
                board: [],
                pot: 40,
                toCall: 15,
                chosen: 'Raise to 17000',
                best: 'Raise to 133',
                grade: Grade.mistake,
                reason: "46% equity, 27% needed to call. Villain's later bets "
                    'cost more than a call wins. Raising gets enough folds.',
                options: [
                  OptionValue('Fold', 0),
                  OptionValue('Call 15', -22),
                  OptionValue('Raise to 133', 30),
                  OptionValue('Raise to 152', -130),
                  OptionValue('Raise to 17000', -9244),
                ],
              ));
      await tester.pumpWidget(RepaintBoundary(
          key: const ValueKey('shot'),
          child: MaterialApp(
              theme: buildTheme(), home: TableScreen(game: game))));
      game.sitDown();
      while (!game.heroToAct) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(EvBars), findsNothing);
      game.act(const PlayerAction.call());
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final bars = tester.getRect(find.byType(EvBars));
      final text = tester.getRect(find.textContaining('46% equity'));
      expect(bars.overlaps(text), isFalse);
      for (final cut in ['Raise to 17000', '-9244']) {
        final whole = tester.renderObject<RenderParagraph>(find.descendant(
            of: find.byType(EvBars), matching: find.text(cut)));
        expect(whole.size.width,
            greaterThanOrEqualTo(whole.getMaxIntrinsicWidth(double.infinity)));
      }
      final paragraph = tester
          .renderObject<RenderParagraph>(find.textContaining('46% equity'));
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(
          paragraph.size.height,
          greaterThanOrEqualTo(
              paragraph.getMaxIntrinsicHeight(paragraph.size.width)));
      expect((Offset.zero & size).expandToInclude(bars), Offset.zero & size);
      for (final slider in find.byType(Slider).evaluate()) {
        final at = tester.getRect(find.byWidget(slider.widget));
        expect(bars.overlaps(at), isFalse);
      }
      final hand = game.hand!, before = hand.events.length;
      await tester.tap(find.byType(EvBars), warnIfMissed: false);
      await tester.pump();
      expect(find.byKey(const ValueKey('held')),
          findsNWidgets(size.width > size.height ? 2 : 1));
      for (var i = 0; i < 600; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(hand.events.length, before);
      expect(hand.finished, isFalse);
      expect(find.textContaining('46% equity'), findsOneWidget);
      if (Platform.environment['REKRAB_SHOTS'] case final shots?) {
        await loadPortraits(tester);
        await tester.pump();
        final view = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('shot')));
        await tester.runAsync(() async {
          final image = await view.toImage(pixelRatio: size.width > 1000 ? 1 : 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$shots/80_ev_$name.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        });
      }
      await tester.tap(find.textContaining('46% equity'));
      await tester.pump();
      expect(game.held, isNull);
      await tester.tap(find.textContaining('46% equity'));
      await tester.pump();
      expect(game.held, isNotNull);
      await tester.tapAt(size.center(Offset.zero));
      await tester.pump();
      expect(game.held, isNull);
      expect(find.byKey(const ValueKey('held')), findsNothing);
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(hand.events.length > before || hand.finished || game.heroToAct, isTrue);
      game.leave();
      await tester.pump(const Duration(seconds: 5));
    });
  }
}
