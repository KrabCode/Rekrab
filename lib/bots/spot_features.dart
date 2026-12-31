import 'dart:math';

import '../engine/cards.dart';
import '../engine/evaluator.dart';
import '../engine/holdem.dart';
import 'reads.dart';
import 'table_view.dart';

/// How the hands of a player do against everyone else's on a board. Several
/// opponents count as one, who has the best of their hands.
class RangeField {
  /// Goes only by the play before the flop, unless it gets the [hands] both
  /// sides could have, the own ones first.
  RangeField(TableView view, Random random,
      {int hands = 120, int deals = 60, List<List<List<int>>>? known})
      : board = view.board {
    final types = List<PlayerType?>.filled(6, PlayerType.reg);
    if (board.length == 5) hands *= riverHands;
    final used = CardSet(board);
    List<List<int>> some(int seat) {
      final read =
          Read(0, 1, readOpponent(view, seat, types: types).weights);
      return [for (var i = 0; i < hands; i++) read.sample(used, random)];
    }

    final own = known?[0] ?? some(view.seat);
    theirs = known?[1] ?? together([for (final s in view.opponents) some(s)]);
    final left = [
      for (var c = 0; c < 52; c++)
        if (!used.contains(c)) c
    ];
    boards = switch (board.length) {
      5 => [board],
      4 => [for (final c in left) [...board, c]],
      _ => [
          for (var i = 0; i < deals; i++) [...board, ..._two(left, random)]
        ],
    };
    _scores = [for (final h in theirs) _run(h)];
    _now = [for (final h in theirs) _best(h, board)];

    // Their hands from weak to strong, by how they do against the own range.
    final mine = [for (final h in own) _run(h)];
    final strength = List.filled(theirs.length, 0.0);
    final seen = List.filled(theirs.length, 0);
    range = [
      for (var i = 0; i < own.length; i++)
        _against(own[i], mine[i], (j, won) {
          strength[j] += 1 - won;
          seen[j]++;
        })
    ];
    theirRange = [
      for (var j = 0; j < theirs.length; j++)
        seen[j] == 0 ? .5 : strength[j] / seen[j]
    ];
    final order = [for (var j = 0; j < theirs.length; j++) j]
      ..sort((a, b) => theirRange[a].compareTo(theirRange[b]));
    _part = List.filled(theirs.length, 0);
    _place = List.filled(theirs.length, 0);
    for (var i = 0; i < order.length; i++) {
      _place[order[i]] = (i + .5) / order.length;
      _part[order[i]] = i * parts ~/ order.length;
    }
    shape = [
      _mean(range),
      for (final values in [range, theirRange])
        for (final (low, high) in const [(0.0, .3), (.5, .65), (.65, .8), (.8, 1.01)])
          values.where((e) => e >= low && e < high).length / values.length,
    ];
  }

  static const parts = 5;

  /// The river has a single board, so more hands cost little there.
  static const riverHands = 4;

  final List<int> board;

  /// Two cards for each opponent, one after another.
  late final List<List<int>> theirs;
  late final List<List<int>> boards;
  late final List<List<int>> _scores;
  late final List<int> _now, _part;

  /// From 0 for their weakest hand to 1 for the best.
  late final List<double> _place;

  /// The equity of every sampled hand against the other range.
  late final List<double> range, theirRange;
  late final List<double> shape;

  /// -1 where the hand holds one of the cards.
  List<int> _run(List<int> hole) => [
        for (final b in boards)
          b.length > board.length && b.skip(board.length).any(hole.contains)
              ? -1
              : _best(hole, b)
      ];

  double _against(List<int> hole, List<int> scores,
      [void Function(int, double)? each]) {
    var total = 0.0;
    var count = 0;
    for (var j = 0; j < theirs.length; j++) {
      final o = theirs[j];
      if (o.contains(hole[0]) || o.contains(hole[1])) continue;
      final other = _scores[j];
      var won = 0, n = 0;
      for (var r = 0; r < scores.length; r++) {
        final a = scores[r], b = other[r];
        if (a < 0 || b < 0) continue;
        n++;
        won += a > b ? 2 : (a == b ? 1 : 0);
      }
      if (n == 0) continue;
      final share = won / n / 2;
      each?.call(j, share);
      total += share;
      count++;
    }
    return count == 0 ? .5 : total / count;
  }

