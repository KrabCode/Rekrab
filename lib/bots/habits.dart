import 'dart:math';

import '../engine/holdem.dart';
import 'reads.dart';
import 'solver_net.dart';

/// How a type strays from the regular after the flop. Every number makes a move
/// e^x times as likely as it was.
class Habit {
  const Habit(
      {this.sloppy = 0,
      this.call = 0,
      this.bet = 0,
      this.raise = 0,
      this.bluff = 0});

  /// From 0, playing like the solver, to 1, only going by roughly what a move
  /// costs. Small mistakes are then common and big ones are still rare.
  final double sloppy;

  final double call;

  /// With any hand, and what [bluff] adds with the weaker half.
  final double bet, raise, bluff;
}

const habits = {
  PlayerType.station: Habit(sloppy: .6, call: 2.4, bet: -.9, raise: -1.6, bluff: -1.2),
  PlayerType.nit: Habit(sloppy: .2, call: -.7, bet: -.3, raise: -.6, bluff: -1.4),
  PlayerType.tag: Habit(sloppy: .1, call: -.2, bet: .1, bluff: -.2),
  PlayerType.lag: Habit(sloppy: .15, call: .3, bet: .4, raise: .2, bluff: .3),
  PlayerType.reg: Habit(),
};

/// How the player carries on against each type, by what won the most in
/// tool/tune_answers.dart.
const answers = {
  PlayerType.station: Habit(bet: 1.2, bluff: -4),
  PlayerType.nit: Habit(call: -.5),
  PlayerType.tag: Habit(),
  PlayerType.lag: Habit(call: .8),
  PlayerType.reg: Habit(),
};

/// The middle of several habits.
Habit between(List<Habit> all) {
  double mean(double Function(Habit) of) =>
      all.fold(0.0, (sum, h) => sum + of(h)) / all.length;
  return all.length == 1
      ? all.single
      : Habit(
          sloppy: mean((h) => h.sloppy),
          call: mean((h) => h.call),
          bet: mean((h) => h.bet),
          raise: mean((h) => h.raise),
          bluff: mean((h) => h.bluff));
}

/// How often the regular would pick each option, with a [habit]. [pot] is what
/// there is to win after calling.
List<double> withHabit(
    NetAnswer answer, List<PlayerAction> options, Habit habit, int pot) {
  final facing = options.first.move == Move.fold;
  final weak = answer.equity < .5 ? habit.bluff : 0.0;
  final shares = [
    for (var i = 0; i < options.length; i++)
      exp((1 - habit.sloppy) * log(answer.mix[i] + 1e-9) +
          habit.sloppy * _care * answer.values[i] / pot +
          switch (options[i].move) {
            Move.fold => 0,
            Move.call => facing ? habit.call : 0,
            Move.raise => (facing ? habit.raise : habit.bet) + weak,
          })
  ];
  final sum = shares.reduce((a, b) => a + b);
  return [for (final s in shares) s / sum];
}

/// A move that loses a tenth of the pot is e^2 times less likely.
const _care = 20.0;
