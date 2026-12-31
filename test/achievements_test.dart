import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/achievements.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/game/hand_record.dart';
import 'package:rekrab/game/save_file.dart';
import 'package:rekrab/l10n.dart';
import 'package:rekrab/main.dart';
import 'package:rekrab/ui/achievements_screen.dart';

import 'portraits.dart';

int _card(String text) =>
    '23456789TJQKA'.indexOf(text[0]) * 4 + 'shdc'.indexOf(text[1]);
List<int> _cards(String text) =>
    text.isEmpty ? [] : text.split(' ').map(_card).toList();

HandRecord _hand(String hole, String board, int net, List<String> log,
        [List<Grade> grades = const [], Street street = Street.flop]) =>
    HandRecord(
      number: 1,
      date: DateTime(2026),
      stakes: '5/10',
      position: 'BTN',
      hole: _cards(hole),
      board: _cards(board),
      net: net,
      log: log,
      types: const [
        null, PlayerType.station, PlayerType.lag, PlayerType.tag, //
        PlayerType.station, PlayerType.nit,
      ],
      decisions: [
        for (final grade in grades)
          Decision(
              street: street,
              pot: 10,
              toCall: 0,
              board: const [],
              chosen: 'Check',
              best: 'Check',
              grade: grade,
              reason: '')
      ],
    );

