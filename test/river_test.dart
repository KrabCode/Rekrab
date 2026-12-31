import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/river.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/engine/cards.dart';
import 'package:rekrab/engine/holdem.dart';

const call = PlayerAction.call();
const fold = PlayerAction.fold();
final regs = List<PlayerType?>.filled(6, PlayerType.reg);

/// The BTN opens, the BB calls, and both check to the river. [seat] holds
/// [hole], and the button is seat 0.
HoldemHand river(String hole, String board, {required int seat}) {
  final mine = parseCards(hole), community = parseCards(board);
  final rest = [
    for (var c = 0; c < 52; c++)
      if (!mine.contains(c) && !community.contains(c)) c
  ];
  final hand = HoldemHand(
      stacks: List.filled(6, 1000),
      button: 0,
      smallBlind: 5,
      bigBlind: 10,
      deck: [...rest.take(12), ...community, ...rest.skip(12)]);
  hand.seats[seat].hole = mine;
  for (final a in [fold, fold, fold, const PlayerAction.raise(25), fold, call]) {
    hand.act(a);
  }
  for (var street = 0; street < 2; street++) {
    hand
      ..advance()
      ..act(call)
      ..act(call);
  }
  return hand..advance();
}

void main() {
  test('checking behind is worth the share of the pot', () {
    final view =
        TableView.of(river('Ah Qd', '2c 7d Qs 9h 3c', seat: 0)..act(call), 0);
    final options = optionsFor(view, call);
    final (:values, mix: _, :equity) = solveRiver(view, options);
    expect(equity, inExclusiveRange(.5, 1));
    expect(values[options.indexOf(call)], closeTo(equity * view.pot, .01));
  });

  test('a call is worth its price, and a fold nothing', () {
    final view = TableView.of(
        river('8h 8d', '2c 7d Qs 9h 3c', seat: 0)
          ..act(const PlayerAction.raise(40)),
        0);
    final (:values, mix: _, :equity) = solveRiver(view, [fold, call]);
    expect(values[0], 0);
    expect(values[1],
        closeTo(equity * (view.pot + view.toCall) - view.toCall, .01));
  });

  test('the best hand bets and never folds', () {
    final view =
        TableView.of(river('Ah Kh', 'Qh Jh Th 2c 3d', seat: 0)..act(call), 0);
    final bad = review(view, fold, regs, Random(1));
    expect(bad.grade, isNot(Grade.good));
    expect(bad.equity, closeTo(1, 1e-9));
    final options = optionsFor(view, call);
    final values = solveRiver(view, options).values;
    expect(values[options.indexOf(call)], closeTo(view.pot, .01));
    expect(values.reduce(max), greaterThan(view.pot * 1.05));
    expect(options[values.indexOf(values.reduce(max))].move, Move.raise);
  });

  test('a fine bet with nothing is named a bluff', () {
    final view =
        TableView.of(river('6s 5s', 'Ah Kd Qc 9h 2c', seat: 0)..act(call), 0);
    final bluff = review(view, const PlayerAction.raise(40), regs, Random(1));
    expect(bluff.grade, Grade.good);
    expect(bluff.reason, matches(r'luff: \d+% folds, \d+% needed\.$'));
  });

  test('more rounds hardly change the answer', () {
    final view = TableView.of(river('Ks Jd', '2c 7d Qs 9h 3c', seat: 2), 2);
    final options = optionsFor(view, call);
    final some = solveRiver(view, options).values;
    final more = solveRiver(view, options, rounds: 1200).values;
    for (var i = 0; i < some.length; i++) {
      expect(some[i], closeTo(more[i], view.pot * .02));
    }
  });
}
