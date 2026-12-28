import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/coach.dart';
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

  test('hand strength reads the right way round', () {
    expect(grade(deal('As Ad'), fold).reason, startsWith('Top 1% hand.'));
    expect(grade(deal('7s 2d'), fold).reason, startsWith('Bottom 1% hand.'));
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
}
