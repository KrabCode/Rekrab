import 'dart:math';
import 'dart:typed_data';

import '../engine/cards.dart';
import '../engine/evaluator.dart';
import '../engine/holdem.dart';
import 'ranges.dart';
import 'reads.dart';
import 'reg.dart';
import 'reg_solved.dart';
import 'table_view.dart';

/// Solves the river against one regular. No more cards come, so every hand
/// both players could have fits in, and nothing is left to chance.

/// What each option is worth in chips from here, where folding is 0, and the
/// share of the pot the hand wins at showdown.
typedef RiverSolution = ({List<double> values, double equity});

bool canSolveRiver(TableView view, List<PlayerType?> types) =>
    view.street == Street.river &&
    view.opponents.length == 1 &&
    types[view.opponents.single] == PlayerType.reg;

RiverSolution solveRiver(TableView view, List<PlayerAction> options,
        {int iterations = riverRounds}) =>
    (RiverSolver(view, options)..run(iterations)).solution;

const riverRounds = 300;

/// For solving a little at a time.
class RiverSolver {
  RiverSolver(this._view, List<PlayerAction> options) {
    final ranges = trackRanges(_view);
    _game = _River(_view, options, ranges[_view.seat]!,
        ranges[_view.opponents.single]!);
  }

  final TableView _view;
  late final _River _game;
  int rounds = 0;

  void run(int more) {
    for (var n = 0; n < more; n++) {
      _game.iterate(++rounds);
    }
  }

  RiverSolution get solution {
    final me = _game.order.indexWhere((c) =>
        _view.hole.contains(_combos[c].$1) &&
        _view.hole.contains(_combos[c].$2));
    return (values: _game.values(me), equity: _game.equity(me));
  }
}

final _combos = [
  for (var a = 0; a < 52; a++)
    for (var b = a + 1; b < 52; b++) (a, b)
];

// ---- What both could have ----

/// How likely each of the 1326 hands is for the two players left, if both have
/// played like the regular.
Map<int, Float64List> trackRanges(TableView view) {
  final board = {...view.board};
  final types = List<PlayerType?>.filled(6, PlayerType.reg);
  final seats = [view.seat, view.opponents.single];
  final ranges = <int, Float64List>{};
  for (final seat in seats) {
    final weights = readOpponent(view, seat, types: types).weights!;
    final range = ranges[seat] = Float64List(_combos.length);
    for (var i = 0; i < range.length; i++) {
      final (a, b) = _combos[i];
      if (board.contains(a) || board.contains(b)) continue;
      range[i] = weights[classOf([a, b])];
    }
  }

  final random = Random(1);
  final rest = [
    for (var c = 0; c < 52; c++)
      if (!board.contains(c)) c
  ];
  final added = List.filled(view.stacks.length, 0);
  for (final e in view.events) {
    added[e.seat] += e.added;
  }
  final hand = HoldemHand(
      stacks: [
        for (var s = 0; s < added.length; s++) view.stacks[s] + added[s]
      ],
      button: view.button,
      smallBlind: view.smallBlind,
      bigBlind: view.bigBlind,
      deck: [...rest.take(12), ...view.board, ...rest.skip(12)]);
  for (final e in view.events) {
    if (e.kind == EventKind.blind) continue;
    while (hand.toAct == null && !hand.finished) {
      hand.advance();
    }
    final range = ranges[e.seat];
    if (range != null && e.street != Street.preflop) {
      final other = ranges[seats.firstWhere((s) => s != e.seat)]!;
      _narrow(hand, e, range, other, random);
    }
    hand.act(switch (e.kind) {
      EventKind.fold => const PlayerAction.fold(),
      EventKind.check || EventKind.call => const PlayerAction.call(),
      _ => PlayerAction.raise(e.to),
    });
  }
  return ranges;
}