  /// What the own hand is worth against them.
  List<double> handFeatures(List<int> hole) {
    final scores = _run(hole);
    final byPart = List.filled(parts, 0.0), seen = List.filled(parts, 0);
    // By their hand and by board in one go, since this runs all the time.
    final wonOn = List.filled(scores.length, 0);
    final countOn = List.filled(scores.length, 0);
    var total = 0.0, count = 0;
    for (var j = 0; j < theirs.length; j++) {
      final o = theirs[j], other = _scores[j];
      var won = 0, n = 0;
      for (var r = 0; r < scores.length; r++) {
        final a = scores[r], b = other[r];
        if (a < 0 || b < 0) continue;
        final w = a > b ? 2 : (a == b ? 1 : 0);
        n++;
        won += w;
        countOn[r]++;
        wonOn[r] += w;
      }
      if (n == 0 || o.contains(hole[0]) || o.contains(hole[1])) continue;
      final share = won / n / 2;
      byPart[_part[j]] += share;
      seen[_part[j]]++;
      total += share;
      count++;
    }
    final equity = count == 0 ? .5 : total / count;
    final now = evaluate(hole, board);
    var ahead = 0.0;
    for (final s in _now) {
      ahead += now > s ? 1 : (now == s ? .5 : 0);
    }
    // How much the equity still changes with the cards to come.
    final byBoard = [
      for (var r = 0; r < scores.length; r++)
        if (countOn[r] > 0) wonOn[r] / countOn[r] / 2
    ];
    final mean = byBoard.isEmpty ? equity : _mean(byBoard);
    final spread = byBoard.isEmpty
        ? 0.0
        : sqrt(byBoard.fold(0.0, (s, e) => s + (e - mean) * (e - mean)) /
            byBoard.length);
    double share(bool Function(double) test) => byBoard.isEmpty
        ? 0
        : byBoard.where(test).length / byBoard.length;
    return [
      equity,
      for (var p = 0; p < parts; p++)
        seen[p] == 0 ? equity : byPart[p] / seen[p],
      ahead / _now.length,
      spread * 2,
      share((e) => e > .8),
      share((e) => e < .2),
      range.where((e) => e > equity).length / range.length,
    ];
  }
}

/// What matters more once most of the board is out: the very best hands they can
/// have, which ones the own cards rule out, and the bets on this street.
List<double> lateFeatures(TableView view, RangeField field) {
  final hole = view.hole, board = view.board;
  final scores = field._run(hole);
  const tops = [.95, .9, .8];
  final won = List.filled(tops.length, 0.0), seen = List.filled(tops.length, 0);
  final blocked = List.filled(4, 0), there = List.filled(4, 0);
  for (var j = 0; j < field.theirs.length; j++) {
    final o = field.theirs[j], place = field._place[j];
    final part = place > .9 ? 3 : place > .7 ? 2 : place > .4 ? 1 : 0;
    there[part]++;
    if (o.any(hole.contains)) {
      blocked[part]++;
      continue;
    }
    if (place < tops.last) continue;
    final other = field._scores[j];
    var w = 0, n = 0;
    for (var r = 0; r < scores.length; r++) {
      if (scores[r] < 0 || other[r] < 0) continue;
      n++;
      w += scores[r] > other[r] ? 2 : (scores[r] == other[r] ? 1 : 0);
    }
    if (n == 0) continue;
    for (var t = 0; t < tops.length; t++) {
      if (place < tops[t]) continue;
      won[t] += w / n / 2;
      seen[t]++;
    }
  }
  final times = List.filled(13, 0);
  for (final c in board) {
    times[rankOf(c)]++;
  }
  final twice = [for (var r = 12; r >= 0; r--) if (times[r] > 1) r];
  final ranks = [for (final c in board) rankOf(c)]..sort((a, b) => b - a);
  final now = [
    for (final e in view.events)
      if (e.street == view.street && e.isAggressive) e
  ];
  final own = [for (final e in now) if (e.seat == view.seat) e];
  double size(Iterable<HandEvent> of) =>
      of.isEmpty ? 0 : min(3, of.last.added / max(1, of.last.potBefore)) / 3;
  final pot = view.pot + view.toCall;
  double flag(bool on) => on ? 1 : 0;
  return [
    for (var t = 0; t < tops.length; t++) seen[t] == 0 ? .5 : won[t] / seen[t],
    for (var p = 0; p < 4; p++) there[p] == 0 ? 0 : 3 * blocked[p] / there[p],
    twice.isEmpty ? 0 : (twice.first + 1) / 13,
    flag(twice.length > 1),
    flag(times.any((n) => n > 2)),
    twice.isEmpty ? 0 : hole.where((c) => twice.contains(rankOf(c))).length / 2,
    ranks[min(3, ranks.length - 1)] / 12,
    size(now),
    size(own),
    size([for (final e in now) if (e.seat != view.seat) e]),
    flag(now.length > 1 && now[now.length - 2].seat == view.seat),
    min(1, view.toCall / max(1, view.stack)),
    pot / (pot + view.stack),
  ];
}

