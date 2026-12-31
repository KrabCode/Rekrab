import 'dart:math';
import 'dart:typed_data';

import '../engine/evaluator.dart';
import '../engine/holdem.dart';
import 'habits.dart';
import 'reads.dart';
import 'solver_net.dart';
import 'table_view.dart';
import 'tracked_ranges.dart';

/// Solves the river against one opponent. No more cards come, so every hand
/// both players could have fits in, and nothing is left to chance. It starts
/// before anyone acted there, so it finds out by itself what the bets so far mean.
NetAnswer solveRiver(TableView view, List<PlayerAction> options,
        {int rounds = riverRounds, List<PlayerType?>? types}) =>
    (RiverSolver(view, options, types: types)..run(rounds)).solution();

const riverRounds = 200;

/// For solving a little at a time.
class RiverSolver {
  /// With [types] everyone has the hands of their type.
  RiverSolver(this._view, List<PlayerAction> options,
      {List<PlayerType?>? types}) {
    final ranges = trackRanges(_view, atRiver: true, types: types);
    _game = _River(_view, options, ranges[_view.seat]!,
        ranges[_view.opponents.single]!);
  }

  final TableView _view;
  late final _River _game;
  int _done = 0;

  void run(int rounds) {
    for (var n = 0; n < rounds; n++) {
      _game.iterate(++_done);
    }
  }

  /// What each option is worth in chips from here, where folding is 0, how often
  /// the solver picks it, and the share of the pot the hand wins at showdown.
  /// With a [habit] it is what they are worth against an opponent who has it.
  /// Nothing can be solved further after that.
  NetAnswer solution([Habit habit = const Habit()]) => _game.answer(habit);

  /// How often the opponent folds to each option, after [solution].
  List<double> get folds => _game.folds;
}

// ---- The game from here ----

class _Node {
  _Node(this.player, this.put, this.next, int hands)
      : regrets = [for (final _ in next) Float64List(hands)],
        plays = [for (final _ in next) Float64List(hands)],
        mix = [for (final _ in next) Float64List(hands)],
        reach = Float64List(next.isEmpty ? 0 : hands),
        result = Float64List(hands);

  /// Who acts, 0 for the one asking, or who folded, or -1 for a showdown.
  final int player;

  /// Chips each has put in on the river.
  final List<int> put;
  final List<_Node> next;

  /// Which of [next] really happened.
  int? taken;
  final List<Float64List> regrets, plays, mix;

  /// Used again every time, since making new lists takes longer than the sums.
  final Float64List reach, result;
}

/// Counterfactual regret minimisation, CFR+, with every hand at once.
class _River {
  _River(this.view, this.options, Float64List own, Float64List other)
      : put = view.bets[view.seat],
        pot = view.pot -
            view.bets[view.seat] -
            view.bets[view.opponents.single] {
    final villain = view.opponents.single;
    most = min(put + view.stack, view.bets[villain] + view.stacks[villain]);
    _line = _between(view, villain);
    // Hands that hardly ever get here only take time.
    final least = [own, other].map((r) => r.reduce(max) * .004).toList();
    final hole = [...view.hole]..sort();
    final scores = <int, int>{};
    for (var i = 0; i < combos.length; i++) {
      final (a, b) = combos[i];
      if (view.board.contains(a) || view.board.contains(b)) continue;
      final mine = a == hole[0] && b == hole[1];
      if (!mine && own[i] < least[0] && other[i] < least[1]) continue;
      scores[i] = evaluate([a, b, ...view.board]);
    }
    final order = scores.keys.toList()
      ..sort((a, b) => scores[a]!.compareTo(scores[b]!));
    hands = order.length;
    me = order.indexWhere(
        (i) => combos[i].$1 == hole[0] && combos[i].$2 == hole[1]);
    _first = Uint8List.fromList([for (final i in order) combos[i].$1]);
    _second = Uint8List.fromList([for (final i in order) combos[i].$2]);
    for (var n = 0; n < hands;) {
      var to = n;
      while (to < hands && scores[order[to]] == scores[order[n]]) {
        to++;
      }
      _ends.add(n = to);
    }
    start = [
      Float64List.fromList([
        for (var n = 0; n < hands; n++)
          n == me ? max(own[order[n]], least[0]) : own[order[n]]
      ]),
      Float64List.fromList([for (final i in order) other[i]]),
    ];
    root = _toAct(_line.isEmpty ? 0 : _line.first.$1, const [0, 0], 0, 0);
  }

