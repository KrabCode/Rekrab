import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/charts.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/bots/ranges.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/engine/cards.dart';
import 'package:rekrab/engine/holdem.dart';

const fold = PlayerAction.fold();
const call = PlayerAction.call();

/// Seat 3 is first to act with [hole], the button is seat 0.
HoldemHand deal(String hole, [String board = '']) {
  final mine = parseCards(hole), community = parseCards(board);
  final rest = [
    for (var c = 0; c < 52; c++)
      if (!mine.contains(c) && !community.contains(c)) c
  ];
  return HoldemHand(
    stacks: List.filled(6, 1000),
    button: 0,
    smallBlind: 5,
    bigBlind: 10,
    deck: [...rest.take(4), ...mine, ...rest.skip(4).take(6), ...community,
      ...rest.skip(10)],
  );
}

Decision grade(HoldemHand h, PlayerAction action) => review(
    TableView.of(h, h.toAct!),
    action,
    [null, ...List.filled(5, PlayerType.nit)],
    Random(1));

/// Seat 3 opens, only the big blind calls and then bets the river.
HoldemHand riverBet(String hole, String board, int bet) {
  final h = deal(hole, board)..act(const PlayerAction.raise(25));
  for (var i = 0; i < 4; i++) {
    h.act(fold);
  }
  h.act(call);
  while (h.street != Street.river) {
    h.toAct == null ? h.advance() : h.act(call);
  }
  return h..act(PlayerAction.raise(bet));
}

