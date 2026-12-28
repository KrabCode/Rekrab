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
import 'package:rekrab/bots/bot.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/game/hand_record.dart';
import 'package:rekrab/game/stats.dart';
import 'package:rekrab/main.dart';
import 'package:rekrab/ui/review_screen.dart';

Decision _decision(String chosen, String best,
        {Street street = Street.flop, Grade grade = Grade.mistake}) =>
    Decision(
        street: street,
        pot: 10,
        toCall: 0,
        board: const [],
        chosen: chosen,
        best: best,
        grade: grade,
        reason: '');

HandRecord _hand(List<Decision> decisions) => HandRecord(
    number: 1,
    date: DateTime(2026),
    stakes: '1/2',
    position: 'BTN',
    hole: const [0, 1],
    board: const [],
    net: 0,
    log: const [],
    decisions: decisions);

void main() {
  test('mistakes are sorted by what went wrong', () {
    Leak? leak(String chosen, String best, [Street street = Street.flop]) =>
        leakOf(_decision(chosen, best, street: street));
    const pre = Street.preflop;
    expect(leak('Call 5', 'Fold', pre), Leak.preflopLoose);
    expect(leak('Raise to 15', 'Fold', pre), Leak.preflopLoose);
    expect(leak('Fold', 'Raise', pre), Leak.preflopTight);
    expect(leak('Call 5', 'Raise', pre), Leak.preflopPassive);
    expect(leak('Raise to 15', 'Call 5', pre), Leak.preflopRaise);
    expect(leak('Raise to 90', 'Raise', pre), Leak.wrongSize);
    expect(leak('Call 5', 'Fold'), Leak.badCall);
    expect(leak('Fold', 'Call 5'), Leak.badFold);
    expect(leak('Check', 'Bet 10'), Leak.missedBet);
    expect(leak('All in 500', 'Check'), Leak.badBet);
    expect(leak('Bet 30', 'Bet 10'), Leak.wrongSize);
    expect(leakOf(_decision('Fold', 'Call 5', grade: Grade.close)), isNull);
  });

  test('the style follows hands played and raises over calls', () {
    PlayerStats play(int raises, int calls, int folds) => PlayerStats([
          for (final (label, times) in [
            ('Raise to 15', raises), ('Call 5', calls), ('Fold', folds), //
          ])
            for (var i = 0; i < times; i++)
              _hand([
                _decision(label, label,
                    street: Street.preflop, grade: Grade.good)
              ]),
          _hand(const []),
        ]);
    final tag = play(17, 5, 78);
    expect((tag.hands, tag.vpip, tag.pfr), (100, .22, .17));
    expect(tag.type, PlayerType.tag);
    expect(play(30, 10, 60).type, PlayerType.lag);
    expect(play(5, 10, 85).type, PlayerType.nit);
    expect(play(5, 50, 45).type, PlayerType.station);
    expect(PlayerStats(const []).vpip, 0);
  });

  test('the bots land in their own corners', () {
    for (final type in PlayerType.values.take(4)) {
      final random = Random(3);
      final hands = <HandRecord>[];
      for (var n = 0; n < 10000; n++) {
        final h = HoldemHand(
            stacks: List.filled(6, 1000),
            button: n % 6,
            smallBlind: 5,
            bigBlind: 10,
            random: random);
        final made = <Decision>[];
        while (!h.finished) {
          final seat = h.toAct;
          if (seat == null) {
            h.advance();
            continue;
          }
          final view = TableView.of(h, seat);
          final action = decide(
              view, seat == 0 ? type : PlayerType.values[seat % 4], random,
              effort: .05);
          if (seat == 0) {
            final label = actionLabel(view, action);
            made.add(_decision(label, label,
                street: view.street, grade: Grade.good));
          }
          h.act(action);
        }
        hands.add(_hand(made));
      }
      expect(PlayerStats(hands).type, type);
    }
  });

  testWidgets('the stats screen shows a longer history', (tester) async {
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
    await tester.runAsync(() => (FontLoader('Bahnschrift')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load());
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<void> shot(String name) async {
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

    final random = Random(2);
    final game = Game(random: random)..stack = 300;
    const played = [
      ('Fold', 'Fold'), ('Fold', 'Fold'), ('Fold', 'Fold'), //
      ('Fold', 'Fold'), ('Call 5', 'Fold'), ('Raise to 15', 'Raise'),
      ('Raise to 15', 'Raise'), ('Fold', 'Raise'), ('Call 5', 'Raise'),
    ];
    const later = [
      ('Check', 'Bet 10'), ('Bet 10', 'Bet 30'), ('Call 5', 'Fold'), //
      ('Bet 10', 'Check'), ('Bet 10', 'Bet 10'), ('Fold', 'Call 5'),
      ('Check', 'Check'),
    ];
    for (var i = 0; i < 200; i++) {
      final (chosen, best) = played[random.nextInt(played.length)];
      final (next, better) = later[min(random.nextInt(10), 6)];
      game.history.add(_hand([
        _decision(chosen, best,
            street: Street.preflop,
            grade: chosen == best ? Grade.good : Grade.mistake),
        if (chosen != 'Fold')
          _decision(next, better,
              grade: next == better ? Grade.good : Grade.mistake),
      ]));
      game.nets.add(random.nextInt(41) - 21);
    }
    await tester.pumpWidget(RepaintBoundary(
        key: const ValueKey('shot'), child: RekrabApp(game: game)));
    await tester.pump();
    await shot('50_lobby_full');
    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();
    await shot('51_stats_full');
    final folds =
        game.history.where((h) => h.decisions.any((d) => leakOf(d) == Leak.badFold));
    expect(folds, isNotEmpty);
    await tester.tap(find.text('Bad fold'));
    await tester.pumpAndSettle();
    final review = tester.widget<ReviewScreen>(find.byType(ReviewScreen));
    expect(review.hands, folds);
    expect(tester.takeException(), isNull);
  });
}
