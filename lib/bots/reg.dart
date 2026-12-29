import 'dart:math';

import '../engine/cards.dart';
import '../engine/evaluator.dart';
import '../engine/holdem.dart';
import 'reads.dart';
import 'reg_solved.dart';
import 'table_view.dart';

/// The numbers behind the regular, so tool/exploit.dart can compare them.
class RegStyle {
  const RegStyle({
    this.defend = 1,
    this.raises = .14,
    this.bluffRaises = .3,
    this.need = 0,
    this.bluffs = 1,
    this.flopSize,
    this.turnSize = .67,
    this.riverSize = .75,
    this.valueBets = .65,
  });

  /// How much to defend, against what stops any bluff from paying.
  final double defend;

  /// The part of the defending hands that raises.
  final double raises;
  final double bluffRaises;

  /// Extra equity a value bet needs.
  final double need;

  /// How often to bluff, against the balanced rate.
  final double bluffs;

  /// One size for every flop, or by how wet it is.
  final double? flopSize;
  final double turnSize;
  final double riverSize;

  /// How often a hand worth betting bets. The rest protects the checks.
  final double valueBets;
}

RegStyle regStyle = const RegStyle();

final _regulars = List<PlayerType?>.filled(6, PlayerType.reg);

/// How the regular plays after the flop. Against one opponent it mixes like the
/// solver does with hands like its own. Against more it goes by where its hand
/// stands in its own range, at the rates that leave a bluff or a bluff catcher
/// breaking even. It never adjusts to anyone.
PlayerAction regPostflop(TableView view, Random random, double effort) {
  final spot = RegSpot(view, random,
      hands: max(16, (60 * effort).round()),
      deals: max(16, (60 * effort).round()));
  if (view.opponents.length == 1) {
    if (solvedMix(regSolved, view, spot) case final mix?) {
      return _mixed(view, mix, random);
    }
  }
  return view.toCall > 0
      ? _defend(view, spot, random)
      : _bet(view, spot, random);
}

PlayerAction _mixed(TableView view, List<double> mix, Random random) {
  var roll = random.nextDouble();
  if ((roll -= mix[0]) < 0) {
    return view.toCall > 0
        ? const PlayerAction.fold()
        : const PlayerAction.call();
  }
  if (view.toCall > 0 && (roll -= mix[1]) < 0 || !view.canRaise) {
    return const PlayerAction.call();
  }
  return _raise(
      view,
      view.toCall > 0
          ? .8
          : switch (view.street) {
              Street.flop => roll < mix[1] ? .33 : .67,
              Street.turn => .67,
              _ => .75,
            });
}

/// The decision tree to use, by street and how often it was bet there.
String regTree(TableView view) {
  final raises = view.events
      .where((e) => e.street == view.street && e.isAggressive)
      .length;
  return '${view.street.name} ${min(raises, 2)}';
}

/// What the trees go by.
List<double> regFeatures(TableView view, RegSpot spot) {
  final board = view.board;
  final suits = List.filled(4, 0);
  for (final c in board) {
    suits[suitOf(c)]++;
  }
  final most = suits.indexOf(suits.reduce(max));
  final own = view.hole.where((c) => suitOf(c) == most).length;
  final ranks = {for (final c in board) rankOf(c)};
  final all = {...ranks, for (final c in view.hole) rankOf(c)};
  var straight = 0;
  for (var low = -1; low < 9; low++) {
    straight = max(
        straight,
        [for (var r = low; r < low + 5; r++) r < 0 ? 12 : r]
            .where(all.contains)
            .length);
  }
  double flag(bool on) => on ? 1 : 0;
  return [
    spot.equity,
    spot.rank,
    spot.ahead,
    flag(view.inPositionTo(view.opponents.first)),
    flag(view.lastAggressor == view.seat),
    view.events
        .where((e) =>
            e.street.index == view.street.index - 1 && e.isAggressive)
        .length
        .toDouble(),
    min(view.stack, view.stacks[view.opponents.first] + view.toCall) /
        view.pot,
    view.toCall / (view.pot - view.toCall),
    suits[most].toDouble(),
    own.toDouble(),
    flag(ranks.length < board.length),
    ranks.reduce(max).toDouble(),
    view.hole.map(rankOf).reduce(max).toDouble(),
    straight.toDouble(),
  ];
}