/// One hand of each opponent, again and again, without the same card twice.
List<List<int>> together(List<List<List<int>>> hands) {
  if (hands.length == 1) return hands.single;
  return [
    for (var i = 0; i < hands.first.length; i++)
      () {
        final cards = [...hands.first[i]];
        for (final other in hands.skip(1)) {
          // The next one that fits.
          for (var n = 0; n < other.length; n++) {
            final next = other[(i + n * 7) % other.length];
            if (cards.contains(next[0]) || cards.contains(next[1])) continue;
            cards.addAll(next);
            break;
          }
        }
        return cards;
      }()
  ];
}

/// The best of one or more hands.
int _best(List<int> hands, List<int> board) {
  if (hands.length == 2) return evaluate(hands, board);
  var best = 0;
  for (var i = 0; i < hands.length; i += 2) {
    best = max(best, evaluate([hands[i], hands[i + 1]], board));
  }
  return best;
}

List<int> _two(List<int> from, Random random) {
  final a = random.nextInt(from.length);
  var b = random.nextInt(from.length - 1);
  if (b >= a) b++;
  return [from[a], from[b]];
}

double _mean(List<double> of) => of.fold(0.0, (a, b) => a + b) / of.length;

int _deepest(TableView view) =>
    view.opponents.map((s) => view.stacks[s]).reduce(max);

/// Who the decision is mostly about: the last to raise who is still in, or else
/// the next to act.
int mainOpponent(TableView view) {
  for (final e in view.events.reversed) {
    if (e.isAggressive && view.opponents.contains(e.seat)) return e.seat;
  }
  return view.opponents.first;
}

/// What else matters with several opponents.
List<double> crowdFeatures(TableView view, RangeField field) {
  final others = view.opponents, main = mainOpponent(view);
  final hole = view.hole;
  final won = List.filled(others.length, 0.0);
  final seen = List.filled(others.length, 0);
  // On some of the boards, which is close enough here.
  final boards = field.boards.length <= 12
      ? field.boards
      : [for (var i = 0; i < 12; i++) field.boards[i * field.boards.length ~/ 12]];
  for (final b in boards) {
    if (b.skip(view.board.length).any(hole.contains)) continue;
    final score = evaluate(hole, b);
    for (final o in field.theirs) {
      for (var k = 0; k < others.length && k * 2 < o.length; k++) {
        final x = o[k * 2], y = o[k * 2 + 1];
        if (hole.contains(x) || hole.contains(y)) continue;
        if (b.contains(x) || b.contains(y)) continue;
        final other = evaluate([x, y], b);
        won[k] += score > other ? 1 : (score == other ? .5 : 0);
        seen[k]++;
      }
    }
  }
  final each = [
    for (var k = 0; k < others.length; k++) seen[k] == 0 ? .5 : won[k] / seen[k]
  ];
  bool acted(int seat) =>
      view.events.any((e) => e.street == view.street && e.seat == seat);
  final yet = others.where((s) => !acted(s) || view.bets[s] < view.currentBet);
  final pot = view.pot + view.toCall;
  return [
    each[others.indexOf(main)],
    each.reduce(min),
    each.reduce(max),
    yet.length / 3,
    view.toCall == 0
        ? 0
        : others
                .where((s) => s != main && view.bets[s] == view.currentBet)
                .length /
            2,
    others.every(view.inPositionTo) ? 1 : 0,
    others.any(view.inPositionTo) ? 1 : 0,
    log(1 + min(view.stack, others.map((s) => view.stacks[s]).reduce(min)) / pot) / 3,
    others.where((s) => view.stacks[s] == 0).length / 2,
  ];
}