void main() {
  test('preflop: premium and junk hands', () {
    expect(grade(deal('As Ad'), const PlayerAction.raise(30)).grade, Grade.good);
    expect(grade(deal('As Ad'), fold).grade, Grade.blunder);
    expect(grade(deal('7s 2d'), fold).grade, Grade.good);
    expect(grade(deal('7s 2d'), const PlayerAction.raise(30)).grade,
        Grade.mistake);
    expect(grade(deal('7s 2d'), const PlayerAction.raise(1000)).grade.index,
        greaterThanOrEqualTo(Grade.mistake.index));
  });

  test('reasons name the hand and the spot', () {
    expect(grade(deal('As Ad'), fold).reason, 'AA from UTG is a raise.');
    expect(grade(deal('7s 2d'), fold).reason, '72o from UTG is a fold.');
  });

  test('the raiser\'s range decides the chart', () {
    final h = deal('As Ad')..act(const PlayerAction.raise(25));
    int? raiser(PlayerType type) =>
        chartSpot(TableView.of(h, 4), List.filled(6, type))!.raiser;
    expect(raiser(PlayerType.tag), 3);
    expect(raiser(PlayerType.lag), 3);
    final late = deal('As Ad');
    for (var i = 0; i < 3; i++) {
      late.act(fold);
    }
    late.act(const PlayerAction.raise(25));
    int? lateRaiser(PlayerType type) =>
        chartSpot(TableView.of(late, 1), List.filled(6, type))!.raiser;
    expect(lateRaiser(PlayerType.tag), 0);
    expect(lateRaiser(PlayerType.lag), 0);
    expect(lateRaiser(PlayerType.nit), 5);
    expect(lateRaiser(PlayerType.station), 3);
    String reason(PlayerType type) => reviewPreflop(
        TableView.of(late, 1), call, List.filled(6, type)).reason;
    expect(reason(PlayerType.tag), endsWith(' facing a BTN raise.'));
    expect(reason(PlayerType.station), endsWith(' facing a tight BTN raise.'));
  });

  test('limping into a raise has no chart but still gets a grade', () {
    final h = deal('As Ad')..act(call);
    for (var i = 0; i < 2; i++) {
      h.act(fold);
    }
    h.act(const PlayerAction.raise(40));
    while (h.toAct != 3) {
      h.act(fold);
    }
    final d = grade(h, fold);
    expect(d.chart, isNull);
    expect(d.grade, Grade.blunder);
    expect(d.reason, 'AA from UTG is a raise facing a BTN raise.');
  });

  test('re-raised pots have charts, with a tighter one against a nit', () {
    // Seat 3 opens and the button raises again.
    HoldemHand reraised(String hole) {
      final h = deal(hole)..act(const PlayerAction.raise(25));
      h
        ..act(fold)
        ..act(fold)
        ..act(const PlayerAction.raise(75));
      return h;
    }

    Decision against(PlayerType type, String hole, PlayerAction action) {
      final h = reraised(hole)
        ..act(fold)
        ..act(fold);
      return reviewPreflop(TableView.of(h, 3), action, List.filled(6, type));
    }

    final tag = against(PlayerType.tag, 'As Qs', call);
    expect(tag.grade, Grade.good);
    expect(tag.reason, 'AQs from UTG is a call facing a BTN re-raise.');
    expect((tag.chart!.kind, tag.chart!.position, tag.chart!.raiser),
        (ChartKind.vsReraise, 3, 0));
    final nit = against(PlayerType.nit, 'As Qs', fold);
    expect(nit.grade, Grade.good);
    expect(nit.reason, 'AQs from UTG is a fold facing a tight BTN re-raise.');
    expect(Decision.fromJson(nit.toJson()).chart!.raiser, tightRaiser);
    expect(against(PlayerType.tag, 'As Ad', fold).grade, Grade.blunder);
    expect(against(PlayerType.tag, 'Ks Qd', call).grade, isNot(Grade.good));

    final blind = reraised('As Ad');
    final cold = reviewPreflop(
        TableView.of(blind, 1), fold, List.filled(6, PlayerType.tag));
    expect(cold.chart!.kind, ChartKind.cold);
    expect(Decision.fromJson(cold.toJson()).chart!.kind, ChartKind.cold);
  });

  test('a bet with nothing that gets enough folds is a good bluff', () {
    // The big blind checks the river after calling once before the flop.
    HoldemHand checkedTo(String hole, String board) {
      final h = deal(hole, board)..act(const PlayerAction.raise(25));
      for (var i = 0; i < 4; i++) {
        h.act(fold);
      }
      h.act(call);
      while (h.street != Street.river || h.toAct != 3) {
        h.toAct == null ? h.advance() : h.act(call);
      }
      return h;
    }

    final air = checkedTo('6s 5s', 'Ah Kd Qc 9h 2c');
    final bluff = grade(air, const PlayerAction.raise(18));
    expect(bluff.grade, Grade.good);
    expect(bluff.reason, matches(r'Good bluff: \d+% folds, \d+% needed\.$'));
    expect(grade(air, call).reason, isNot(contains('Good bluff')));
    final value = checkedTo('As Ad', 'Ah Kd Qc 9h 2c');
    expect(grade(value, const PlayerAction.raise(18)).reason,
        isNot(contains('bluff')));
  });

  test('saved decisions keep their chart, older raise charts are dropped', () {
    final h = deal('As Ad')..act(const PlayerAction.raise(25));
    final json = grade(h, call).toJson();
    final chart = Decision.fromJson(json).chart!;
    expect((chart.kind, chart.position, chart.raiser),
        (ChartKind.vsRaise, 4, 3));
    Decision saved(List<Object> chart) =>
        Decision.fromJson({...json, 'chart': chart});
    expect(saved(['vsTight', 4]).chart, isNull);
    expect(saved(['open', 5]).chart!.position, 5);
  });

  test('charts expand and add up', () {
    expect(expandHands('TT+'), {'TT', 'JJ', 'QQ', 'KK', 'AA'});
    expect(expandHands('KTs+'), {'KTs', 'KJs', 'KQs'});
    expect(expandHands('J9s++'), {'J9s', 'QTs', 'KJs', 'AQs'});
    final all = {
      for (var a = 0; a < 52; a++)
        for (var b = 0; b < a; b++) handName([a, b])
    };
    expect(all.length, 169);
    expect(shareOf(all), closeTo(1, 1e-9));
    final spots = [
      for (var p = 0; p < 6; p++) ...[
        ChartSpot(ChartKind.open, p),
        ChartSpot(ChartKind.limped, p),
        for (final raiser in raisersBefore(p)) ChartSpot.vsRaise(p, raiser),
        for (final raiser in reraisersAfter(p))
          ChartSpot.vsReraise(p, raiser),
      ],
      const ChartSpot(ChartKind.cold, 0),
    ];
    expect(spots.length, 12 + 15 + 15 + 5 + 1);
    for (final ChartSpot(:chart) in spots) {
      expect(all.containsAll({...chart.raise, ...chart.call}), isTrue);
      expect(chart.raise.intersection(chart.call), isEmpty);
    }
    expect(percentileOfName('AA'), percentileOf(parseCards('As Ad')));
    expect(percentileOfName('T9s'), percentileOf(parseCards('Ts 9s')));
    expect(percentileOfName('T9o'), percentileOf(parseCards('Ts 9d')));
  });

  test('river: folding the nuts and calling with nothing are blunders', () {
    final nuts = riverBet('As Ks', 'Qs Js Ts 4d 2c', 50);
    expect(grade(nuts, fold).grade, Grade.blunder);
    final air = riverBet('6s 5s', 'Ah Kd Qc Jh 2c', 50);
    expect(grade(air, call).grade.index,
        greaterThanOrEqualTo(Grade.mistake.index));
    expect(grade(air, fold).grade, Grade.good);
  });

  test('the grade ignores what opponents actually hold', () {
    final a = riverBet('As Kd', 'Ah 9d 6c 4h 2c', 30);
    final before = grade(a, call).toJson();
    a.seats[2].hole = parseCards('Ac Ad');
    expect(grade(a, call).toJson(), before);
  });

  test('imagined hands match the real one', () {
    final h = riverBet('As Kd', 'Ah 9d 6c 4h 2c', 30);
    final copy = TableView.of(h, h.toAct!)
        .imagine({2: h.seats[2].hole}, const []);
    for (final x in [h, copy]) {
      x
        ..act(const PlayerAction.raise(200))
        ..act(call)
        ..advance();
    }
    expect([for (final s in copy.seats) s.stack],
        [for (final s in h.seats) s.stack]);
  });

  test('a big draw is worth more than its price right now', () {
    // Nut flush draw on the turn, deep stacks, facing a pot-sized bet.
    final h = deal('As 5s', 'Ks 9s 4d 2h 3c')
      ..act(const PlayerAction.raise(25));
    for (var i = 0; i < 4; i++) {
      h.act(fold);
    }
    h
      ..act(call)
      ..advance()
      ..act(call)
      ..act(call)
      ..advance()
      ..act(const PlayerAction.raise(55));
    final d = grade(h, call);
    final now = d.equity! * (d.pot + d.toCall) - d.toCall;
    final played = d.options.firstWhere((o) => o.label == d.chosen).value;
    expect(played, greaterThan(now));
  });

  test('a price is only good when the call beats folding', () {
    final board = parseCards('4s Kd Ks'), mine = parseCards('Jh Ts');
    final rest = [
      for (var c = 0; c < 52; c++)
        if (!mine.contains(c) && !board.contains(c)) c
    ];
    final h = HoldemHand(
        stacks: List.filled(6, 1000),
        button: 0,
        smallBlind: 5,
        bigBlind: 10,
        deck: [...rest.take(12), ...board, ...rest.skip(12)])
      ..act(fold)
      ..act(fold)
      ..act(const PlayerAction.raise(30))
      ..act(fold)
      ..act(fold)
      ..act(call)
      ..advance()
      ..act(const PlayerAction.raise(26))
      ..seats[5].hole = mine;
    final view = TableView.of(h, 5);
    final options = optionsFor(view, fold);
    final d = judge(view, fold, options, [
      for (final o in options)
        List.filled(100, o.move == Move.fold ? 0 : o.move == Move.call ? -1 : 20)
    ], List.filled(6, PlayerType.tag), Random(1));
    expect(d.reason,
        endsWith("Villain's later bets cost more than a call wins. "
            'Raising gets enough folds.'));
    expect(d.reason, isNot(contains('price')));
  });
}
