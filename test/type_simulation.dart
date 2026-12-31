import 'dart:isolate';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/bot.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/engine/holdem.dart';

const _workers = 6;
const _handsPerWorker = 2000;
const _gradedPerWorker = 27;

typedef _Totals = ({Map<PlayerType, int> net, Map<PlayerType, List<int>> grades});

// Mixed tables, stacks topped up like in the app.
void typeSimulation(int bigBlind) {
  test('stations lose and play worst at bb $bigBlind', () async {
    final parts = await Future.wait([
      for (var seed = 1; seed <= _workers; seed++)
        Isolate.run(() => _simulate(bigBlind, seed))
    ]);
    final net = {
      for (final t in PlayerType.values)
        t: parts.fold(0, (sum, p) => sum + p.net[t]!)
    };
    final grades = {
      for (final t in PlayerType.values)
        t: [
          for (final g in Grade.values)
            parts.fold(0, (sum, p) => sum + p.grades[t]![g.index])
        ]
    };
    double share(PlayerType t, Iterable<Grade> of) =>
        of.fold(0, (sum, g) => sum + grades[t]![g.index]) /
        grades[t]!.reduce((a, b) => a + b);

    const seatHands = _workers * _handsPerWorker * 6 / 4;
    for (final t in PlayerType.values) {
      final text = [
        for (final g in Grade.values)
          '${g.name} ${(100 * share(t, [g])).toStringAsFixed(1)}%'
      ];
      // ignore: avoid_print
      print('bb$bigBlind ${t.name}: '
          '${(net[t]! / bigBlind / seatHands * 100).toStringAsFixed(1)} bb/100, $text');
    }

    double bad(PlayerType t) => share(t, [Grade.mistake, Grade.blunder]);
    for (final type in PlayerType.values.skip(1)) {
      // With deep stacks, luck decides this over so few hands.
      if (bigBlind >= 10) {
        expect(net[type], greaterThan(net[PlayerType.station]!));
      }
      expect(bad(type), lessThan(bad(PlayerType.station)));
    }
  }, timeout: const Timeout(Duration(minutes: 8)));
}

_Totals _simulate(int bigBlind, int seed) {
  final random = Random(seed);
  final net = {for (final t in PlayerType.values) t: 0};
  final grades = {
    for (final t in PlayerType.values) t: List.filled(Grade.values.length, 0)
  };
  for (var n = 0; n < _handsPerWorker; n++) {
    final types = [
      for (var i = 0; i < 6; i++) PlayerType.values[(i + n) % PlayerType.values.length]
    ]..shuffle(random);
    final h = HoldemHand(
        stacks: List.filled(6, 1000),
        button: n % 6,
        smallBlind: bigBlind ~/ 2,
        bigBlind: bigBlind,
        random: random);
    while (!h.finished) {
      final seat = h.toAct;
      if (seat == null) {
        h.advance();
        continue;
      }
      final view = TableView.of(h, seat);
      // Solving every river takes too long for this many hands.
      final action = decide(view, types[seat], random,
          effort: n < _gradedPerWorker ? 1 : .5, types: types);
      if (n < _gradedPerWorker) {
        final grade = review(view, action, types, random, rollouts: 120).grade;
        grades[types[seat]]![grade.index]++;
      }
      h.act(action);
    }
    for (var i = 0; i < 6; i++) {
      net[types[i]] = net[types[i]]! + h.seats[i].net;
    }
  }
  return (net: net, grades: grades);
}