/// Weighs every hand in [range] by how often the regular does [e] with it.
void _narrow(HoldemHand hand, HandEvent e, Float64List range,
    Float64List other, Random random) {
  final board = List.of(hand.board);
  final all = [
    for (var i = 0; i < range.length; i++)
      if (!board.contains(_combos[i].$1) && !board.contains(_combos[i].$2)) i
  ];
  final equity = Float64List(range.length);
  final met = Float64List(range.length);
  for (final full in _runOuts(board, random)) {
    _meet(full, all, other, (i, win, tie, total) {
      equity[i] += win + tie / 2;
      met[i] += total;
    });
  }
  final ahead = Float64List(range.length);
  _meet(board, all, other, (i, win, tie, total) {
    ahead[i] = total > 0 ? (win + tie / 2) / total : .5;
  });
  for (final i in all) {
    equity[i] = met[i] > 0 ? equity[i] / met[i] : .5;
  }

  final ranked = [...all]..sort((a, b) => equity[b].compareTo(equity[a]));
  final total = ranked.fold(0.0, (sum, i) => sum + range[i]);
  var above = 0.0;
  final next = Float64List(range.length);
  for (var from = 0; from < ranked.length;) {
    var to = from;
    var same = 0.0;
    while (to < ranked.length && equity[ranked[to]] == equity[ranked[from]]) {
      same += range[ranked[to++]];
    }
    final rank = total > 0 ? (above + same / 2) / total : .5;
    for (; from < to; from++) {
      final i = ranked[from];
      if (range[i] == 0) continue;
      final (a, b) = _combos[i];
      hand.seats[e.seat].hole = [a, b];
      final view = TableView.of(hand, e.seat);
      final share = _shareOf(
          view, e, RegSpot.known(equity[i], ahead[i], rank));
      // Nobody plays exactly by the trees.
      next[i] = range[i] * max(share, .02);
    }
    above += same;
  }
  range.setAll(0, next);
}

double _shareOf(TableView view, HandEvent e, RegSpot spot) {
  final mix =
      view.opponents.length == 1 ? solvedMix(regSolved, view, spot) : null;
  if (mix == null) {
    // Not solved: strong hands bet and raise, and a call needs its price.
    if (e.isAggressive) return spot.rank < .3 ? 1 : .2;
    if (e.kind == EventKind.call) return spot.equity >= view.potOdds ? 1 : .1;
    return spot.rank < .15 ? .5 : 1;
  }
  if (view.toCall > 0) return e.isAggressive ? mix[2] : mix[1];
  if (!e.isAggressive) return mix[0];
  if (mix.length < 3) return mix[1];
  final size = e.added / view.pot;
  return size < .45 ? mix[1] : (size > .6 ? mix[2] : (mix[1] + mix[2]) / 2);
}

Iterable<List<int>> _runOuts(List<int> board, Random random) sync* {
  if (board.length == 5) {
    yield board;
  } else if (board.length == 4) {
    for (var c = 0; c < 52; c++) {
      if (!board.contains(c)) yield [...board, c];
    }
  } else {
    for (var n = 0; n < 40; n++) {
      yield runOut(board, CardSet(board), random);
    }
  }
}

/// Tells for each hand how much of [other] it beats, ties and meets at all.
void _meet(List<int> board, List<int> hands, Float64List other,
    void Function(int hand, double win, double tie, double total) tell) {
  final scores = <int, int>{};
  for (final i in hands) {
    final (a, b) = _combos[i];
    if (board.contains(a) || board.contains(b)) continue;
    scores[i] = evaluate([a, b, ...board]);
  }
  final order = scores.keys.toList()
    ..sort((a, b) => scores[a]!.compareTo(scores[b]!));
  final table = _Showdown(order, [for (final i in order) scores[i]!]);
  final reach = Float64List(order.length);
  for (var n = 0; n < order.length; n++) {
    reach[n] = other[order[n]];
  }
  table.run(reach, (n, win, tie, total) => tell(order[n], win, tie, total));
}

/// Compares hands sorted from weak to strong with all the hands of the other
/// player in one go, leaving out those that share a card.
class _Showdown {
  _Showdown(List<int> order, List<int> scores)
      : first = Uint8List.fromList([for (final c in order) _combos[c].$1]),
        second = Uint8List.fromList([for (final c in order) _combos[c].$2]) {
    for (var n = 0; n < scores.length;) {
      var to = n;
      while (to < scores.length && scores[to] == scores[n]) {
        to++;
      }
      ends.add(n = to);
    }
  }

  final Uint8List first, second;

  /// Where each group of equally strong hands ends.
  final ends = <int>[];

  final _all = Float64List(52), _below = Float64List(52);
  final _same = Float64List(52);

