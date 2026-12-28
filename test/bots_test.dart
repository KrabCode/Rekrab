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
    final eq = equity(parseCards('As Ad'), const [], const [Read(0, 1, 0)],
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

  /// How often a station in the big blind calls a river bet, in 100 tries.
  int stationCalls(String hole, int bet) {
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
      for (var i = 0; i < 100; i++) decide(view, PlayerType.station, random)
    ].where((a) => a.move != Move.fold).length;
  }

  test('stations call too much, but not all in with king high', () {
    expect(stationCalls('Kd 8s', 1900), lessThan(5));
    expect(stationCalls('Kd 8s', 60), greaterThan(80));
    expect(stationCalls('Kd 8s', 200), lessThan(20));
    expect(stationCalls('7d 5s', 200), greaterThan(80));
    expect(stationCalls('6d 5s', 120), greaterThan(80));
  });
}
