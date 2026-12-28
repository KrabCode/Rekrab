import 'dart:math';

import '../engine/evaluator.dart';
import '../engine/holdem.dart';
import 'charts.dart';
import 'ranges.dart';
import 'table_view.dart';

/// The four classic styles: loose-passive, tight-passive, tight-aggressive and
/// loose-aggressive. The regular plays close to theory instead.
enum PlayerType { station, nit, tag, lag, reg }

/// An estimate of what an opponent holds, from their actions alone.
class Read {
  const Read(this.from, this.to, this.strength);

  /// Preflop percentile band.
  final double from;
  final double to;

  /// How much postflop action points at a made hand. 0 is no information.
  final int strength;

  /// Samples a plausible holding that avoids [used] cards.
  List<int> sample(Set<int> used, List<int> board, Random random) {
    // Some strong lines are bluffs, so part of the range stays unweighted.
    final tries = random.nextInt(4) == 0 ? 1 : 1 + strength;
    var best = _sampleOne(used, random);
    if (tries == 1 || board.isEmpty) return best;
    var bestScore = evaluate([...best, ...board]);
    for (var i = 1; i < tries; i++) {
      final next = _sampleOne(used, random);
      final score = evaluate([...next, ...board]);
      if (score > bestScore) {
        best = next;
        bestScore = score;
      }
    }
    return best;
  }

  List<int> _sampleOne(Set<int> used, Random random) {
    var hole = const <int>[];
    for (var i = 0; i < 300; i++) {
      final a = random.nextInt(52), b = random.nextInt(52);
      if (a == b || used.contains(a) || used.contains(b)) continue;
      hole = [a, b];
      final p = percentileOf(hole);
      if (p >= from && p <= to) return hole;
    }
    if (hole.isNotEmpty) return hole;
    final free = [for (var c = 0; c < 52; c++) if (!used.contains(c)) c]
      ..shuffle(random);
    return free.take(2).toList();
  }
}

/// [types] sharpens the read when the opponent's type is known.
Read readOpponent(TableView view, int seat, {List<PlayerType?>? types}) {
  final type = types?[seat];
  final loose = type == PlayerType.station;
  final ranges = switch (type) {
    PlayerType.nit => tightRanges,
    PlayerType.lag => looseRanges,
    _ => solidRanges,
  };
  var from = 0.0, to = 1.0;
  var raises = 0;
  var raiser = 0;
  var size = 1.0;
  var opened = false;
  var strength = 0.0;

  for (final e in view.events) {
    final mine = e.seat == seat;
    if (e.street == Street.preflop) {
      if (e.isAggressive) {
        raises++;
        raiser = view.positionOf(e.seat);
        size = e.to / view.bigBlind;
      }
      if (!mine) continue;
      final position = view.positionOf(seat);
      if (e.isAggressive) {
        if (raises == 1) opened = true;
        from = 0;
        to = switch (raises) {
          1 => loose ? .10 : ranges.open[position],
          2 => switch (type) {
              PlayerType.nit => .04,
              PlayerType.lag => .11,
              _ => .07,
            },
          // Without a known type, leave room for bluffs.
          3 => switch (type) {
              null => .06,
              PlayerType.lag => .04,
              _ => .03,
            },
          _ => .015,
        };
        if (e.to > view.bigBlind * 25) to = min(to, .08);
      } else if (e.kind == EventKind.call) {
        (from, to) = switch (raises) {
          0 => (.06, .60),
          1 => (
              .03,
              loose
                  ? (position == 1 || position == 2 ? .62 : .47)
                  : ranges.continueVsOpen(position, raiser, size) + .02
            ),
          2 => (
              .015,
              loose
                  ? .25
                  : ranges.continueVsThreeBet(position, opened: opened) + .015
            ),
          _ => (0, max(.05, ranges.keepThreeBet + .01)),
        };
      } else if (e.kind == EventKind.check) {
        (from, to) = (.08, 1);
      }
    } else if (mine) {
      strength += switch (e.kind) {
        EventKind.bet => loose ? 2 : (type == PlayerType.lag ? .7 : 1),
        EventKind.raise => 2,
        // Stations only need a real hand to call a big bet after the flop.
        EventKind.call => !loose
            ? .5
            : e.street != Street.flop && e.added >= (e.potBefore - e.added) * .6
                ? 1
                : .25,
        _ => 0,
      };
      if (e.isAggressive && e.added > e.potBefore) strength += 1;
    }
  }
  return Read(from, to, min(strength.floor(), 5));
}

/// Which chart covers this pot, if any. Charts assume a solid raiser, so a
/// tighter or looser one is looked up as the position that opens as much.
ChartSpot? chartSpot(TableView view, List<PlayerType?> types) {
  final position = view.position;
  if (view.preflopRaises == 0) {
    return ChartSpot(
        view.limpers > 0 ? ChartKind.limped : ChartKind.open, position);
  }
  final raiser = view.positionOf(view.lastAggressor!);
  if (view.preflopRaises == 2) {
    if (view.hasRaised) {
      if (!reraisersAfter(position).contains(raiser)) return null;
      final tight =
          readOpponent(view, view.lastAggressor!, types: types).to <= .05;
      return ChartSpot.vsReraise(position, tight ? tightRaiser : raiser);
    }
    final acted = view.preflop
        .any((e) => e.seat == view.seat && e.kind != EventKind.blind);
    return acted || position == 3 || position == 4
        ? null
        : ChartSpot(ChartKind.cold, position);
  }
  if (view.preflopRaises > 2) return null;
  final charted = raisersBefore(position);
  // Limping and then facing a raise has no chart.
  if (!charted.contains(raiser)) return null;
  final share = readOpponent(view, view.lastAggressor!, types: types).to;
  double gap(int p) => (solidRanges.open[p] - share).abs();
  var closest = raiser;
  for (final p in charted) {
    // Only the SB plays out of position against the BB.
    if (p != 1 && gap(p) < gap(closest) - .02) closest = p;
  }
  return ChartSpot.vsRaise(position, closest);
}

/// Share of the pot won on average at showdown against [reads].
double equity(List<int> hole, List<int> board, List<Read> reads, Random random,
    int iterations) {
  var total = 0.0;
  for (var i = 0; i < iterations; i++) {
    final used = {...hole, ...board};
    final others = <List<int>>[];
    for (final read in reads) {
      final cards = read.sample(used, board, random);
      used.addAll(cards);
      others.add(cards);
    }
    total += potShare(hole, others, runOut(board, used, random));
  }
  return total / iterations;
}

List<int> runOut(List<int> board, Set<int> used, Random random) {
  final full = [...board];
  while (full.length < 5) {
    final card = random.nextInt(52);
    if (used.add(card)) full.add(card);
  }
  return full;
}

double potShare(List<int> hole, List<List<int>> others, List<int> board) {
  final mine = evaluate([...hole, ...board]);
  var ties = 1;
  for (final other in others) {
    final score = evaluate([...other, ...board]);
    if (score > mine) return 0;
    if (score == mine) ties++;
  }
  return 1 / ties;
}