  void run(Float64List reach,
      void Function(int n, double win, double tie, double total) tell) {
    _all.fillRange(0, 52, 0);
    _below.fillRange(0, 52, 0);
    var all = 0.0, below = 0.0;
    for (var n = 0; n < reach.length; n++) {
      final r = reach[n];
      all += r;
      _all[first[n]] += r;
      _all[second[n]] += r;
    }
    var from = 0;
    for (final to in ends) {
      var same = 0.0;
      for (var n = from; n < to; n++) {
        final r = reach[n];
        same += r;
        _same[first[n]] += r;
        _same[second[n]] += r;
      }
      for (var n = from; n < to; n++) {
        final a = first[n], b = second[n];
        // Both cards at once is only the hand itself, taken off twice.
        tell(n, below - _below[a] - _below[b],
            same - _same[a] - _same[b] + reach[n],
            all - _all[a] - _all[b] + reach[n]);
      }
      for (var n = from; n < to; n++) {
        final r = reach[n];
        _below[first[n]] += r;
        _below[second[n]] += r;
        _same[first[n]] = 0;
        _same[second[n]] = 0;
      }
      below += same;
      from = to;
    }
  }
}

// ---- The game from here ----

class _Node {
  _Node(this.player, this.added, this.next, int hands)
      : regrets = [for (final _ in next) Float64List(hands)],
        plays = [for (final _ in next) Float64List(hands)];

  /// Who acts, 0 for the one asking, or who folded, or -1 for a showdown.
  final int player;

  /// Chips put in from here.
  final List<int> added;
  final List<_Node> next;
  final List<Float64List> regrets, plays;
}

/// Counterfactual regret minimisation, CFR+, with every hand at once.
class _River {
  _River(TableView view, List<PlayerAction> options, Float64List own,
      Float64List other)
      : pot = view.pot,
        bets = [view.bets[view.seat], view.bets[view.opponents.single]] {
    final villain = view.opponents.single;
    most = min(bets[0] + view.stack, bets[1] + view.stacks[villain]);
    final scores = <int, int>{
      for (var i = 0; i < _combos.length; i++)
        if (!view.board.contains(_combos[i].$1) &&
            !view.board.contains(_combos[i].$2))
          i: evaluate([_combos[i].$1, _combos[i].$2, ...view.board])
    };
    order = scores.keys.toList()
      ..sort((a, b) => scores[a]!.compareTo(scores[b]!));
    showdown = _Showdown(order, [for (final i in order) scores[i]!]);
    start = [
      Float64List.fromList([for (final i in order) own[i]]),
      Float64List.fromList([for (final i in order) other[i]]),
    ];
    final raised = view.events
        .where((e) => e.street == Street.river && e.isAggressive)
        .length;
    final checked = view.events.any((e) =>
        e.street == Street.river &&
        e.seat == villain &&
        e.kind == EventKind.check);
    root = _Node(0, const [0, 0], [
      for (final o in options)
        switch (o.move) {
          Move.fold => _end(0, bets),
          // Checking behind ends the hand.
          Move.call => view.toCall > 0 || checked
              ? _end(-1, [min(bets[1], most), bets[1]])
              : _toAct(1, bets, raised, checked: true),
          Move.raise =>
            _toAct(1, [min(o.to, most), bets[1]], raised + 1),
        }
    ], order.length);
  }

  final int pot;
  final List<int> bets;

  /// The most either can have in front of them.
  late final int most;
  late final List<int> order;
  late final _Showdown showdown;
  late final List<Float64List> start;
  late final _Node root;

  _Node _end(int player, List<int> now) => _Node(
      player, [now[0] - bets[0], now[1] - bets[1]], const [], 0);

  _Node _toAct(int player, List<int> now, int raises, {bool checked = false}) {
    final high = max(now[0], now[1]);
    final toCall = high - now[player];
    final size = pot + now[0] - bets[0] + now[1] - bets[1] + toCall;
    List<int> after(int to) => player == 0 ? [to, now[1]] : [now[0], to];
    final raisesTo = <int>{
      if (high < most && raises < 3)
        for (final f in toCall > 0 ? const [.8] : const [.33, .75, 1.5])
          // A bet of most of the stack is all in.
          high + size * f >= now[player] + (most - now[player]) * .6
              ? most
              : high + (size * f).round(),
    };
    return _Node(player, const [0, 0], [
      if (toCall > 0) _end(player, now),
      toCall > 0 || checked
          ? _end(-1, after(high))
          : _toAct(1 - player, now, raises, checked: true),
      for (final to in raisesTo) _toAct(1 - player, after(to), raises + 1),
    ], order.length);
  }