/// Shares of folding, calling and raising, or of checking and the two bets.
/// A tree is a list of steps: a feature, the most it can be to go on with the
/// next step, and the step to jump to otherwise. Leaves have a feature of -1
/// and the shares.
List<double>? solvedMix(
    Map<String, List<List<double>>> trees, TableView view, RegSpot spot) {
  final tree = trees[regTree(view)];
  if (tree == null) return null;
  final features = regFeatures(view, spot);
  if (view.toCall == 0) return _look(tree, features);

  // Bets between two solved sizes count as one or the other, so that no size
  // gets more folds than it should: https://www.ijcai.org/Proceedings/13/Papers/028.pdf
  final bet = features[_betFeature];
  final sizes = regTree(view).endsWith('2')
      ? const [.8]
      : switch (view.street) {
          Street.flop => const [.33, .67, 1.2],
          Street.turn => const [.33, .67, 1.3],
          _ => const [.33, .75, 1.5],
        };
  if (bet < sizes.first * .75 || bet > sizes.last * 1.15) return null;
  List<double> at(double size) =>
      _look(tree, [...features]..[_betFeature] = size);
  if (bet <= sizes.first) return at(sizes.first);
  if (bet >= sizes.last) return at(sizes.last);
  final high = sizes.firstWhere((s) => s >= bet);
  final low = sizes[sizes.indexOf(high) - 1];
  final share = (high - bet) * (1 + low) / ((high - low) * (1 + bet));
  final a = at(low), b = at(high);
  return [
    for (var i = 0; i < a.length; i++) a[i] * share + b[i] * (1 - share)
  ];
}

const _betFeature = 7;

List<double> _look(List<List<double>> tree, List<double> features) {
  var at = 0;
  while (tree[at][0] >= 0) {
    final [feature, most, other] = tree[at];
    at = features[feature.toInt()] <= most ? at + 1 : other.toInt();
  }
  return tree[at].sublist(1);
}

/// The own hand and a sample of the own range, against the same deals.
class RegSpot {
  RegSpot(TableView view, Random random, {required int hands, required int deals}) {
    final board = view.board;
    // Everyone is taken for another regular.
    final own = readOpponent(view, view.seat, types: _regulars);
    final reads = [
      for (final s in view.opponents) readOpponent(view, s, types: _regulars)
    ];
    final now = evaluate(view.hole, board);
    final dealt = CardSet(board);
    var beaten = 0.0;
    final range = [
      view.hole,
      for (var i = 0; i < hands; i++) own.sample(dealt, board, random),
    ];
    final won = List.filled(range.length, 0.0);
    final seen = List.filled(range.length, 0);
    final known = CardSet(view.hole)..addAll(board);
    for (var d = 0; d < deals; d++) {
      final used = CardSet.of(known);
      final others = <List<int>>[];
      for (final read in reads) {
        final cards = read.sample(used, board, random);
        used.addAll(cards);
        others.add(cards);
      }
      var leads = 1.0;
      for (final o in others) {
        final score = evaluate(o, board);
        if (score > now) leads = 0;
        if (score == now && leads == 1) leads = .5;
      }
      beaten += leads;
      final full = runOut(board, used, random);
      final taken = CardSet(full);
      var best = 0;
      for (final o in others) {
        taken.addAll(o);
        final score = evaluate(o, full);
        if (score > best) best = score;
      }
      for (var i = 0; i < range.length; i++) {
        final hole = range[i];
        if (taken.contains(hole[0]) || taken.contains(hole[1])) continue;
        final score = evaluate(hole, full);
        seen[i]++;
        won[i] += score > best ? 1 : (score == best ? .5 : 0);
      }
    }
    final all = [
      for (var i = 0; i < range.length; i++)
        seen[i] == 0 ? .5 : won[i] / seen[i]
    ];
    equity = all.first;
    ahead = beaten / deals;
    this.range = all.sublist(1);
    rank = share((e) => e > equity) + share((e) => e == equity) / 2;
  }

  /// For when all of it is already known.
  RegSpot.known(this.equity, this.ahead, this.rank) : range = const [];

