// Plays every starting hand out in each chart's spot, in big blinds won
// against folding: dart run tool/hand_values.dart <open|vs|again> <seed>
// <seconds> [stacks in big blinds, 100 if left out]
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
  final random = Random(int.parse(args[1]));
  final seconds = int.parse(args[2]);
  final stack = args.length > 3 ? int.parse(args[3]) : 100;
  final spots = [
    if (args[0] == 'open')
      for (final p in [0, 1, 3, 4, 5]) ChartSpot(ChartKind.open, p)
    else if (args[0] == 'again') ...[
      for (final p in [3, 4, 5, 0, 1])
        for (final raiser in reraisersAfter(p)) ChartSpot.vsReraise(p, raiser),
      for (final p in [5, 0, 1, 2]) ChartSpot(ChartKind.cold, p),
    ] else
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
        final (view, types) = _deal(spot, hole, random, stack);
        final outOfPosition = spot.position == 1 || spot.position == 2;
        final to = switch (view.preflopRaises) {
          0 => view.bigBlind * (spot.position == 1 ? 3 : 2.5),
          1 => view.currentBet * (outOfPosition ? 4 : 3),
          _ => view.currentBet * 2.4,
        }
            .round();
        final results = playOut(
            view,
            [const PlayerAction.call(), PlayerAction.raise(to)],
            types,
            random.nextInt(1 << 31),
            _batch);
        final raiser = switch (spot.raiser) {
          null => '-',
          tightRaiser => 'tight',
          final seat => positionName(seat),
        };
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

/// Everyone folds except the hero and those who raise in this spot.
(TableView, List<PlayerType?>) _deal(
    ChartSpot spot, List<int> hole, Random random, int stack) {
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
        stacks: List.filled(6, stack * 10),
        button: 0,
        smallBlind: 5,
        bigBlind: 10,
        deck: rest);
    h.seats[spot.position].hole = hole;
    final raisers = _raisers(spot, random);
    for (final seat in raisers) {
      while (h.toAct != seat) {
        h.act(const PlayerAction.fold());
      }
      final blind = seat == 1 || seat == 2;
      h.act(PlayerAction.raise(h.currentBet == h.bigBlind
          ? 25
          : (h.currentBet * (blind ? 3.8 : 3)).round()));
    }
    while (h.toAct != spot.position) {
      h.act(const PlayerAction.fold());
    }
    final view = TableView.of(h, spot.position);
    // Skip raisers who are much tighter or looser than the chart assumes.
    if (spot.kind == ChartKind.cold ||
        chartSpot(view, types)!.raiser == spot.raiser) {
      return (view, types);
    }
  }
}

/// Who raises before the hero decides, in order.
List<int> _raisers(ChartSpot spot, Random random) {
  const order = [3, 4, 5, 0, 1, 2];
  switch (spot.kind) {
    case ChartKind.vsRaise:
      return [spot.raiser!];
    case ChartKind.vsReraise:
      final after = reraisersAfter(spot.position)..remove(tightRaiser);
      return [
        spot.position,
        spot.raiser == tightRaiser
            ? after[random.nextInt(after.length)]
            : spot.raiser!,
      ];
    case ChartKind.cold:
      final before = order.sublist(0, order.indexOf(spot.position))
        ..shuffle(random);
      return before.take(2).toList()
        ..sort((a, b) => order.indexOf(a) - order.indexOf(b));
    default:
      return const [];
  }
}
