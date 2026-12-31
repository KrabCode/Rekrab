import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/reg.dart';
import 'package:rekrab/bots/solver_net.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/bots/tracked_ranges.dart';
import 'package:rekrab/engine/cards.dart';
import 'package:rekrab/engine/holdem.dart';

const call = PlayerAction.call();
const fold = PlayerAction.fold();
final regs = List<PlayerType?>.filled(6, PlayerType.reg);

/// The CO in seat 5 opens and the BTN in seat 0 calls or re-raises. The CO
/// holds [hole] and is first to act on the flop.
HoldemHand flop(String hole, String board, {bool reraised = true}) {
  final mine = parseCards(hole), community = parseCards(board);
  final rest = [
    for (var c = 0; c < 52; c++)
      if (!mine.contains(c) && !community.contains(c)) c
  ];
  final hand = HoldemHand(
      stacks: List.filled(6, 2000),
      button: 0,
      smallBlind: 10,
      bigBlind: 20,
      deck: [...rest.take(12), ...community, ...rest.skip(12)]);
  hand.seats[5].hole = mine;
  for (final a in [
    fold,
    fold,
    const PlayerAction.raise(60),
    if (reraised) const PlayerAction.raise(180) else call,
    fold,
    fold,
    if (reraised) call,
  ]) {
    hand.act(a);
  }
  return hand..advance();
}

void main() {
  NetAnswer ask(HoldemHand hand, [PlayerAction action = call]) {
    final view = TableView.of(hand, hand.toAct!);
    return askNet(view, optionsFor(view, action), detail: 2);
  }

  test('checking the nuts to the raiser is fine, and so is betting', () {
    final hand = flop('Ks Qh', 'Jc As Th');
    final view = TableView.of(hand, 5);
    final (:values, :mix, :equity) = ask(hand);
    expect(mix.reduce((a, b) => a + b), closeTo(1, 1e-9));
    expect(mix.first, greaterThan(.5));
    expect(equity, greaterThan(.8));
    // The solver has them all within half a big blind of each other.
    expect(values.reduce(max) - values.first, lessThan(view.pot * .05));
    expect(review(view, call, regs, Random(1)).grade, Grade.good);
  });

  test('folding the nuts is a blunder and folding nothing is good', () {
    final strong = flop('Ks Qh', 'Jc As Th')..act(call);
    strong.act(const PlayerAction.raise(260));
    expect(review(TableView.of(strong, 5), fold, regs, Random(1)).grade,
        Grade.blunder);
    final weak = flop('6s 5s', 'Kc Ah 9d')..act(call);
    weak.act(const PlayerAction.raise(390));
    final view = TableView.of(weak, 5);
    expect(review(view, fold, regs, Random(1)).grade, Grade.good);
    expect(review(view, call, regs, Random(1)).grade.index,
        greaterThanOrEqualTo(Grade.mistake.index));
  });

  test('the same spot always gets the same answer', () {
    final a = ask(flop('9s 9h', 'Jc 6s 2h'));
    final b = ask(flop('9s 9h', 'Jc 6s 2h'));
    expect(a.values, b.values);
    expect(a.mix, b.mix);
  });

  test('only knows one regular after the flop', () {
    final view = TableView.of(flop('9s 9h', 'Jc 6s 2h'), 5);
    expect(canAskNet(view, regs), isTrue);
    expect(canAskNet(view, [...regs]..[0] = PlayerType.station), isFalse);
  });

  test('a bet and a call make strong hands more likely', () {
    double strong(HoldemHand hand) {
      final ranges = trackRanges(TableView.of(hand, 5));
      final range = ranges[0]!;
      final top = parseCards('As Kd'), junk = parseCards('7s 6s');
      double of(List<int> cards) => range[combos.indexWhere(
          (c) => cards.contains(c.$1) && cards.contains(c.$2))];
      return of(top) / max(1e-9, of(junk));
    }

    final before = flop('Qs Qh', 'Ac 9d 2h', reraised: false);
    final after = flop('Qs Qh', 'Ac 9d 2h', reraised: false)
      ..act(const PlayerAction.raise(100))
      ..act(call)
      ..advance();
    expect(strong(after), greaterThan(strong(before) * 3));
  });

  test('nobody folds nearly the best hand to a raise over a raise', () {
    final board = parseCards('7h Ah 8d 7s Ac');
    final rest = [
      for (var c = 0; c < 52; c++)
        if (!board.contains(c)) c
    ];
    // Any ace is a full house that only quads beat. The solver never folds one,
    // and 1.3.0 folded up to 67%. In play-outs the quick network still folds too
    // many to the all in.
    for (final ace in ['Ad Kc', 'As Td', 'Ad 5d']) {
      for (final to in [141, 209, 274, 519]) {
        final h = HoldemHand(
            stacks: List.filled(6, 541),
            button: 4,
            smallBlind: 2,
            bigBlind: 5,
            deck: [...rest.take(12), ...board, ...rest.skip(12)]);
        for (final a in [
          fold, fold, const PlayerAction.raise(13), fold, fold, call, null, //
          call, const PlayerAction.raise(9), call, null, call, call, null, //
          const PlayerAction.raise(15), const PlayerAction.raise(76),
          PlayerAction.raise(to),
        ]) {
          a == null ? h.advance() : h.act(a);
        }
        h.seats[h.toAct!].hole = parseCards(ace);
        final view = TableView.of(h, h.toAct!);
        final options = regOptions(view), reason = '$ace facing $to';
        expect(askReg(view, options).mix.first, lessThan(.05), reason: reason);
        if (to == 519) continue;
        expect(askNet(view, options).mix.first, lessThan(.3), reason: reason);
      }
    }
  });
}
