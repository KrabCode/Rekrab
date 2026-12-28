// Plays every starting hand out in each chart's spot, in big blinds won
// against folding: dart run tool/hand_values.dart <open|vs> <seed> <seconds>
// Each line is: kind position raiser hand rollouts call raise callSquares
// raiseSquares, with - for no raiser
import 'dart:math';

import 'package:rekrab/bots/charts.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/engine/holdem.dart';

const _batch = 100;

void main(List<String> args) {
  final open = args[0] == 'open';
  final random = Random(int.parse(args[1]));
  final seconds = int.parse(args[2]);
  final spots = [
    if (open)
      for (final p in [0, 1, 3, 4, 5]) ChartSpot(ChartKind.open, p)
    else
      for (final p in [4, 5, 0, 1, 2])
        for (final raiser in raisersBefore(p)) ChartSpot.vsRaise(p, raiser)
  ];
  final names = <String, List<int>>{
    for (var a = 0; a < 52; a++)
      for (var b = 0; b < a; b++) handName([a, b]): [a, b]
  };
  final sums = <String, List<double>>{};
  final watch = Stopwatch()..start();
  while (watch.elapsed.inSeconds < seconds) {
    for (final spot in spots) {
      for (final MapEntry(key: name, value: hole) in names.entries) {
        final (view, types) = _deal(spot, hole, random);
        final to = view.preflopRaises == 0
            ? (view.bigBlind * (spot.position == 1 ? 3 : 2.5)).round()
            : (view.currentBet * (spot.position == 1 || spot.position == 2 ? 4 : 3)).round();
        final results = playOut(
            view,
            [const PlayerAction.call(), PlayerAction.raise(to)],
            types,
            random.nextInt(1 << 31),
            _batch);
        final raiser = spot.raiser == null ? '-' : positionName(spot.raiser!);
        final s = sums['${spot.kind.name} ${positionName(spot.position)} '
            '$raiser $name'] ??= List.filled(5, 0);
        s[0] += _batch;
        for (var o = 0; o < 2; o++) {
          for (final chips in results[o]) {
            final bb = chips / view.bigBlind;
            s[1 + o] += bb;
            s[3 + o] += bb * bb;
          }
        }
      }
    }
  }
  sums.forEach((k, s) {
    // ignore: avoid_print
    print('$k ${s[0].round()} ${s.skip(1).map((x) => x.toStringAsFixed(1)).join(' ')}');
  });
}

/// Folds to the hero, or to the raiser and then the hero.
(TableView, List<PlayerType?>) _deal(
    ChartSpot spot, List<int> hole, Random random) {
  while (true) {
    final types = [
      for (var i = 0; i < 6; i++) PlayerType.values[random.nextInt(4)]
    ];
    // Seat 0 has the button, so seats and positions are the same.
    final rest = [
      for (var c = 0; c < 52; c++)
        if (!hole.contains(c)) c
    ]..shuffle(random);
    final h = HoldemHand(
        stacks: List.filled(6, 1000),
        button: 0,
        smallBlind: 5,
        bigBlind: 10,
        deck: rest);
    h.seats[spot.position].hole = hole;
    while (h.toAct != spot.position) {
      h.act(h.toAct == spot.raiser
          ? const PlayerAction.raise(25)
          : const PlayerAction.fold());
    }
    final view = TableView.of(h, spot.position);
    // Skip raisers who are much tighter or looser than the chart assumes.
    if (chartSpot(view, types)!.raiser == spot.raiser) return (view, types);
  }
}
