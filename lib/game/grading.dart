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

/// The full review, spread over background workers to keep the table smooth.
Future<Decision> gradeInBackground(TableView view, PlayerAction action,
    List<PlayerType?> types, Random random) async {
  if (usesChart(view)) return reviewPreflop(view, action, types);
  if (kIsWeb) return _gradeInPieces(view, action, types, random);
  if (canSolveRiver(view, types)) {
    return compute(_river, (view, action, types, random.nextInt(1 << 31)));
  }
  final options = optionsFor(view, action);
  final parts = await Future.wait([
    for (var i = 0; i < _workers; i++)
      compute(_work, (view, options, types, random.nextInt(1 << 31)))
  ]);
  final all = [
    for (var o = 0; o < options.length; o++) [for (final p in parts) ...p[o]]
  ];
  return compute(
      _judge, (view, action, options, all, types, random.nextInt(1 << 31)));
}

/// Fewer than the full count, since phones are slow. It can stop at the lower
/// one when the grade is clear.
const _webRollouts = 800;
const _webLeast = 200;

/// Browsers have no background workers for this, so it takes a short break
/// after every piece to draw the table.
Future<Decision> _gradeInPieces(TableView view, PlayerAction action,
    List<PlayerType?> types, Random random) async {
  Future<void> rest() => Future.delayed(const Duration(milliseconds: 4));
  final options = optionsFor(view, action);
  await rest();
  if (canSolveRiver(view, types)) {
    final solver = RiverSolver(view, options);
    while (solver.rounds < riverRounds) {
      await rest();
      solver.run(2);
    }
    await rest();
    return reviewRiver(view, action, types, random, solution: solver.solution);
  }
  final all = [for (final _ in options) <double>[]];
  while (all.first.length < _webRollouts) {
    final part =
        playOut(view, options, types, random.nextInt(1 << 31), 8);
    for (var o = 0; o < all.length; o++) {
      all[o].addAll(part[o]);
    }
    final played = all.first.length;
    if (played >= _webLeast &&
        played % 40 == 0 &&
        isSettled(view, action, options, all, _webRollouts)) {
      break;
    }
    await rest();
  }
  return judge(view, action, options, all, types, random);
}

Decision _river((TableView, PlayerAction, List<PlayerType?>, int) job) =>
    reviewRiver(job.$1, job.$2, job.$3, Random(job.$4));

Decision _judge(
        (TableView, PlayerAction, List<PlayerAction>, Rollouts,
                List<PlayerType?>, int)
            job) =>
    judge(job.$1, job.$2, job.$3, job.$4, job.$5, Random(job.$6));

Rollouts _work((TableView, List<PlayerAction>, List<PlayerType?>, int) job) =>
    playOut(job.$1, job.$2, job.$3, job.$4, fullRollouts ~/ _workers);
