import 'dart:math';

import '../engine/cards.dart';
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
  Read(this.from, this.to, this.strength, [this.weights]);

  /// Preflop percentile band.
  final double from;
  final double to;

  /// How likely each kind of starting hand is, when that is known better than
  /// a band.
  final List<double>? weights;

  /// How much postflop action points at a made hand. 0 is no information.
  final int strength;

  /// Samples a plausible holding that avoids [used] cards.
  List<int> sample(CardSet used, List<int> board, Random random) {
    // Some strong lines are bluffs, so part of the range stays unweighted.
    final tries = random.nextInt(4) == 0 ? 1 : 1 + strength;
    var best = _sampleOne(used, random);
    if (tries == 1 || board.isEmpty) return best;
    var bestScore = evaluate(best, board);
    for (var i = 1; i < tries; i++) {
      final next = _sampleOne(used, random);
      final score = evaluate(next, board);
      if (score > bestScore) {
        best = next;
        bestScore = score;
      }
    }
    return best;
  }

  /// Where the band starts and ends in [handsByStrength].
  late final _first = _countBelow((p) => p < from);
  late final _last = _countBelow((p) => p <= to);

  /// The running total of the weights, times how many ways there are to hold
  /// each kind of hand.
  late final _totals = () {
    var total = 0.0;
    return [
      for (var i = 0; i < 169; i++)
        total += weights![i] * handsOfClass[i].length
    ];
  }();

  List<int> _pick(Random random) {
    if (weights == null) {
      return handsByStrength[_first + random.nextInt(_last - _first)];
    }
    final roll = random.nextDouble() * _totals.last;
    var low = 0, high = 168;
    while (low < high) {
      final middle = (low + high) >> 1;
      if (_totals[middle] > roll) {
        high = middle;
      } else {
        low = middle + 1;
      }
    }
    final hands = handsOfClass[low];
    return hands[random.nextInt(hands.length)];
  }

  List<int> _sampleOne(CardSet used, Random random) {
    if (weights != null || _last > _first) {
      for (var i = 0; i < 50; i++) {
        final hand = _pick(random);
        if (!used.contains(hand[0]) && !used.contains(hand[1])) return hand;
      }
    }
    // Nothing that fits is left.
    final free = [for (var c = 0; c < 52; c++) if (!used.contains(c)) c]
      ..shuffle(random);
    return free.take(2).toList();
  }
}

int _countBelow(bool Function(double percentile) test) {
  var low = 0, high = handsByStrength.length;
  while (low < high) {
    final middle = (low + high) >> 1;
    if (test(percentileOf(handsByStrength[middle]))) {
      low = middle + 1;
    } else {
      high = middle;
    }
  }
  return low;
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
  return Read(from, to, min(strength.floor(), 5),
      type == PlayerType.reg ? _regWeights(view, seat) : null);
}

/// The spot [view] is in, if it was solved or has a chart. The solver knows
/// balanced raisers, so a tighter or looser one is looked up as the position
/// that opens as much.
ChartSpot? chartSpot(TableView view, List<PlayerType?> types) =>
    _spotAt(view, view.seat, view.preflop.toList(), types);

/// Where [seat] was after [events].
ChartSpot? _spotAt(TableView view, int seat, List<HandEvent> events,
    List<PlayerType?> types) {
  final position = view.positionOf(seat);
  final raises = events.where((e) => e.isAggressive).toList();
  if (raises.isEmpty) {
    final limped = events.any((e) => e.kind == EventKind.call);
    return ChartSpot(limped ? ChartKind.limped : ChartKind.open, position);
  }
  final big = raises.first.to >= view.bigBlind * 2.75;
  final opener = view.positionOf(raises.first.seat);
  final last = raises.last.seat;
  final raiser = view.positionOf(last);
  ChartSpot? known(ChartSpot spot) => spot.exists ? spot : null;

  switch (raises.length) {
    case 1:
      final before = raisersBefore(position);
      // Limping and then facing a raise was not solved.
      if (!before.contains(raiser)) return null;
      var closest = raiser;
      if (!_isBalanced(types[last])) {
        final share = readOpponent(view, last, types: types).to;
        double gap(int p) => (solidRanges.open[p] - share).abs();
        for (final p in before) {
          // Only the SB plays out of position against the BB.
          if (p != 1 && gap(p) < gap(closest) - .02) closest = p;
        }
      }
      return ChartSpot.vsRaise(position, closest, big: big);
    case 2 when raises.first.seat == seat:
      final tight = types[last] == PlayerType.nit;
      return known(ChartSpot.vsReraise(position, tight ? tightRaiser : raiser,
          big: big));
    case 2:
      final acted =
          events.any((e) => e.seat == seat && e.kind != EventKind.blind);
      return acted
          ? null
          : known(ChartSpot(ChartKind.cold, position,
              raiser: raiser, opener: opener, big: big));
    case 3 when raises[1].seat == seat && raiser == opener:
      return types[last] == PlayerType.nit
          ? null
          : known(ChartSpot(ChartKind.vsFourBet, position,
              raiser: raiser, big: big));
  }
  return null;
}

/// Raises about as often as the solver.
bool _isBalanced(PlayerType? type) =>
    type == null || type == PlayerType.tag || type == PlayerType.reg;

final _balanced = List<PlayerType?>.filled(6, PlayerType.reg);

/// How likely the regular is to have played each kind of hand this way before
/// the flop. The most likely one counts as 1.
List<double> _regWeights(TableView view, int seat) {
  final weights = List.filled(169, 1.0);
  final before = <HandEvent>[];
  for (final e in view.preflop) {
    if (e.seat == seat && e.kind != EventKind.blind) {
      final spot = _spotAt(view, seat, before, _balanced);
      final solved = spot?.solved;
      final chart = spot?.chart;
      for (var i = 0; i < 169; i++) {
        final double share;
        if (solved != null) {
          share = e.isAggressive ? solved.raiseShare[i] : solved.callShare[i];
        } else if (chart != null) {
          final raises = chart.raise.contains(nameOfClass(i));
          share = e.isAggressive == raises &&
                  (e.kind != EventKind.call ||
                      chart.call.contains(nameOfClass(i)))
              ? 1
              : 0;
        } else {
          share = percentileOfClass(i) <= (e.isAggressive ? .03 : .08) ? 1 : 0;
        }
        // Nothing is ever ruled out completely.
        weights[i] *= max(share, .002);
      }
    }
    before.add(e);
  }
  final most = weights.reduce(max);
  return [for (final w in weights) w / most];
}

/// Share of the pot won on average at showdown against [reads].
double equity(List<int> hole, List<int> board, List<Read> reads, Random random,
    int iterations) {
  var total = 0.0;
  final known = CardSet(hole)..addAll(board);
  for (var i = 0; i < iterations; i++) {
    final used = CardSet.of(known);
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

List<int> runOut(List<int> board, CardSet used, Random random) {
  final full = [...board];
  while (full.length < 5) {
    final card = random.nextInt(52);
    if (used.add(card)) full.add(card);
  }
  return full;
}

double potShare(List<int> hole, List<List<int>> others, List<int> board) {
  final mine = evaluate(hole, board);
  var ties = 1;
  for (final other in others) {
    final score = evaluate(other, board);
    if (score > mine) return 0;
    if (score == mine) ties++;
  }
  return 1 / ties;
}
