import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/bot.dart';
import 'package:rekrab/bots/charts.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/bots/ranges.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/solved.dart';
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

Decision grade(HoldemHand h, PlayerAction action,
        [PlayerType others = PlayerType.nit]) => review(
    TableView.of(h, h.toAct!),
    action,
    [null, ...List.filled(5, others)],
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

  test('all in is only too big with chips behind', () {
    Decision shove(int stack) {
      final h = HoldemHand(
          stacks: [1000, 1000, 1000, stack, 1000, 1000],
          button: 0,
          smallBlind: 5,
          bigBlind: 10,
          random: Random(1));
      h.seats[3].hole = parseCards('As Ad');
      return grade(h, PlayerAction.raise(stack));
    }

    expect(shove(100).grade, Grade.good);
    expect(shove(1000).grade, Grade.mistake);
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
    final nit = against(PlayerType.nit, 'As Qs', fold);
    expect(nit.grade, Grade.good);
    expect(nit.reason, 'AQs from UTG is a fold facing a tight BTN re-raise.');
    expect(against(PlayerType.tag, 'As Ad', fold).grade, Grade.blunder);
    expect(against(PlayerType.tag, 'Ks Qd', call).grade, isNot(Grade.good));

    final blind = reraised('As Ad');
    blind.seats[1].hole = parseCards('Kh Kd');
    final cold = reviewPreflop(
        TableView.of(blind, 1), fold, List.filled(6, PlayerType.tag));
    expect(cold.grade, Grade.blunder);
    expect(cold.cost, greaterThan(100));
  });

  test('a bluff is good against a nit and bad against a station', () {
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
    final bluff = grade(air, const PlayerAction.raise(50));
    expect(bluff.grade, Grade.good);
    expect(bluff.reason, matches(r'Good bluff: \d+% folds, \d+% needed\.'));
    expect(grade(air, call).reason, isNot(contains('Good bluff')));
    final wasted = grade(air, const PlayerAction.raise(50), PlayerType.station);
    expect(wasted.grade, isNot(Grade.good));
    expect(wasted.reason, contains('Stations call too much.'));
    expect(bluff.reason, contains('Nits fold too much.'));
    expect(grade(air, const PlayerAction.raise(50), PlayerType.reg).reason,
        isNot(anyOf(contains('Nits'), contains('Stations'))));
    final value = checkedTo('As Ad', 'Ah Kd Qc 9h 2c');
    expect(grade(value, const PlayerAction.raise(50)).reason,
        isNot(contains('bluff')));
  });

  test('every spot is solved or has a chart, and adds up', () {
    expect(expandHands('TT+'), {'TT', 'JJ', 'QQ', 'KK', 'AA'});
    expect(expandHands('KTs+'), {'KTs', 'KJs', 'KQs'});
    expect(expandHands('J9s++'), {'J9s', 'QTs', 'KJs', 'AQs'});
    final all = {
      for (var a = 0; a < 52; a++)
        for (var b = 0; b < a; b++) handName([a, b]): classOf([a, b])
    };
    expect(all.length, 169);
    all.forEach((name, hand) => expect(nameOfClass(hand), name));
    expect(shareOf({...all.keys}), closeTo(1, 1e-9));

    final spots = [
      for (final big in [false, true])
        for (var p = 0; p < 6; p++) ...[
          if (p != 2) ChartSpot(ChartKind.open, p, big: big),
          for (final r in raisersBefore(p)) ...[
            ChartSpot.vsRaise(p, r, big: big),
            ChartSpot(ChartKind.vsFourBet, p, raiser: r, big: big),
            for (final o in raisersBefore(r))
              ChartSpot(ChartKind.cold, p, raiser: r, opener: o, big: big),
          ],
          for (final r in reraisersAfter(p))
            ChartSpot.vsReraise(p, r, big: big),
        ],
    ];
    expect(spots.length, solvedSpots.length);
    for (final spot in spots) {
      final s = spot.solved!;
      for (var i = 0; i < 169; i++) {
        expect(s.callShare[i] + s.raiseShare[i], inInclusiveRange(0, 1.021));
      }
      final aces = all['AA']!;
      expect(max(s.callValue[aces], s.raiseValue[aces]), greaterThan(5));
    }
    double opens(int p) {
      final s = ChartSpot(ChartKind.open, p).solved!;
      return shareOf({
        for (var i = 0; i < 169; i++)
          if (s.raiseShare[i] > .5) nameOfClass(i)
      });
    }

    expect(opens(3), closeTo(.17, .03));
    expect(opens(0), closeTo(.44, .04));
    for (var p = 0; p < 6; p++) {
      final chart = ChartSpot(ChartKind.limped, p).chart!;
      expect(all.keys, containsAll({...chart.raise, ...chart.call}));
      expect(chart.raise.intersection(chart.call), isEmpty);
    }
  });

  test('saved values survive', () {
    final shares = [for (var i = 0; i < 169; i++) i % 51 / 50];
    final values = [for (var i = 0; i < 169; i++) i / 3 - 20];
    final spot = SolvedSpot(encodeSpot(
        shares, shares, List.filled(169, noValue), values));
    expect(spot.raiseShare, shares);
    expect(spot.callValue, everyElement(noValue));
    for (var i = 0; i < 169; i++) {
      expect(spot.raiseValue[i], closeTo(values[i], .0051));
    }
  });

  test('small pairs may call anyone but a regular', () {
    // Seat 3 opens and the button raises again.
    Decision pair(PlayerType type) {
      final h = deal('2s 2d')
        ..act(const PlayerAction.raise(25))
        ..act(fold)
        ..act(fold)
        ..act(const PlayerAction.raise(75))
        ..act(fold)
        ..act(fold);
      return reviewPreflop(TableView.of(h, 3), call, List.filled(6, type));
    }

    expect(pair(PlayerType.station).grade, Grade.good);
    expect(pair(PlayerType.reg).grade, isNot(Grade.good));
  });

  test('the regular is read from what it plays', () {
    final random = Random(1);
    final real = <bool>[], read = <bool>[];
    bool strong(List<int> hole) => percentileOf(hole) < .1;
    while (real.length < 1500) {
      final h = HoldemHand(
          stacks: List.filled(6, 1000),
          button: 0,
          smallBlind: 5,
          bigBlind: 10,
          random: random);
      for (var i = 0; i < 3; i++) {
        h.act(fold);
      }
      h
        ..act(const PlayerAction.raise(25))
        ..act(fold);
      final reply = decide(TableView.of(h, 2), PlayerType.reg, random);
      if (reply.move != Move.raise) continue;
      h.act(reply);
      final view = TableView.of(h, 0);
      real.add(strong(h.seats[2].hole));
      read.add(strong(readOpponent(view, 2, types: List.filled(6, PlayerType.reg))
          .sample(CardSet(), random)));
    }
    double share(List<bool> of) => of.where((x) => x).length / of.length;
    expect(share(read), closeTo(share(real), .06));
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

  test('checking the flop to a regular who raised is always good', () {
    Grade check(PlayerType type, {bool raised = false}) {
      final h = deal('Ks Qh', 'Jc As Th');
      if (raised) {
        h.act(const PlayerAction.raise(25));
        for (var i = 0; i < 2; i++) {
          h.act(fold);
        }
        h.act(call); // The button.
        h
          ..act(fold)
          ..act(fold)
          ..advance();
      } else {
        h.act(call);
        h.act(const PlayerAction.raise(40));
        for (var i = 0; i < 4; i++) {
          h.act(fold);
        }
        h
          ..act(call)
          ..advance();
      }
      final view = TableView.of(h, 3);
      expect(h.toAct, 3);
      final options = optionsFor(view, call);
      return judge(view, call, options, [
        for (final o in options) List.filled(100, o.move == Move.call ? 0.0 : 90.0)
      ], [null, ...List.filled(5, type)], Random(1))
          .grade;
    }

    expect(check(PlayerType.reg), Grade.good);
    expect(check(PlayerType.station), Grade.blunder);
    expect(check(PlayerType.reg, raised: true), Grade.blunder);
  });

  group('continuation bets', () {
    TableView flop(String board) {
      final h = deal('As Qd', board)..act(const PlayerAction.raise(25));
      for (var i = 0; i < 4; i++) {
        h.act(fold);
      }
      h
        ..act(call)
        ..advance()
        ..act(call);
      return TableView.of(h, 3);
    }

    /// The note when each option is certain to win this much.
    String note(String board, PlayerType type,
        {required double check,
        required double small,
        required double big,
        double? bet}) {
      final view = flop(board);
      final action =
          bet == null ? call : PlayerAction.raise(view.potRaiseTo(bet));
      final options = optionsFor(view, action);
      return judge(view, action, options, [
        for (final o in options)
          List.filled(
              100,
              o.move == Move.call
                  ? check
                  : o.to == view.potRaiseTo(.33)
                      ? small
                      : big)
      ], [null, ...List.filled(5, type)], Random(1))
          .reason;
    }

    test('the size is explained by a dry or a wet board', () {
      String bet(String board, double small, double big, double size,
              [PlayerType type = PlayerType.reg]) =>
          note(board, type, check: 0, small: small, big: big, bet: size);
      const dry = 'Kh 7d 2c', wet = '9h 8h 4c';
      expect(bet(dry, 30, 5, .33), contains('Dry board, bet small.'));
      expect(bet(dry, 30, 5, .67), endsWith('equity. Dry board, bet small.'));
      expect(bet(wet, 5, 30, .33), endsWith('equity. Wet board, bet big.'));
      // Not when playing it out says otherwise, or stations are the reason.
      expect(bet(dry, 5, 30, .67), isNot(contains('board, bet')));
      expect(bet(wet, 30, 5, .33), isNot(contains('board, bet')));
      expect(bet(wet, 5, 30, .67, PlayerType.station),
          isNot(contains('board, bet')));
    });

    test('the board suits someone only when the best move agrees', () {
      const low = '7h 6h 5c';
      expect(boardShift(flop(low), List.filled(6, PlayerType.reg), Random(1)),
          lessThan(0));
      expect(note(low, PlayerType.reg, check: 30, small: 0, big: 0),
          contains('This board suits the caller.'));
      expect(note(low, PlayerType.reg, check: 0, small: 30, big: 30),
          isNot(contains('suits')));
    });
  });
}
