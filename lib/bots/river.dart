import 'dart:math';
import 'dart:typed_data';

import '../engine/evaluator.dart';
import '../engine/holdem.dart';
import 'tracked_ranges.dart';
import 'table_view.dart';

/// Solves the river against one regular. No more cards come, so every hand
/// both players could have fits in, and nothing is left to chance.

/// What each option is worth in chips from here, where folding is 0, and the
/// share of the pot the hand wins at showdown.
typedef RiverSolution = ({List<double> values, double equity});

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
        _view.hole.contains(combos[c].$1) &&
        _view.hole.contains(combos[c].$2));
    return (values: _game.values(me), equity: _game.equity(me));
  }
}

/// Compares hands sorted from weak to strong with all the hands of the other
/// player in one go, leaving out those that share a card.
class _Showdown {
  _Showdown(List<int> order, List<int> scores)
      : first = Uint8List.fromList([for (final c in order) combos[c].$1]),
        second = Uint8List.fromList([for (final c in order) combos[c].$2]) {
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
      for (var i = 0; i < combos.length; i++)
        if (!view.board.contains(combos[i].$1) &&
            !view.board.contains(combos[i].$2))
          i: evaluate([combos[i].$1, combos[i].$2, ...view.board])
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
