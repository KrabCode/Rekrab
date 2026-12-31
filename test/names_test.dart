import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/game/keybinds.dart';
import 'package:rekrab/game/save_file.dart';
import 'package:rekrab/l10n.dart';
import 'package:rekrab/main.dart';

import 'lineup.dart';

void main() {
  test('names are saved, and an empty one brings back the original', () {
    final dir = Directory.systemTemp.createTempSync('rekrab');
    addTearDown(() => dir.deleteSync(recursive: true));
    final save = SaveFile('${dir.path}/save.json');
    Game(save: save)
      ..setName(1, ' Big Bob ')
      ..setName(2, 'Al')
      ..setName(2, ' ');
    expect(Game(save: save).names,
        ['Hero', 'Big Bob', 'Coral', 'Marlow', 'Pearl', 'Crush']);
  });

  test('the player can have a name of their own', () {
    final dir = Directory.systemTemp.createTempSync('rekrab');
    addTearDown(() => dir.deleteSync(recursive: true));
    addTearDown(() => language = Language.en);
    final save = SaveFile('${dir.path}/save.json');
    final game = Game(save: save)..setLanguage(Language.cs);
    expect(game.nameOf(hero), 'Hrdina');
    game.setName(hero, 'Hrdina');
    expect(game.heroNamed, isFalse);
    game.setName(hero, 'Krab');
    expect(Game(save: save).nameOf(hero), 'Krab');
    game.setName(hero, '');
    expect(Game(save: save).heroNamed, isFalse);
    // Older saves have the old name of the hero.
    save.write(save.read()!..['names'] = ['You', ...playerNames.skip(1)]);
    expect(Game(save: save).heroNamed, isFalse);
  });

  test('older saves get the new name and types, but keep what was changed', () {
    final dir = Directory.systemTemp.createTempSync('rekrab');
    addTearDown(() => dir.deleteSync(recursive: true));
    final save = SaveFile('${dir.path}/save.json');
    Game(save: save).setName(1, 'Humr');
    save.write(save.read()!
      ..remove('newLineups')
      ..remove('newStakes')
      ..['names'] = ['You', 'Humr', 'Coral', 'Marlow', 'Pearl', 'Oyster']
      ..['lineups'] = [
        ['station', 'nit', 'station', 'lag', 'station'],
        ['station', 'nit', 'tag', 'station', 'tag'],
        ['station', 'reg', 'tag', 'reg', 'tag'],
        ['reg', 'reg', 'reg', 'reg', 'reg'],
      ]);
    final game = Game(save: save);
    expect(game.names, ['Hero', 'Humr', 'Coral', 'Marlow', 'Pearl', 'Crush']);
    expect(seatOf('Oyster'), 5);
    for (final (stakes, type) in [
      (0, PlayerType.tag),
      (1, PlayerType.nit),
      (2, PlayerType.nit),
      (3, PlayerType.reg),
    ]) {
      game.setStakes(stakes);
      expect(game.types[5], type);
      expect(game.lineupChanged, stakes == 0);
    }
    // Five regulars were a choice at 5/10, and the default at 10/20.
    save.write(save.read()!
      ..remove('newStakes')
      ..['lineups'] = [
        for (var i = 0; i < 4; i++) ['reg', 'reg', 'reg', 'reg', 'reg'],
      ]);
    final regs = Game(save: save)..setStakes(0);
    expect(regs.types[1], PlayerType.reg);
    regs.setStakes(1);
    expect(regs.types[1], PlayerType.station);
    // Picking the old types again is a choice now.
    game.setStakes(2);
    game.setType(5, PlayerType.lag);
    expect(Game(save: save).types[5], PlayerType.lag);
  });

  testWidgets('a click on a name in the lobby renames an opponent',
      (tester) async {
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf');
    if (font.existsSync()) {
      final bytes = font.readAsBytesSync();
      await tester.runAsync(() => (FontLoader('Bahnschrift')
            ..addFont(Future.value(ByteData.sublistView(bytes))))
          .load());
    }
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<void> shot(String name) async {
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
      final shots = Platform.environment['REKRAB_SHOTS'];
      if (shots == null) return;
      final view = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('shot')));
      await tester.runAsync(() async {
        final png = await (await view.toImage())
            .toByteData(format: ui.ImageByteFormat.png);
        File('$shots/50_$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    final game = Game(
        random: Random(5),
        grader: (view, action, types, random) async =>
            review(view, action, types, random, rollouts: 5))
      ..setUseTypes(true)
      ..setAllTypes(PlayerType.station)
      ..setKey(KeyAction.zoomIn,
          const KeyBind(PhysicalKeyboardKey.keyZ, LogicalKeyboardKey.keyZ));
    await tester.pumpWidget(RepaintBoundary(
        key: const ValueKey('shot'), child: RekrabApp(game: game)));

    final before = tester.getTopLeft(find.text('Finn'));
    final below = tester.getTopLeft(find.text('Coral'));
    await tester.tap(find.text('Finn'));
    await tester.pump();
    expect(tester.getTopLeft(find.byType(EditableText)), before);
    expect(tester.getTopLeft(find.text('Coral')), below);
    await shot('editing');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    expect(game.zoom, 1);
    await tester.enterText(find.byType(TextField), 'Big Bobby the Third');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.byType(TextField), findsNothing);
    expect(game.names[1], 'Big Bobby th');

    await tester.tap(find.text('Coral'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Nobody');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.text('Coral'), findsOneWidget);

    // Going to another name keeps the first.
    await tester.tap(find.text('Coral'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'WWWWWWWWWWWW');
    await tester.tap(find.text('Marlow'), kind: PointerDeviceKind.mouse);
    await tester.pump();
    await tester.pump();
    expect(game.names[2], 'WWWWWWWWWWWW');
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Good');
    await tester.tap(find.text('Stakes'), kind: PointerDeviceKind.mouse);
    await tester.pump();
    await tester.pump();
    expect(game.names[3], 'Good');
    await shot('lobby');

    // Only there while the line-up is not the usual one, and nothing moves.
    final row = tester.getTopLeft(find.text('Pearl'));
    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(find.text('Reset'), findsNothing);
    expect(tester.getTopLeft(find.text('Pearl')), row);
    expect(game.names[3], 'Good');
    game.setAllTypes(PlayerType.station);
    await tester.pump();

    expect(find.text('Rekrab'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hero'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'MWMWMWMWMWMW');
    await shot('hero_editing');
    // Escape gives up the name first, and only then leaves.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Hero'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.info_outline).first);
    await tester.pump();
    expect(find.textContaining('at the cost of battery'), findsOneWidget);
    await shot('bluetooth');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.textContaining('at the cost of battery'), findsNothing);
    await tester.tap(find.byIcon(Icons.info_outline).last);
    await tester.pump();
    expect(find.textContaining('Medium 85% and Accurate 86%'), findsOneWidget);
    await shot('coach');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.text('Keys'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Done'), findsNothing);
    expect(find.text('Hero'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Hero'), findsNothing);
    expect(find.text('Stakes'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hero'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'MWMWMWMWMWMW');
    await tester.tap(find.text('Back'), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.text('Rekrab'), findsNothing);
    expect(find.text('MWMWMWMWMWMW'), findsOneWidget);
    await shot('hero_lobby');

    await tester.tap(find.textContaining('Sit down'));
    await tester.pumpAndSettle(const Duration(milliseconds: 20));
    await shot('table');
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle(const Duration(milliseconds: 20));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle(const Duration(milliseconds: 20));
    expect(find.text('Leave table'), findsOneWidget);
    while (game.handRunning) {
      if (game.heroToAct) game.act(const PlayerAction.call());
      await tester.pump(const Duration(milliseconds: 200));
    }
    await shot('over');
    await tester.pump(const Duration(seconds: 3));
    await tester.tap(find.text('Review hands'));
    await tester.pumpAndSettle(const Duration(milliseconds: 20));
    expect(find.textContaining('WWWWWWWWWWWW', findRichText: true),
        findsWidgets);
    expect(find.textContaining('Coral', findRichText: true), findsNothing);
    await shot('review');
    game.leave();
    await tester.pump(const Duration(seconds: 6));
  });
}