void main() {
  test('a target is reached once', () {
    expect(reached(1000, 1999), isEmpty);
    expect(reached(1999, 2000), [2000]);
    expect(reached(1900, 12000), [2000, 5000, 10000]);
    expect(reached(2000, 2500), isEmpty);
    expect(bankrollTargets.map((n) => targetText(n)).join(' '),
        '2k 5k 10k 25k 50k 100k 250k 500k 1m');
  });

  test('feats come from the log and the grades', () {
    const flop = 'Flop: x', turn = 'Turn: x', river = 'River: x';
    Set<Feat> bluff(String hole, String villain) => featsOf(_hand(
        hole, '2h 7d Jc', 60,
        ['Hero raises to 30', flop, 'Hero bets 40', '$villain folds', 'Hero wins 90']));
    expect(bluff('As Kd', 'Finn'), {Feat.bluffedStation});
    expect(bluff('As Kd', 'Crush'), isEmpty);
    expect(bluff('As Jd', 'Finn'), isEmpty);
    expect(
        featsOf(_hand('As Kd', '2h 7d Jc', 60,
            ['Hero raises to 30', 'Finn folds', 'Hero wins 45'])),
        isEmpty);

    Set<Feat> call(String hole, String name, String cards, int net) =>
        featsOf(_hand(hole, '2h 7d Jc 4s 9h', net, [
          flop, turn, river, '$name bets 50', 'Hero calls 50', //
          'Hero shows A♠ K♠, x', '$name shows $cards, x',
          net > 0 ? 'Hero wins 200' : '$name wins 200',
        ]));
    expect(call('As Jd', 'Coral', 'K♠ Q♠', 100), {Feat.caughtLag});
    expect(call('As Jd', 'Coral', 'T♠ T♥', 100), isEmpty);
    expect(call('As Jd', 'Crush', 'J♠ J♥', -100), {Feat.paidNit});
    expect(call('7s 2d', 'Marlow', 'A♠ A♥', 100),
        {Feat.sevenTwo, Feat.crackedAces});
    expect(call('As Ad', 'Marlow', 'J♠ J♥', -100), {Feat.lostAces});

    expect(
        featsOf(_hand('As Ad', '2h 7d Jc', 0, ['Hero folds', flop, 'Finn wins 9'])),
        {Feat.foldedAces});
    expect(
        featsOf(_hand('3s 2d', '', 500, ['Finn folds', 'Hero wins 900'],
            [Grade.blunder, Grade.blunder, Grade.blunder])),
        {Feat.wonBlunder, Feat.manyBlunders, Feat.threeTwo});
    expect(
        featsOf(_hand('Ks Qd', '', 499, ['Finn folds', 'Hero wins 900'],
            [Grade.blunder])),
        isEmpty);
    expect(
        featsOf(_hand('Ks Qd', '', -999, ['Finn wins 2000'], [Grade.good])),
        isEmpty);
    expect(
        featsOf(_hand('Ks Qd', '', -1000, ['Finn wins 2000'], [Grade.good])),
        {Feat.goodIdea});
    expect(
        featsOf(_hand('Ks Qd', '', -5000, ['Finn wins 9000'], [Grade.close])),
        {Feat.goodIdea, Feat.greatIdea});
    expect(
        featsOf(_hand('Ks Qd', '', -5000, ['Finn wins 9000'], [Grade.mistake])),
        isEmpty);
    Set<Feat> shows(String hole, String board, int net) =>
        featsOf(_hand(hole, board, net, [
          'Hero shows A♠ K♠, x', 'Finn shows 5♠ 3♠, x', //
          net > 0 ? 'Hero wins 90' : 'Finn wins 90',
        ]));
    expect(shows('Ks Kd', '2h 2d Kc 4s 9h', -50), {Feat.lostFullHouse});
    expect(shows('Ks Kd', '2h Kh Kc 4s 9h', 50), {Feat.quadsMade});
    expect(shows('6h 5h', '2h 3h 4h Ks 9s', 50), {Feat.straightFlushMade});
    Set<Feat> wrong(Street street, [Grade last = Grade.mistake]) =>
        featsOf(_hand('Ks Qd', '', 60, ['Finn folds', 'Hero wins 90'],
            [Grade.mistake, last], street));
    expect(wrong(Street.river), {Feat.allWrong});
    expect(wrong(Street.river, Grade.close), isEmpty);
    expect(wrong(Street.turn), isEmpty);
    Set<Feat> aces(List<String> log) =>
        featsOf(_hand('As Ad', '', 15, [...log, 'Hero wins 45']));
    expect(aces(['Hero raises to 30', 'Finn folds']), {Feat.lonelyAces});
    expect(aces(['Finn raises to 30', 'Hero raises to 90', 'Finn folds']),
        isEmpty);
    // Shared pots, side pots, and what the board already had.
    expect(
        featsOf(_hand('As Ad', '2h 7d Jc 4s 9h', 7, [
          'Hero shows A♠ A♦, x', 'Marlow shows A♥ A♣, x', //
          'Hero wins 1007', 'Marlow wins 1007',
        ])),
        isEmpty);
    Set<Feat> bet(String hole, String board) => featsOf(_hand(hole, board, 60, [
          'Hero raises to 30', flop, turn, river, //
          'Hero bets 40', 'Finn folds', 'Hero wins 90',
        ]));
    expect(bet('As Ad', '7h 7d 2c 2s Kh'), isEmpty);
    expect(bet('Ah 3d', '2h 7h Jh 4h 9h'), isEmpty);
    expect(bet('Qs Jd', '7h 7d 2c 2s Kh'), {Feat.bluffedStation});
    // The Nit was paid by someone else.
    expect(
        featsOf(_hand('Ks Qd', '2h 7d Jc 4s 9h', -50, [
          flop, turn, river, 'Hero calls 50', 'Crush raises to 200', //
          'Coral calls 150', 'Hero folds', 'Coral shows T♠ T♥, x',
          'Crush shows J♠ J♥, x', 'Crush wins 500',
        ])),
        isEmpty);
    // Walking away is not losing.
    expect(
        featsOf(_hand('As Ad', '', -5000, ['Hero left the table'], [Grade.good])),
        isEmpty);
  });

  test('every feat is translated', () {
    addTearDown(() => language = Language.en);
    for (final tongue in [Language.cs, Language.uk]) {
      language = tongue;
      for (final feat in Feat.values) {
        expect(t(feat.title), isNot(feat.title));
      }
    }
  });

  test('the best bankroll survives losses and restarts', () {
    final dir = Directory.systemTemp.createTempSync('rekrab');
    addTearDown(() => dir.deleteSync(recursive: true));
    final save = SaveFile('${dir.path}/save.json');
    final game = Game(save: save)
      ..stack = 300
      ..bestStack = 5400
      ..setSpeed(1);
    expect(Game(save: save).bestStack, 5400);
    // Older saves only have the hands. Up to 2600, broke, and refilled.
    save.write(save.read()!
      ..remove('bestStack')
      ..['nets'] = [1600, -2600, 400, -1100]
      ..['rekrabs'] = [2]);
    expect(Game(save: save).bestStack, 2600);
    game
      ..feats.add(Feat.broke)
      ..setSpeed(1);
    expect(Game(save: save).feats, {Feat.broke});
    game.clearData();
    expect(game.bestStack, 1000);
    expect(game.feats, isEmpty);
  });

  for (final (name, size, tongue) in const [
    ('wide', Size(1280, 720), Language.en),
    ('small', Size(360, 600), Language.uk),
    ('pixel', Size(412, 785), Language.cs),
    ('sideways', Size(785, 412), Language.en),
  ]) {
    testWidgets('a hand that reaches a bankroll shows a toast, $name',
        (tester) async {
      final font =
          File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
      await tester.runAsync(() => (FontLoader('Bahnschrift')
            ..addFont(Future.value(ByteData.sublistView(font))))
          .load());
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(() => language = Language.en);
      final game = Game(random: Random(1))
        ..setLanguage(tongue)
        ..setGradeLive(false);
      language = tongue;
      game.stack = game.bestStack = 1990;
      await tester.pumpWidget(RepaintBoundary(
          key: const ValueKey('shot'), child: RekrabApp(game: game)));
      await loadPortraits(tester);
      Future<void> shot(String what) async {
        final shots = Platform.environment['REKRAB_SHOTS'];
        if (shots == null) return;
        final view = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('shot')));
        await tester.runAsync(() async {
          final image = await view.toImage(pixelRatio: size.width > 1000 ? 1 : 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$shots/90_${what}_$name.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        });
      }

      await shot('menu');
      await tester.tap(find.textContaining(RegExp('Sit down|Hrát|Сісти')).first);
      final toast = find.text(targetTitle(2000));
      for (var i = 0; i < 4000 && toast.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (!game.handRunning) {
          game.deal();
        } else if (game.heroToAct) {
          game.act(game.hand!.canRaise(hero)
              ? PlayerAction.raise(game.hand!.maxRaiseTo(hero))
              : const PlayerAction.call());
        }
        // Losing is not what this is about.
        if (!game.handRunning && game.stack < 1990) {
          game.leave();
          game.stack = 1990;
          game.sitDown();
        }
      }
      expect(toast, findsOneWidget);
      expect(game.bestStack, greaterThanOrEqualTo(2000));
      await tester.pump(const Duration(milliseconds: 250));
      await shot('burst');
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final box = tester.getRect(toast);
      expect((Offset.zero & size).expandToInclude(box), Offset.zero & size);
      await shot('toast');
      final titles = [for (final feat in Feat.values) t(feat.title)]
        ..sort((a, b) => a.length - b.length);
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      game.onReached!([titles.last]);
      for (var i = 0; i < 13; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final long = tester.getRect(find.text(titles.last));
      expect((Offset.zero & size).expandToInclude(long), Offset.zero & size);
      await shot('long');
      game.leave();
      await tester.pump(const Duration(seconds: 30));
      for (var i = 0; i < 400; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(toast, findsNothing);

      game
        ..stack = 3200
        ..bestStack = 7200
        ..feats.addAll([Feat.bluffedStation, Feat.sevenTwo]);
      openAchievements(tester.element(find.byType(Scaffold).last), game);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await loadPortraits(tester);
      expect(find.text(targetTitle(2000)), findsOneWidget);
      expect(find.text('3200 / 10k'), findsOneWidget);
      expect(find.text('3200 / 5k'), findsNothing);
      await shot('screen');
    });
  }
}
