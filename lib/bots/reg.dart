import 'dart:math';

import '../engine/cards.dart';
import '../engine/holdem.dart';
import 'habits.dart';
import 'reads.dart';
import 'river.dart';
import 'solver_net.dart';
import 'table_view.dart';

/// How the regular plays after the flop: it mixes like the solver does with
/// hands like its own, and never adjusts to anyone. The other types are the same
/// with a [habit].
PlayerAction playByNet(TableView view, Random random, double effort,
    [Habit habit = const Habit(), List<PlayerType?>? types]) {
  final options = regOptions(view);
  return pick(view, options,
      askReg(view, options, effort: effort, types: types), random, habit);
}

PlayerAction pick(TableView view, List<PlayerAction> options, NetAnswer answer,
    Random random, Habit habit) {
  final mix = withHabit(answer, options, habit, view.pot + view.toCall);
  // The rarest moves are more often noise than strategy.
  final kept = [for (final m in mix) m < .03 ? 0.0 : m];
  var roll = random.nextDouble() * kept.reduce((a, b) => a + b);
  for (var i = 0; i < options.length; i++) {
    if ((roll -= kept[i]) < 0) return options[i];
  }
  return options[mix.indexOf(mix.reduce(max))];
}

/// How the regular sees a spot. With time to think it solves the river against
/// one opponent, since rare lines there are more than a network can learn.
NetAnswer askReg(TableView view, List<PlayerAction> options,
        {double effort = 1, List<PlayerType?>? types}) =>
    effort >= 1 && canSolve(view)
        ? solveRiver(view, options, rounds: regRounds, types: types)
        : askNet(view, options, detail: max(.25, effort));

const regRounds = 100;

/// Only the river, against one opponent.
bool canSolve(TableView view) =>
    view.street == Street.river && view.opponents.length == 1;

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