/// Everything the value model knows about a decision, all about 0 to 1.
List<double> spotFeatures(
    TableView view, RangeField field, List<double> hand) {
  final board = view.board, hole = view.hole;
  double flag(bool on) => on ? 1 : 0;
  final other = mainOpponent(view);
  final pot = view.pot + view.toCall;
  final deep = min(view.stack, _deepest(view) + view.toCall);

  final ranks = [for (final c in board) rankOf(c)]..sort((a, b) => b - a);
  final suits = List.filled(4, 0);
  for (final c in board) {
    suits[suitOf(c)]++;
  }
  final most = suits.indexOf(suits.reduce(max));
  final ofSuit = [for (final c in hole) if (suitOf(c) == most) rankOf(c)];
  // How many higher cards of that suit are still out.
  var above = 13;
  if (ofSuit.isNotEmpty) {
    above = 0;
    for (var r = ofSuit.reduce(max) + 1; r < 13; r++) {
      if (!board.contains(r * 4 + most)) above++;
    }
  }
  int run(Set<int> of) {
    var longest = 0;
    for (var low = -1; low < 9; low++) {
      var n = 0;
      for (var r = low; r < low + 5; r++) {
        if (of.contains(r < 0 ? 12 : r)) n++;
      }
      longest = max(longest, n);
    }
    return longest;
  }

  final kinds = ranks.toSet();
  final high = rankOf(hole[0]), low = rankOf(hole[1]);
  final category = categoryOf(evaluate(hole, board));
  final plain = categoryOf(evaluate(board));
  int over(int rank) => kinds.where((r) => r > rank).length;

  final history = <double>[];
  for (final street in [Street.flop, Street.turn]) {
    final past = street.index < view.street.index;
    final bets = [
      for (final e in view.events)
        if (e.street == street && e.isAggressive) e
    ];
    history.addAll([
      flag(past && bets.isEmpty),
      past ? min(bets.length, 3) / 3 : 0,
      past && bets.isNotEmpty ? flag(bets.last.seat == view.seat) : 0,
      past && bets.isNotEmpty
          ? min(2, bets.last.added / max(1, bets.last.potBefore)) / 2
          : 0,
    ]);
  }
  final raises = view.events
      .where((e) => e.street == view.street && e.isAggressive)
      .length;
  final before = view.preflop.where((e) => e.isAggressive);
  final acted = view.events
      .any((e) => e.street == view.street && e.seat == view.seat);

  return [
    ...field.shape,
    ...hand,
    flag(view.street == Street.flop),
    flag(view.street == Street.turn),
    flag(view.inPositionTo(other)),
    flag(before.isNotEmpty && before.last.seat == view.seat),
    flag(before.isNotEmpty && before.last.seat == other),
    min(before.length, 4) / 4,
    log(1 + deep / pot) / 3,
    min(2, view.toCall / max(1, view.pot - view.toCall)) / 2,
    flag(view.toCall > 0),
    min(raises, 3) / 3,
    flag(acted),
    ...history,
    ranks[0] / 12,
    ranks[1] / 12,
    ranks[2] / 12,
    ranks.last / 12,
    flag(kinds.length < ranks.length),
    suits[most] / 5,
    ofSuit.length / 2,
    ofSuit.isEmpty ? 0 : 1 / (1 + above),
    run(kinds) / 5,
    run({...kinds, high, low}) / 5,
    high / 12,
    low / 12,
    flag(high == low),
    flag(kinds.contains(high)),
    flag(kinds.contains(low)),
    over(high) / 5,
    over(low) / 5,
    flag(category > plain),
    for (var c = pair; c <= fullHouse; c++) flag(category == c),
    flag(category > fullHouse),
  ];
}

/// What tells the options of one decision apart.
List<double> optionFeatures(TableView view, PlayerAction action) {
  if (action.move != Move.raise) return const [0, 0, 0, 0];
  final pot = view.pot + view.toCall;
  final reach = view.opponents.map((s) => view.bets[s] + view.stacks[s]);
  final more = min(action.to, reach.reduce(max)) - view.currentBet;
  final deep = min(view.stack - view.toCall, _deepest(view));
  return [
    1,
    min(3, more / pot) / 3,
    deep <= 0 ? 1 : min(1, more / deep),
    more >= deep ? 1 : 0,
  ];
}