  final TableView view;
  final List<PlayerAction> options;

  /// What was there before the river, and what the one asking put in since.
  final int pot, put;

  /// The most either can have in front of them.
  late final int most;

  /// Who did what so far, with the size of a bet or raise.
  late final List<(int, int?)> _line;
  late final int hands, me;
  late final List<Float64List> start;
  late final _Node root, asked;
  late List<double> folds;

  /// The hands from weak to strong, and where each group of equals ends.
  late final Uint8List _first, _second;
  final _ends = <int>[];
  final _all = Float64List(52), _below = Float64List(52);
  final _same = Float64List(52);

  /// What the two did, as if nobody else had been there. Someone may have bet
  /// and folded since. Calling that is a bet as far as the other one goes, and
  /// it can go on after what would have been the end for two.
  static List<(int, int?)> _between(TableView view, int villain) {
    final line = <(int, int?)>[];
    var high = 0;
    bool over() =>
        line.isNotEmpty &&
        line.last.$2 == null &&
        (high > 0 || line.length > 1);
    void reopen() {
      // Two checks, or a call.
      line.removeLast();
      if (high == 0) line.clear();
    }

    for (final e in view.events) {
      if (e.street != Street.river ||
          e.seat != view.seat && e.seat != villain) {
        continue;
      }
      if (over()) reopen();
      final player = e.seat == view.seat ? 0 : 1;
      if (line.isNotEmpty && line.last.$1 == player) line.removeLast();
      line.add((player, e.to > high ? e.to : null));
      high = max(high, e.to);
    }
    if (over()) reopen();
    if (line.isNotEmpty && line.last.$1 == 0) line.removeLast();
    return line;
  }

  _Node _end(int player, List<int> now) => _Node(player, now, const [], hands);

  /// [step] is how far along what really happened this is, or null elsewhere.
  _Node _toAct(int player, List<int> now, int raises, int? step,
      {bool checked = false}) {
    final high = max(now[0], now[1]);
    final toCall = high - now[player];
    final size = pot + now[0] + now[1] + toCall;
    List<int> after(int to) => player == 0 ? [to, now[1]] : [now[0], to];
    final here = step == _line.length;
    final did = step == null || here ? null : _line[step];
    final next = did == null ? null : step! + 1;
    final real = did?.$2 == null ? null : min(did!.$2!, most);
    final raisesTo = {
      if (here)
        for (final o in options)
          if (o.move == Move.raise) min(o.to, most),
      if (real != null) real,
      if (!here && high < most && raises < 3)
        for (final f in toCall > 0 ? const [.8] : const [.33, .75, 1.5])
          // A bet of most of the stack is all in.
          high + size * f >= now[player] + (most - now[player]) * .6
              ? most
              : high + (size * f).round(),
    }.toList();
    _Node call() => toCall > 0 || checked
        ? _end(-1, after(high))
        : _toAct(1 - player, now, raises,
            did != null && real == null ? next : null,
            checked: true);
    _Node raise(int to) => _toAct(
        1 - player, after(to), raises + 1, real == to ? next : null);
    if (here) {
      return asked = _Node(player, now, [
        for (final o in options)
          switch (o.move) {
            Move.fold => _end(player, now),
            Move.call => call(),
            Move.raise => raise(min(o.to, most)),
          }
      ], hands);
    }
    final node = _Node(player, now, [
      if (toCall > 0) _end(player, now),
      call(),
      for (final to in raisesTo) raise(to),
    ], hands);
    if (did != null) {
      node.taken = (toCall > 0 ? 1 : 0) +
          (real == null ? 0 : 1 + raisesTo.indexOf(real));
    }
    return node;
  }

  void iterate(int n) {
    for (final player in const [0, 1]) {
      _walk(root, player, start[player], start[1 - player], n.toDouble());
    }
  }

  /// Every now and then someone does anything, so there is always an answer
  /// to rare moves.
  static const _slip = .02;

