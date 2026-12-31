// Saves the pictures in the README: flutter test tool/screenshots_test.dart
//
// A bot that is wrong now and then plays the hands, so nothing here comes from
// a real save.

import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/bot.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/game/grading.dart';
import 'package:rekrab/game/save_file.dart';
import 'package:rekrab/main.dart';

import '../test/portraits.dart';

const _folder = 'docs/screenshots';
const _hands = 100;

/// A session with ups and downs.
final _seed = int.parse(Platform.environment['SEED'] ?? '10');

final _random = Random(_seed);

Future<Decision> _grade(TableView view, PlayerAction action,
        List<PlayerType?> types, Random _) async =>
    // Its own chance, so grading differently does not deal other hands.
    review(view, action, types, Random(1),
        rollouts: 1200, depth: Depth.quick);

/// The same as in the app, on several cores. Only works while time is real.
Future<Decision> _gradeFast(TableView view, PlayerAction action,
        List<PlayerType?> types, Random _) =>
    gradeInBackground(view, action, types, Random(1), effort: Effort.medium);

PlayerAction _choose(Game game) {
  final h = game.hand!;
  if (_random.nextInt(12) == 0) {
    return h.canRaise(hero) && _random.nextBool()
        ? PlayerAction.raise((h.currentBet * 2 + h.pot ~/ 2)
            .clamp(h.minRaiseTo(hero), h.maxRaiseTo(hero)))
        : const PlayerAction.call();
  }
  return decide(TableView.of(h, hero), PlayerType.tag, _random, effort: .5);
}

Future<void> _font(String family, List<int> bytes) =>
    (FontLoader(family)
          ..addFont(Future.value(
              ByteData.sublistView(Uint8List.fromList(bytes)))))
        .load();

void main() {
  testWidgets('screenshots', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('rekrab');
    addTearDown(() => dir.deleteSync(recursive: true));
    final save = SaveFile('${dir.path}/save.json');

    await tester.runAsync(() async {
      const fonts = r'C:\Windows\Fonts';
      await _font('Bahnschrift',
          File('$fonts\\bahnschrift.ttf').readAsBytesSync());
      await _font('Segoe UI', File('$fonts\\segoeui.ttf').readAsBytesSync());
      final icons = await rootBundle.load('fonts/MaterialIcons-Regular.otf');
      await _font('MaterialIcons', icons.buffer.asUint8List());

      final game =
          Game(save: save, random: Random(_seed), pace: 0, grader: _gradeFast)
            ..setUseTypes(true)
            ..setVolume(.5)
            ..sitDown();
      for (var n = 0; n < _hands; n++) {
        while (game.handRunning) {
          if (game.heroToAct) game.act(_choose(game));
          await Future<void>.delayed(Duration.zero);
        }
        await game.graded;
        if (n == _hands - 1) break;
        if (game.tableStack == 0) game.rekrab();
        game
          ..rebuy()
          ..deal();
      }
      game.leave();
    });

    Directory(_folder).createSync(recursive: true);
    Future<void> shot(String name) async {
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
      await loadPortraits(tester);
      final view = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('shot')));
      await tester.runAsync(() async {
        final image = await view.toImage(pixelRatio: 1.5);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$_folder/$name.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    final game = Game(save: save, random: Random(_seed), grader: _grade);
    await tester.pumpWidget(RepaintBoundary(
        key: const ValueKey('shot'), child: RekrabApp(game: game)));
    await tester.pumpAndSettle();
    await shot('menu');

    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();
    await shot('settings');
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();
    await shot('stats');
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    // Both filters leave the costly mistakes.
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(
        tester.element(
            find.textContaining(RegExp('^(Blunder|Mistake): ')).first),
        alignment: .1);
    await tester.pumpAndSettle();
    await shot('review');
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    // A turn or river against one opponent, with the last grade still up.
    await tester.tap(find.textContaining('Sit down'));
    await tester.pumpAndSettle(const Duration(milliseconds: 20));
    var found = false;
    for (var n = 0; n < 200 && !found; n++) {
      while (game.handRunning && !found) {
        if (game.heroToAct && !game.grading) {
          final h = game.hand!;
          found = h.board.length >= 4 &&
              h.liveSeats.length == 2 &&
              h.toCall(hero) > 0 &&
              game.decisions.last.chosen != 'Check' &&
              game.decisions.last.grade == Grade.good;
          if (!found) game.act(_choose(game));
        }
        await tester.pump(const Duration(milliseconds: 200));
      }
      if (!found) {
        await tester.pump(const Duration(seconds: 3));
        if (game.tableStack == 0) game.rekrab();
        game
          ..rebuy()
          ..deal();
      }
    }
    expect(found, isTrue);
    await tester.pump(const Duration(seconds: 1));
    await shot('table');
    game.leave();
    await tester.pump(const Duration(seconds: 10));
  }, timeout: const Timeout(Duration(minutes: 5)));
}
