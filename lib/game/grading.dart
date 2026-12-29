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

Decision _river((TableView, PlayerAction, List<PlayerType?>, int) job) =>
    reviewRiver(job.$1, job.$2, job.$3, Random(job.$4));

Decision _judge(
        (TableView, PlayerAction, List<PlayerAction>, Rollouts,
                List<PlayerType?>, int)
            job) =>
    judge(job.$1, job.$2, job.$3, job.$4, job.$5, Random(job.$6));

Rollouts _work((TableView, List<PlayerAction>, List<PlayerType?>, int) job) =>
    playOut(job.$1, job.$2, job.$3, job.$4, fullRollouts ~/ _workers);