  void _setMix(_Node node, List<Float64List> parts, double slip) {
    final count = parts.length, sum = node.reach;
    sum.fillRange(0, hands, 0);
    for (final p in parts) {
      for (var h = 0; h < hands; h++) {
        sum[h] += p[h];
      }
    }
    for (var h = 0; h < hands; h++) {
      sum[h] = sum[h] > 0 ? (1 - slip) / sum[h] : 0;
    }
    final least = slip / count, even = 1 / count;
    for (var a = 0; a < count; a++) {
      final p = parts[a], m = node.mix[a];
      for (var h = 0; h < hands; h++) {
        final s = sum[h];
        m[h] = s == 0 ? even : p[h] * s + least;
      }
    }
  }

  void _times(Float64List a, Float64List b, Float64List to) {
    for (var h = 0; h < hands; h++) {
      to[h] = a[h] * b[h];
    }
  }

  /// What [node] is worth to each hand of [player], times how often the other
  /// one gets here.
  Float64List _walk(_Node node, int player, Float64List own, Float64List other,
      double weight) {
    if (node.next.isEmpty) return _result(node, player, other);
    _setMix(node, node.regrets, _slip);
    final result = node.result, reach = node.reach, mix = node.mix;
    if (node.player != player) {
      for (var a = 0; a < mix.length; a++) {
        _times(other, mix[a], reach);
        final part = _walk(node.next[a], player, own, reach, weight);
        if (a == 0) {
          result.setAll(0, part);
          continue;
        }
        for (var h = 0; h < hands; h++) {
          result[h] += part[h];
        }
      }
      return result;
    }
    for (var a = 0; a < mix.length; a++) {
      final m = mix[a], plays = node.plays[a];
      for (var h = 0; h < hands; h++) {
        plays[h] += weight * (reach[h] = own[h] * m[h]);
      }
      final part = _walk(node.next[a], player, reach, other, weight);
      for (var h = 0; h < hands; h++) {
        result[h] = (a == 0 ? 0 : result[h]) + part[h] * m[h];
      }
    }
    for (var a = 0; a < mix.length; a++) {
      final regrets = node.regrets[a], part = node.next[a].result;
      for (var h = 0; h < hands; h++) {
        final r = regrets[h] + part[h] - result[h];
        regrets[h] = r > 0 ? r : 0;
      }
    }
    return result;
  }

  Float64List _result(_Node node, int player, Float64List other) {
    final win = (pot + node.put[1 - player]).toDouble();
    final lose = -node.put[player].toDouble();
    if (node.player >= 0) {
      final value = node.player == player ? lose : win;
      _met(other, node.result, value);
    } else {
      _showdown(other, node.result, win, lose);
    }
    return node.result;
  }

  /// How often each hand meets [reach], without the hands that share a card
  /// with it, times [value].
  void _met(Float64List reach, Float64List to, double value) {
    final total = _count(reach), all = _all;
    for (var h = 0; h < hands; h++) {
      // Both cards at once is only the hand itself, taken off twice.
      to[h] = value * (total - all[_first[h]] - all[_second[h]] + reach[h]);
    }
  }

  double _count(Float64List reach) {
    final all = _all..fillRange(0, 52, 0);
    var total = 0.0;
    for (var h = 0; h < hands; h++) {
      final r = reach[h];
      total += r;
      all[_first[h]] += r;
      all[_second[h]] += r;
    }
    return total;
  }

  /// Compares every hand with all of [reach] in one go.
  void _showdown(Float64List reach, Float64List to, double win, double lose) {
    final total = _count(reach), all = _all, below = _below, same = _same;
    below.fillRange(0, 52, 0);
    final half = (win - lose) / 2;
    var under = 0.0, from = 0;
    for (final end in _ends) {
      var level = 0.0;
      for (var h = from; h < end; h++) {
        final r = reach[h];
        level += r;
        same[_first[h]] += r;
        same[_second[h]] += r;
      }
      for (var h = from; h < end; h++) {
        final a = _first[h], b = _second[h], r = reach[h];
        final beats = under - below[a] - below[b];
        final ties = level - same[a] - same[b] + r;
        to[h] = lose * (total - all[a] - all[b] + r) +
            half * (2 * beats + ties);
      }
      for (var h = from; h < end; h++) {
        final r = reach[h], a = _first[h], b = _second[h];
        below[a] += r;
        below[b] += r;
        same[a] = 0;
        same[b] = 0;
      }
      under += level;
      from = end;
    }
  }

