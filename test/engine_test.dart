import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/engine/cards.dart';
import 'package:rekrab/engine/evaluator.dart';
import 'package:rekrab/engine/holdem.dart';

const fold = PlayerAction.fold();
const call = PlayerAction.call();
PlayerAction raise(int to) => PlayerAction.raise(to);

/// Deck with fixed hole cards by seat (button is seat 0) and board.
List<int> rig(List<String> holes, String board) {
  final seats = [for (final h in holes) parseCards(h)];
  final dealt = [
    for (var i = 0; i < holes.length; i++) ...seats[(i + 1) % holes.length],
    ...parseCards(board),
  ];
  return [
    ...dealt,
    for (var c = 0; c < 52; c++)
      if (!dealt.contains(c)) c
  ];
}

HoldemHand deal(List<int> stacks, {List<int>? deck}) => HoldemHand(
    stacks: stacks, button: 0, smallBlind: 1, bigBlind: 2, deck: deck);

void finish(HoldemHand h) {
  while (!h.finished) {
    h.toAct == null ? h.advance() : h.act(call);
  }
}

void main() {
  test('hand categories rank and describe correctly', () {
    final ordered = {
      'As Kd 9h 7c 5s 3d 2h': 'ace high',
      'As Ad 9h 7c 5s 3d 2h': 'a pair of aces',
      '6s 6d 5h 5c Ks 3d 2h': 'two pair, sixes and fives',
      '6s 6d 6h 5c Ks 3d 2h': 'three sixes',
      'As 2d 3h 4c 5s Kd Kh': 'a straight, five high',
      'Ts Jd Qh Kc As 2d 3h': 'a straight, ace high',
      '2s 4s 6s 8s Ks Ad Ah': 'a flush, king high',
      '6s 6d 6h 5c 5s 5d 2h': 'a full house, sixes over fives',
      '6s 6d 6h 6c 5s 5d 5h': 'four sixes',
      'Ah 2h 3h 4h 5h Kd Kc': 'a straight flush, five high',
      'Th Jh Qh Kh Ah Kd Kc': 'a royal flush',
    };
    var last = -1;
    ordered.forEach((cards, text) {
      final score = evaluate(parseCards(cards));
      expect(describe(score), text);
      expect(score, greaterThan(last));
      last = score;
    });
  });

  test('all 5-card hands have the known category counts', () {
    final counts = List.filled(9, 0);
    for (var a = 0; a < 48; a++) {
      for (var b = a + 1; b < 49; b++) {
        for (var c = b + 1; c < 50; c++) {
          for (var d = c + 1; d < 51; d++) {
            for (var e = d + 1; e < 52; e++) {
              counts[categoryOf(evaluate([a, b, c, d, e]))]++;
            }
          }
        }
      }
    }
    expect(counts,
        [1302540, 1098240, 123552, 54912, 10200, 5108, 3744, 624, 40]);
  });

  test('kickers decide and unused cards do not', () {
    int s(String c) => evaluate(parseCards(c));
    expect(s('As Kd Ah 9c 5s 3d 2h'), greaterThan(s('Ac Qd Ah 9c 5s 3d 2h')));
    expect(s('As 3d Ah Kc Qs Jd 2h'), s('Ac 4d Ah Kc Qs Jd 2h'));
  });

  test('hole cards are held higher card first', () {
    final h = deal(List.filled(6, 1000),
        deck: rig(['2d 7s', 'Kc Ad', '3c 8d', 'As Ah', 'Td 9d', '4c 9h'],
            'Jh Tc 5s 6d 2h'));
    expect(cardsText(h.seats[0].hole), '7♠ 2♦');
    expect(cardsText(h.seats[1].hole), 'A♦ K♣');
    expect(cardsText(h.seats[4].hole), 'T♦ 9♦');
  });

  test('big blind gets the option', () {
    final h = deal(List.filled(6, 1000));
    expect(h.toAct, 3);
    for (var i = 0; i < 5; i++) {
      h.act(call);
    }
    expect(h.toAct, 2);
    expect(h.canRaise(2), isTrue);
    h.act(call);
    expect(h.toAct, isNull);
    h.advance();
    expect(h.board.length, 3);
    expect(h.toAct, 1);
  });

  test('folding to one player ends the hand and returns uncalled chips', () {
    final h = deal(List.filled(6, 1000));
    h.act(raise(500));
    for (var i = 0; i < 5; i++) {
      h.act(fold);
    }
    expect(h.finished, isTrue);
    expect(h.showdown, isFalse);
    expect(h.seats[3].stack, 1003);
    expect(h.seats[3].won, 5);
  });

  test('minimum raise follows the last raise size', () {
    final h = deal(List.filled(6, 1000));
    expect(h.minRaiseTo(3), 4);
    h.act(raise(10));
    expect(h.minRaiseTo(4), 18);
    expect(() => h.act(raise(17)), throwsArgumentError);
    h.act(raise(18));
    expect(h.minRaiseTo(5), 26);
  });

  test('short all-in does not reopen betting', () {
    final h = deal([1000, 1000, 1000, 1000, 14, 1000]);
    h.act(raise(10)); // seat 3, next full raise is to 18
    h.act(raise(14)); // seat 4 all in, short
    for (var i = 0; i < 4; i++) {
      h.act(i == 0 ? call : fold);
    }
    expect(h.toAct, 3);
    expect(h.toCall(3), 4);
    expect(h.canRaise(3), isFalse);
  });

  test('two short all-ins that add up to a full raise reopen betting', () {
    final h = deal([1000, 1000, 1000, 1000, 14, 20]);
    h.act(raise(10));
    h.act(raise(14));
    h.act(raise(20));
    h.act(fold);
    h.act(fold);
    h.act(fold);
    expect(h.toAct, 3);
    expect(h.canRaise(3), isFalse, reason: 'nobody left with chips');
    final g = deal([1000, 1000, 1000, 1000, 14, 20]);
    g.act(raise(10));
    g.act(raise(14));
    g.act(raise(20));
    g.act(call);
    g.act(fold);
    g.act(fold);
    expect(g.toAct, 3);
    expect(g.canRaise(3), isTrue);
  });

  test('side pots pay the right players', () {
    final h = deal([100, 1000, 1000, 50, 1000, 1000],
        deck: rig(['Ks Kd', '2c 7d', '3c 8d', 'As Ad', 'Qs Qd', '4c 9h'],
            'Jh Tc 5s 6d 2h'));
    h.act(raise(50)); // aces, 50
    h.act(raise(200)); // queens
    h.act(fold);
    h.act(call); // kings, all in for 100
    h.act(fold);
    h.act(fold);
    expect(h.runningOut, isTrue);
    finish(h);
    expect(h.seats[3].stack, 153); // main pot 50*3 + blinds
    expect(h.seats[0].stack, 100); // side pot 50*2
    expect(h.seats[4].stack, 900);
  });

  test('odd chip goes left of the button', () {
    final h = deal(List.filled(6, 1000),
        deck: rig(['As Kd', '2c 7d', 'Ac Kh', '3c 8d', '4c 9h', '5c 9d'],
            'Qh Jc Ts 6d 2h'));
    h.act(fold);
    h.act(fold);
    h.act(fold);
    h.act(call);
    h.act(fold);
    h.act(call);
    finish(h);
    expect(h.seats[2].won, 3);
    expect(h.seats[0].won, 2);
  });

  test('random play never creates or loses chips', () {
    final random = Random(1);
    for (var n = 0; n < 20000; n++) {
      final stacks = List.generate(6, (_) => 1 + random.nextInt(60));
      final h = HoldemHand(
          stacks: stacks,
          button: random.nextInt(6),
          smallBlind: 1,
          bigBlind: 2,
          random: random);
      while (!h.finished) {
        final seat = h.toAct;
        if (seat == null) {
          h.advance();
          continue;
        }
        final roll = random.nextInt(10);
        if (roll < 2) {
          h.act(fold);
        } else if (roll < 6 || !h.canRaise(seat)) {
          h.act(call);
        } else {
          final low = h.minRaiseTo(seat);
          h.act(raise(low + random.nextInt(h.maxRaiseTo(seat) - low + 1)));
        }
      }
      expect(h.seats.fold(0, (a, s) => a + s.stack),
          stacks.fold(0, (a, b) => a + b));
      expect(h.seats.every((s) => s.stack >= 0), isTrue);
    }
  });
}
