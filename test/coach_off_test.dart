import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/game/grading.dart';
import 'package:rekrab/main.dart';
import 'package:rekrab/ui/ev_bars.dart';
import 'package:rekrab/ui/review_screen.dart';
import 'package:rekrab/ui/settings_screen.dart';

import 'portraits.dart';

void main() {
  testWidgets('the coach can be turned off in the settings', (tester) async {
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
    await tester.runAsync(() => (FontLoader('Bahnschrift')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load());
    final icons = await rootBundle.load('fonts/MaterialIcons-Regular.otf');
    await tester.runAsync(
        () => (FontLoader('MaterialIcons')..addFont(Future.value(icons))).load());
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = Game(random: Random(1));
    await tester.pumpWidget(RepaintBoundary(
        key: const ValueKey('shot'), child: RekrabApp(game: game)));
    await loadPortraits(tester);
    Future<void> wait([int tenths = 10]) async {
      for (var i = 0; i < tenths; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> shot(String name) async {
      final shots = Platform.environment['REKRAB_SHOTS'];
      if (shots == null) return;
      final view = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('shot')));
      await tester.runAsync(() async {
        final png = await (await view.toImage())
            .toByteData(format: ui.ImageByteFormat.png);
        File('$shots/95_$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    openSettings(tester.element(find.byType(Scaffold).last), game);
    await wait();
    final slider = find.byWidgetPredicate((w) => w is Slider && w.max == 3);
    expect(tester.widget<Slider>(slider).value, Effort.standard.index + 1);
    await tester.tapAt(tester.getTopLeft(slider) + const Offset(20, 12));
    await wait();
    expect(game.coach, isFalse);
    expect(find.text('Off'), findsOneWidget);
    await shot('settings');
    await tester.tap(find.text('Back'));
    await wait();

    await tester.tap(find.textContaining('Sit down'));
    while (game.handRunning || game.hand == null) {
      if (game.heroToAct) {
        game.act(const PlayerAction.call());
        await wait(3);
        if (game.hand!.street == Street.flop) await shot('table');
      }
      expect(find.byType(EvBars), findsNothing);
      expect(find.text('Grading'), findsNothing);
      await wait(1);
    }
    await wait(30);
    await shot('over');
    openReview(tester.element(find.byType(Scaffold).last), game);
    await wait();
    expect(find.textContaining('No decision'), findsNothing);
    await shot('review');
    Navigator.pop(tester.element(find.byType(ReviewScreen)));
    game.leave();
    await wait(80);
  });
}
