import 'dart:math';

import '../engine/cards.dart';
import '../engine/evaluator.dart';
import '../engine/holdem.dart';
import 'habits.dart';
import 'reads.dart';
import 'solver_net.dart';
import 'table_view.dart';

/// The numbers for pots with several players, where nothing was solved.
class RegStyle {
  const RegStyle({
    this.defend = 1,
    this.raises = .14,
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

/// How the other types stray from the regular there.
const _strays = {
  PlayerType.station:
      RegStyle(defend: 1.7, raises: .03, bluffs: .1, valueBets: .35),
  PlayerType.nit:
      RegStyle(defend: .75, raises: .08, bluffs: .3, need: .03, valueBets: .6),
  PlayerType.tag: RegStyle(defend: .95, valueBets: .75),
  PlayerType.lag:
      RegStyle(defend: 1.15, raises: .25, bluffs: 1.8, need: -.04, valueBets: .85),
};

final _regulars = List<PlayerType?>.filled(6, PlayerType.reg);

/// How the regular plays after the flop. Against one opponent it mixes like the
/// solver does with hands like its own. Against more it goes by where its hand
/// stands in its own range, at the rates that leave a bluff or a bluff catcher
/// breaking even. It never adjusts to anyone. The other types play the same but
/// for their habits.
PlayerAction regPostflop(
    TableView view, PlayerType type, Random random, double effort) {
  if (view.opponents.length == 1) {
    return playByNet(view, random, effort, habits[type]!);
  }
  final style = _strays[type] ?? regStyle;
  final spot = RegSpot(view, type, random,
      hands: max(16, (60 * effort).round()),
      deals: max(16, (60 * effort).round()));
  return view.toCall > 0
      ? _defend(view, spot, style, random)
      : _bet(view, spot, style, random);
}

/// Against one opponent, like the solver but with a [habit].
PlayerAction playByNet(TableView view, Random random, double effort,
    [Habit habit = const Habit()]) {
  final options = regOptions(view);
  final answer = askNet(view, options, detail: max(.25, effort));
  final mix = withHabit(answer, options, habit, view.pot + view.toCall);
  // The rarest moves are more often noise than strategy.
  final kept = [for (final m in mix) m < .03 ? 0.0 : m];
  var roll = random.nextDouble() * kept.reduce((a, b) => a + b);
  for (var i = 0; i < options.length; i++) {
    if ((roll -= kept[i]) < 0) return options[i];
  }
  return options[mix.indexOf(mix.reduce(max))];
}

/// The moves the regular picks from.
List<PlayerAction> regOptions(TableView view) => [
      if (view.toCall > 0) const PlayerAction.fold(),
      const PlayerAction.call(),
      if (view.canRaise)
        for (final to in {
          for (final pots in view.toCall > 0
              ? const [.8]
              : switch (view.street) {
                  Street.flop => const [.33, .67, 1.2],
                  Street.turn => const [.33, .67, 1.3],
                  _ => const [.33, .75, 1.5],
                })
            _raise(view, pots).to
        })
          PlayerAction.raise(to),
    ];

/// The own hand and a sample of the own range, against the same deals.
class RegSpot {
  RegSpot(TableView view, PlayerType type, Random random,
      {required int hands, required int deals}) {
    final board = view.board;
    // Everyone else is taken for a regular.
    final own = readOpponent(view, view.seat, types: List.filled(6, type));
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

PlayerAction _defend(
    TableView view, RegSpot spot, RegStyle style, Random random) {
  final before = view.pot - view.toCall;
  final folds = view.toCall / (before + view.toCall);
  // Everyone facing the bet shares the job of stopping bluffs.
  final defenders = max(1, view.opponents.length);
  final defend = (1 - pow(folds, 1 / defenders)) * style.defend;

  if (view.canRaise) {
    final strong = defend * style.raises;
    if (spot.rank < strong && spot.equity > .6 && random.nextDouble() < .8) {
      return _raise(view, .8);
    }
  }
  return spot.rank < defend
      ? const PlayerAction.call()
      : const PlayerAction.fold();
}

PlayerAction _bet(
    TableView view, RegSpot spot, RegStyle style, Random random) {
  const check = PlayerAction.call();
  if (!view.canRaise) return check;
  final others = view.opponents.length;
  if (_waits(view, view.street)) return check;
  final river = view.street == Street.river;
  final size = switch (view.street) {
    Street.flop => style.flopSize ?? (isWet(view.board) ? .67 : .33),
    Street.turn => style.turnSize,
    _ => style.riverSize,
  };
  // Ahead of the better half of the hands that should call.
  final need = pow(1 - .5 / (1 + size) * (river ? 1 : 1.25) + style.need, others);
  final value = spot.share((e) => e > need);
  if (spot.equity > need) {
    return random.nextDouble() < style.valueBets ? _raise(view, size) : check;
  }
  if (others > 2) return check;
  // One bluff in this many bets, more while cards are still to come.
  final ratio = size / (1 + size) *
      switch (view.street) { Street.flop => 2.2, Street.turn => 1.5, _ => 1 };
  bool candidate(double e) => river ? e < .3 : e > .18 && e < .48;
  final room = spot.share(candidate);
  if (!candidate(spot.equity) || room == 0) return check;
  return random.nextDouble() < value * style.valueBets * ratio * style.bluffs / room / others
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
