import 'dart:math';

import 'package:flutter/foundation.dart';

import '../bots/coach.dart';
import '../bots/reads.dart';
import '../bots/river.dart';
import '../bots/table_view.dart';
import '../engine/holdem.dart';

typedef Grader = Future<Decision> Function(
    TableView view, PlayerAction action, List<PlayerType?> types, Random random);

const _workers = 6;

/// How long the coach thinks. It plays every option out up to [hands] times,
/// but stops at a quarter or more once the grade is clear.
enum Effort {
  fast('Fast', 800, 100),
  medium('Medium', 2400, 300),
  accurate('Accurate', 8000, 300);

  const Effort(this.label, this.hands, this.riverRounds);

  final String label;
  final int hands;

  /// For the solver.
  final int riverRounds;

  static const standard = kIsWeb ? fast : accurate;
}

/// The full review, spread over background workers to keep the table smooth.
Future<Decision> gradeInBackground(TableView view, PlayerAction action,
    List<PlayerType?> types, Random random,
    {Effort effort = Effort.standard}) async {
  if (usesChart(view)) return reviewPreflop(view, action, types);
  if (kIsWeb) return _gradeInPieces(view, action, types, random, effort);
  if (canSolveRiver(view, types)) {
    return compute(_river,
        (view, action, types, random.nextInt(1 << 31), effort.riverRounds));
  }
  final options = optionsFor(view, action);
  final all = [for (final _ in options) <double>[]];
  final each = (effort.hands / 4 / _workers).ceil();
  do {
    final parts = await Future.wait([
      for (var i = 0; i < _workers; i++)
        compute(_work, (view, options, types, random.nextInt(1 << 31), each))
    ]);
    for (var o = 0; o < all.length; o++) {
      for (final p in parts) {
        all[o].addAll(p[o]);
      }
    }
  } while (all.first.length < effort.hands &&
      !isSettled(view, action, options, all, effort.hands));
  return compute(
      _judge, (view, action, options, all, types, random.nextInt(1 << 31)));
}

/// Browsers have no background workers for this, so it takes a short break
/// after every piece to draw the table.
Future<Decision> _gradeInPieces(TableView view, PlayerAction action,
    List<PlayerType?> types, Random random, Effort effort) async {
  Future<void> rest() => Future.delayed(const Duration(milliseconds: 4));
  final options = optionsFor(view, action);
  await rest();
  if (canSolveRiver(view, types)) {
    final solver = RiverSolver(view, options);
    while (solver.rounds < effort.riverRounds) {
      await rest();
      solver.run(2);
    }
    await rest();
    return reviewRiver(view, action, types, random, solution: solver.solution);
  }
  final all = [for (final _ in options) <double>[]];
  while (all.first.length < effort.hands) {
    final part =
        playOut(view, options, types, random.nextInt(1 << 31), 8);
    for (var o = 0; o < all.length; o++) {
      all[o].addAll(part[o]);
    }
    final played = all.first.length;
    if (played >= effort.hands ~/ 4 &&
        played % 40 == 0 &&
        isSettled(view, action, options, all, effort.hands)) {
      break;
    }
    await rest();
  }
  return judge(view, action, options, all, types, random);
}

Decision _river((TableView, PlayerAction, List<PlayerType?>, int, int) job) =>
    reviewRiver(job.$1, job.$2, job.$3, Random(job.$4), rounds: job.$5);

Decision _judge(
        (TableView, PlayerAction, List<PlayerAction>, Rollouts,
                List<PlayerType?>, int)
            job) =>
    judge(job.$1, job.$2, job.$3, job.$4, job.$5, Random(job.$6));

Rollouts _work(
        (TableView, List<PlayerAction>, List<PlayerType?>, int, int) job) =>
    playOut(job.$1, job.$2, job.$3, job.$4, job.$5);
