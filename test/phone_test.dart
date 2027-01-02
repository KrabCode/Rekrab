import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/browser.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/l10n.dart';
import 'package:rekrab/main.dart';
import 'package:rekrab/ui/action_bar.dart';
import 'package:rekrab/ui/hand_log.dart';
import 'package:rekrab/ui/mini_table.dart';
import 'package:rekrab/ui/tag_chip.dart';
import 'package:rekrab/ui/theme.dart';

import 'portraits.dart';

Future<void> _font(String family, List<int> bytes) => (FontLoader(family)
      ..addFont(Future.value(
          ByteData.sublistView(Uint8List.fromList(bytes)))))
    .load();

void main() {
  for (final (name, size, lang) in const [
    ('pixel', Size(412, 785), Language.en),
    ('small', Size(360, 600), Language.uk),
    ('tablet', Size(768, 1024), Language.cs),
    ('sideways', Size(862, 296), Language.cs),
  ]) {
    testWidgets('every screen fits a $name', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      canFillScreen = canInstall.value = true;
      addTearDown(() => canFillScreen = canInstall.value = false);
      addTearDown(() => language = Language.en);
      await tester.runAsync(() async {
        await _font('Bahnschrift',
            File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync());
        final icons = await rootBundle.load('fonts/MaterialIcons-Regular.otf');
        await _font('MaterialIcons', icons.buffer.asUint8List());
      });
      final tall = size.width < size.height;

      Future<void> shot(String what) async {
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull, reason: what);
        final shots = Platform.environment['REKRAB_SHOTS'];
        if (shots == null) return;
        await loadPortraits(tester);
        final view = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('shot')));
        await tester.runAsync(() async {
          final png = await (await view.toImage(pixelRatio: 2))
              .toByteData(format: ui.ImageByteFormat.png);
          File('$shots/70_${name}_$what.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        });
      }

      final game = Game(
          random: Random(4),
          grader: (view, action, types, random) async =>
              review(view, action, types, random, rollouts: 60))
        ..setUseTypes(true)
        ..setLanguage(lang);
      await tester.pumpWidget(RepaintBoundary(
          key: const ValueKey('shot'), child: RekrabApp(game: game)));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.fullscreen), findsOneWidget);
      await shot('menu_types');
      game.setUseTypes(false);
      await tester.pumpAndSettle();
      await shot('menu');

      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle(const Duration(milliseconds: 20));
      game.setUseTypes(true);
      var river = false;
      for (var n = 0; n < 40 && !(river && game.history.length > 5); n++) {
        for (var i = 0; i < 400 && game.handRunning; i++) {
          if (game.heroToAct && !game.grading) {
            if (game.hand!.board.length == 5 && !river) {
              river = true;
              await shot('river');
            }
            game.act(const PlayerAction.call());
          }
          await tester.pump(const Duration(milliseconds: 200));
        }
        if (n == 0) await shot('won');
        await tester.pump(const Duration(seconds: 5));
        if (n == 0) await shot('over');
        if (game.stack < 1000) game.rekrab();
        if (game.canRebuy) game.rebuy();
        if (!(river && game.history.length > 5)) game.deal();
      }
      expect(river, isTrue);
      game.stack = 700;
      game.setUseTypes(true);
      await shot('refill');

      expect(find.byType(TypeChip), findsNWidgets(5));

      final leave = tester.getRect(find.text(t('Leave table')));
      final open = tester.getRect(
          find.text(t(tall ? 'Review' : 'Review hands')).last);
      for (final icon in [
        Icons.fullscreen, Icons.emoji_events, Icons.settings, //
      ]) {
        final rect = tester.getRect(find.byIcon(icon));
        expect(rect.center.dy, closeTo(leave.center.dy, 1.5));
        expect(rect.left, greaterThan(open.right + 6));
      }

      // The buttons are inside the screen.
      final bar = tester.getRect(find.byType(ActionBar));
      expect((Offset.zero & size).contains(bar.bottomRight), isTrue);

      await tester.tap(find.byIcon(Icons.settings));
      await tester.pumpAndSettle();
      await shot('settings');
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t(tall ? 'Review' : 'Review hands')).last);
      await tester.pumpAndSettle();
      await shot('review');
      if (tall) {
        expect(find.byType(HandLog), findsNothing);
        await tester.tap(find.text(signed(game.history.first.net)).first);
        await tester.pumpAndSettle();
        expect(find.byType(HandLog), findsWidgets);
        expect(find.byType(MiniTable), findsWidgets);
        await shot('hand');
        await tester.tap(find.byIcon(Icons.chevron_left));
        await tester.pumpAndSettle();
        expect(find.byType(HandLog), findsNothing);
      }
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      expect(find.byType(ActionBar), findsOneWidget);
      await tester.tap(find.text(t('Leave table')));
      await tester.pumpAndSettle();
      await shot('menu_played');
      await tester.tap(find.text(t('Stats')));
      await tester.pumpAndSettle();
      await shot('stats');
      await tester.pump(const Duration(seconds: 5));
    });
  }
}