  /// Of the own hand, and of the hands it could be.
  late final double equity;

  /// How often the own hand is best before more cards come.
  late final double ahead;
  late final List<double> range;

  /// The share of the own range that is stronger.
  late final double rank;

  double share(bool Function(double equity) test) =>
      range.where(test).length / range.length;
}

PlayerAction _defend(TableView view, RegSpot spot, Random random) {
  final before = view.pot - view.toCall;
  final folds = view.toCall / (before + view.toCall);
  // Everyone facing the bet shares the job of stopping bluffs.
  final defenders = max(1, view.opponents.length);
  final river = view.street == Street.river;
  final defend = (1 - pow(folds, 1 / defenders)) * regStyle.defend;

  if (view.canRaise) {
    final strong = defend * regStyle.raises;
    if (spot.rank < strong && spot.equity > .6 && random.nextDouble() < .8) {
      return _raise(view, .8);
    }
    // Hands just too weak to call lose nothing by raising.
    final bluffs = river
        ? spot.rank > defend && spot.rank < defend + .05
        : spot.rank > defend * .8 && spot.rank < defend + .1 && spot.equity > .22;
    if (bluffs && view.opponents.length == 1 && random.nextDouble() < regStyle.bluffRaises) {
      return _raise(view, .8);
    }
  }
  return spot.rank < defend
      ? const PlayerAction.call()
      : const PlayerAction.fold();
}

PlayerAction _bet(TableView view, RegSpot spot, Random random) {
  const check = PlayerAction.call();
  if (!view.canRaise) return check;
  final others = view.opponents.length;
  if (_waits(view, view.street)) return check;
  final river = view.street == Street.river;
  final size = switch (view.street) {
    Street.flop => regStyle.flopSize ?? (isWet(view.board) ? .67 : .33),
    Street.turn => regStyle.turnSize,
    _ => regStyle.riverSize,
  };
  // Ahead of the better half of the hands that should call.
  final need = pow(1 - .5 / (1 + size) * (river ? 1 : 1.25) + regStyle.need, others);
  final value = spot.share((e) => e > need);
  if (spot.equity > need) {
    return random.nextDouble() < regStyle.valueBets ? _raise(view, size) : check;
  }
  if (others > 2) return check;
  // One bluff in this many bets, more while cards are still to come.
  final ratio = size / (1 + size) *
      switch (view.street) { Street.flop => 2.2, Street.turn => 1.5, _ => 1 };
  bool candidate(double e) => river ? e < .3 : e > .18 && e < .48;
  final room = spot.share(candidate);
  if (!candidate(spot.equity) || room == 0) return check;
  return random.nextDouble() < value * regStyle.valueBets * ratio * regStyle.bluffs / room / others
      ? _raise(view, size)
      : check;
}

/// Leaves the first bet on [street] to whoever raised last, when they are still
/// to act and did not check the street before.
bool _waits(TableView view, Street street) {
  final raises = view.events
      .where((e) => e.street.index < street.index && e.isAggressive);
  if (raises.isEmpty) return false;
  final last = raises.last;
  return last.seat != view.seat &&
      view.opponents.contains(last.seat) &&
      !view.inPositionTo(last.seat) &&
      last.street.index == street.index - 1;
}

/// Three suits and no two cards close together.
bool isDry(List<int> board) {
  final ranks = {for (final c in board) rankOf(c)}.toList()..sort();
  return {for (final c in board) suitOf(c)}.length == 3 &&
      [for (var i = 1; i < ranks.length; i++) ranks[i] - ranks[i - 1]]
          .every((gap) => gap > 2);
}

/// Two of a suit or cards close together, so draws are about.
bool isWet(List<int> board) {
  final suits = {for (final c in board) suitOf(c)};
  final ranks = [for (final c in board) rankOf(c)]..sort();
  return suits.length < 3 && board.length == 3 && ranks.last - ranks.first < 7 ||
      suits.length == 1 ||
      ranks.last - ranks.first < 5 && ranks.toSet().length == 3;
}

PlayerAction _raise(TableView view, double pots) {
  var to = view.potRaiseTo(pots);
  if (to > view.maxRaiseTo * .6) to = view.maxRaiseTo;
  return PlayerAction.raise(to);
}