  /// What the options are worth to the one asking who carries on in the best
  /// way, against what the other one still has after everything they did.
  NetAnswer answer(Habit habit) {
    _settle(root);
    final own = [for (final m in asked.mix) m[me]];
    if (!identical(habit, const Habit())) {
      _stray(root, start[0], habit);
    }
    var node = root;
    var other = start[1];
    while (!identical(node, asked)) {
      if (node.player == 1) {
        final after = Float64List(hands);
        _times(other, node.mix[node.taken!], after);
        other = after;
      }
      node = node.next[node.taken!];
    }
    final met = _metBy(other);
    folds = [
      for (final n in asked.next)
        n.next.isEmpty || n.next.first.player != 1 || n.next.first.next.isNotEmpty
            ? 0
            : () {
                final gone = Float64List(hands);
                _times(other, n.mix.first, gone);
                return _metBy(gone) / met;
              }()
    ];
    return (
      values: [for (final n in asked.next) _best(n, 0, other)[me] / met + put],
      mix: own,
      equity: _equities(other)[me],
    );
  }

  double _metBy(Float64List other) {
    final all = Float64List(hands);
    _met(other, all, 1);
    return max(all[me], 1e-12);
  }

  Float64List _equities(Float64List other) {
    final won = Float64List(hands), met = Float64List(hands);
    _showdown(other, won, 1, 0);
    _met(other, met, 1);
    for (var h = 0; h < hands; h++) {
      won[h] = met[h] <= 1e-12 ? .5 : won[h] / met[h];
    }
    return won;
  }

  /// From here on everyone plays what they did on average.
  void _settle(_Node node) {
    if (node.next.isEmpty) return;
    _setMix(node, node.plays, 0);
    node.next.forEach(_settle);
  }

  /// Gives the other player a [habit] wherever they act. [mine] is how often
  /// the one asking gets here.
  void _stray(_Node node, Float64List mine, Habit habit) {
    if (node.next.isEmpty) return;
    if (node.player == 0) {
      for (var a = 0; a < node.next.length; a++) {
        final after = Float64List(hands);
        _times(mine, node.mix[a], after);
        _stray(node.next[a], after, habit);
      }
      return;
    }
    // From the end, since they go by what they will do next.
    for (final n in node.next) {
      _stray(n, mine, habit);
    }
    final met = Float64List(hands);
    _met(mine, met, 1);
    final equities = _equities(mine);
    final values = [
      for (final n in node.next) Float64List.fromList(_best(n, 1, mine))
    ];
    final moves = _moves(node);
    final int size = pot + 2 * max(node.put[0], node.put[1]);
    for (var h = 0; h < hands; h++) {
      if (met[h] <= 1e-12) continue;
      final mix = withHabit((
        values: [for (final v in values) v[h] / met[h] + node.put[1]],
        mix: [for (final m in node.mix) m[h]],
        equity: equities[h],
      ), moves, habit, size);
      for (var a = 0; a < mix.length; a++) {
        node.mix[a][h] = mix[a];
      }
    }
  }

  List<PlayerAction> _moves(_Node node) => [
        for (final n in node.next)
          if (n.next.isEmpty && n.player >= 0)
            const PlayerAction.fold()
          else if (max(n.put[0], n.put[1]) > max(node.put[0], node.put[1]))
            PlayerAction.raise(max(n.put[0], n.put[1]))
          else
            const PlayerAction.call()
      ];

  /// What [node] is worth to [player] who always takes the best option.
  Float64List _best(_Node node, int player, Float64List other) {
    if (node.next.isEmpty) return _result(node, player, other);
    final result = node.result;
    for (var a = 0; a < node.next.length; a++) {
      var reach = other;
      if (node.player != player) {
        _times(other, node.mix[a], reach = node.reach);
      }
      final part = _best(node.next[a], player, reach);
      for (var h = 0; h < hands; h++) {
        result[h] = a == 0
            ? part[h]
            : node.player == player
                ? max(result[h], part[h])
                : result[h] + part[h];
      }
    }
    return result;
  }
}