  void iterate(int n) {
    for (final player in const [0, 1]) {
      _walk(root, player, start[player], start[1 - player], n.toDouble());
    }
  }

  /// Every now and then someone does anything, so there is always an answer
  /// to rare moves.
  static const _slip = .02;

  List<Float64List> _mix(List<Float64List> parts, {double slip = 0}) {
    final hands = parts.first.length;
    final result = [for (final _ in parts) Float64List(hands)];
    for (var h = 0; h < hands; h++) {
      var sum = 0.0;
      for (final p in parts) {
        sum += p[h];
      }
      for (var a = 0; a < parts.length; a++) {
        final share = sum > 0 ? parts[a][h] / sum : 1 / parts.length;
        result[a][h] = share * (1 - slip) + slip / parts.length;
      }
    }
    return result;
  }

  Float64List _times(Float64List a, Float64List b) {
    final result = Float64List(a.length);
    for (var i = 0; i < a.length; i++) {
      result[i] = a[i] * b[i];
    }
    return result;
  }

  /// What [node] is worth to each hand of [player], times how often the other
  /// one gets here.
  Float64List _walk(_Node node, int player, Float64List own, Float64List other,
      double weight) {
    if (node.next.isEmpty) return _result(node, player, other);
    final mix = _mix(node.regrets, slip: _slip);
    final hands = other.length;
    final result = Float64List(hands);
    if (node.player != player) {
      for (var a = 0; a < mix.length; a++) {
        final part =
            _walk(node.next[a], player, own, _times(other, mix[a]), weight);
        for (var h = 0; h < hands; h++) {
          result[h] += part[h];
        }
      }
      return result;
    }
    final parts = <Float64List>[];
    for (var a = 0; a < mix.length; a++) {
      final part =
          _walk(node.next[a], player, _times(own, mix[a]), other, weight);
      parts.add(part);
      for (var h = 0; h < hands; h++) {
        result[h] += part[h] * mix[a][h];
      }
    }
    for (var a = 0; a < mix.length; a++) {
      final regrets = node.regrets[a], plays = node.plays[a];
      for (var h = 0; h < hands; h++) {
        regrets[h] = max(0, regrets[h] + parts[a][h] - result[h]);
        plays[h] += weight * own[h] * mix[a][h];
      }
    }
    return result;
  }

  Float64List _result(_Node node, int player, Float64List other) {
    final result = Float64List(other.length);
    final win = (pot + node.added[1 - player]).toDouble();
    final lose = -node.added[player].toDouble();
    if (node.player >= 0) {
      final value = node.player == player ? lose : win;
      showdown.run(other, (n, _, __, total) => result[n] = value * total);
    } else {
      final split = (win + lose) / 2;
      showdown.run(
          other,
          (n, beats, ties, total) => result[n] = win * beats +
              split * ties +
              lose * (total - beats - ties));
    }
    return result;
  }

  /// What the options are worth to hand [me] if it carries on in the best way.
  List<double> values(int me) {
    final met = _met(me);
    return [for (final n in root.next) _best(n, start[1])[me] / met];
  }

  double equity(int me) {
    var share = 0.0;
    showdown.run(start[1], (n, win, tie, total) {
      if (n == me && total > 0) share = (win + tie / 2) / total;
    });
    return share;
  }

  double _met(int me) {
    var met = 0.0;
    showdown.run(start[1], (n, _, __, total) {
      if (n == me) met = total;
    });
    return max(met, 1e-12);
  }

  Float64List _best(_Node node, Float64List other) {
    if (node.next.isEmpty) return _result(node, 0, other);
    if (node.player == 0) {
      final parts = [for (final n in node.next) _best(n, other)];
      final result = parts.first;
      for (final p in parts.skip(1)) {
        for (var h = 0; h < result.length; h++) {
          result[h] = max(result[h], p[h]);
        }
      }
      return result;
    }
    final mix = _mix(node.plays);
    final result = Float64List(other.length);
    for (var a = 0; a < mix.length; a++) {
      final part = _best(node.next[a], _times(other, mix[a]));
      for (var h = 0; h < result.length; h++) {
        result[h] += part[h];
      }
    }
    return result;
  }
}
