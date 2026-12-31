import 'dart:isolate';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/bot.dart';
import 'package:rekrab/bots/ranges.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/engine/cards.dart';
import 'package:rekrab/engine/holdem.dart';

void main() {
  test('starting hands are ordered sensibly', () {
    double p(String c) => percentileOf(parseCards(c));
    expect(p('As Ad'), lessThan(.005));
    expect(p('Ks Kd'), lessThan(p('As Kd')));
    expect(p('As Ks'), lessThan(p('As Kd')));
    expect(p('Js Ts'), lessThan(p('Jd 4s')));
    expect(p('7s 2d'), greaterThan(.95));
  });

  test('equity matches known matchups', () {
    final eq = equity(parseCards('As Ad'), const [], [Read(0, 1)],
        Random(1), 20000);
    expect(eq, closeTo(.852, .015));
  });

  /// How often a player who re-raised in the big blind folds to a 4-bet.
  double foldsToFourBet(PlayerType type) {
    final random = Random(1);
    var folds = 0, chances = 0;
    while (chances < 1500) {
      final h = HoldemHand(
          stacks: List.filled(6, 1000),
          button: 0,
          smallBlind: 5,
          bigBlind: 10,
          random: random);
      for (var i = 0; i < 3; i++) {
        h.act(const PlayerAction.fold());
      }
      h
        ..act(const PlayerAction.raise(25))
        ..act(const PlayerAction.fold());
      final reply = decide(TableView.of(h, 2), type, random);
      if (reply.move != Move.raise) continue;
      h
        ..act(reply)
        ..act(PlayerAction.raise(h.currentBet * 12 ~/ 5));
      chances++;
      if (decide(TableView.of(h, 2), type, random).move == Move.fold) folds++;
    }
    return folds / chances;
  }

  test('re-raisers do not give up too much to a 4-bet', () {
    expect(foldsToFourBet(PlayerType.tag), inInclusiveRange(.35, .55));
    expect(foldsToFourBet(PlayerType.lag), inInclusiveRange(.35, .55));
  });

  /// How often someone in the big blind calls a river bet, in 100 tries.
  int calls(PlayerType type, String hole, int bet) {
    final mine = parseCards(hole), board = parseCards('3h 3c 7h Jc 6h');
    final rest = [
      for (var c = 0; c < 52; c++)
        if (!mine.contains(c) && !board.contains(c)) c
    ];
    final h = HoldemHand(
        stacks: List.filled(6, 2000),
        button: 0,
        smallBlind: 5,
        bigBlind: 10,
        deck: [...rest.take(12), ...board, ...rest.skip(12)])
      ..act(const PlayerAction.raise(100));
    for (var i = 0; i < 4; i++) {
      h.act(const PlayerAction.fold());
    }
    while (h.street != Street.river) {
      h.toAct == null ? h.advance() : h.act(const PlayerAction.call());
    }
    h
      ..act(const PlayerAction.call())
      ..act(PlayerAction.raise(bet))
      ..seats[2].hole = mine;
    final view = TableView.of(h, 2);
    final random = Random(1);
    return [
      for (var i = 0; i < 100; i++) decide(view, type, random)
    ].where((a) => a.move != Move.fold).length;
  }

  test('stations call too much, but not all in with king high', () {
    const station = PlayerType.station, nit = PlayerType.nit;
    expect(calls(station, 'Kd 8s', 1900), lessThan(15));
    expect(calls(station, '7d 5s', 200), greaterThan(80));
    expect(calls(station, '6d 5s', 120), greaterThan(80));
    for (final (hole, bet) in [('7d 5s', 200), ('6d 5s', 120), ('Kd 8s', 60)]) {
      expect(calls(station, hole, bet),
          greaterThanOrEqualTo(calls(nit, hole, bet)));
    }
  });

  test('the regular folds more to bigger bets', () async {
    final [small, big, huge] = await Future.wait([
      for (final pots in [.33, 1.2, 8.0]) Isolate.run(() => _riverFolds(pots))
    ]);
    expect(small, lessThan(big));
    expect(huge, greaterThan(.6));
  }, timeout: const Timeout(Duration(minutes: 5)));
}

/// How often the regular folds the river to a bet of so many [pots].
double _riverFolds(double pots) {
  final random = Random(4);
  var folded = 0, hands = 0;
  while (hands < 400) {
    final h = HoldemHand(
        stacks: List.filled(6, 1000),
        button: 0,
        smallBlind: 5,
        bigBlind: 10,
        random: random);
    while (h.street == Street.preflop && h.toAct != null) {
      h.act(decide(TableView.of(h, h.toAct!), PlayerType.reg, random));
    }
    if (h.finished || h.liveSeats.length != 2) continue;
    h.advance();
    while (!h.finished && h.street != Street.river) {
      h.toAct == null ? h.advance() : h.act(const PlayerAction.call());
    }
    if (h.toAct == null) continue;
    h.act(PlayerAction.raise(TableView.of(h, h.toAct!).potRaiseTo(pots)));
    hands++;
    final reply =
        decide(TableView.of(h, h.toAct!), PlayerType.reg, random);
    if (reply.move == Move.fold) folded++;
  }
  return folded / hands;
}
