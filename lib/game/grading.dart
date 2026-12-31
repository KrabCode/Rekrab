import 'dart:math';

import 'package:flutter/foundation.dart';

import '../bots/bot.dart';
import '../bots/coach.dart';
import '../bots/habits.dart';
import '../bots/reads.dart';
import '../bots/reg.dart';
import '../bots/river.dart';
import '../bots/table_view.dart';
import '../engine/holdem.dart';

typedef Grader = Future<Decision> Function(
    TableView view, PlayerAction action, List<PlayerType?> types, Random random);

typedef Thinker = Future<PlayerAction> Function(TableView view, PlayerType type,
    List<PlayerType?> types, Random random);

const _workers = 6;

/// How long the coach thinks. It plays every option out up to [hands] times,
/// but stops at a quarter or more once the grade is clear.
enum Effort {
  fast('Fast', 800, Depth.quick),
  medium('Medium', 2400, Depth.tracked),
  accurate('Accurate', 8000, Depth.solved);

  const Effort(this.label, this.hands, this.depth);

  final String label;
  final int hands;

  /// Against one regular, where nothing is played out.
  final Depth depth;

  static const standard = kIsWeb ? fast : accurate;
}

/// The full review, spread over background workers to keep the table smooth.
Future<Decision> gradeInBackground(TableView view, PlayerAction action,
    List<PlayerType?> types, Random random,
    {Effort effort = Effort.standard}) async {
  if (usesChart(view)) return reviewPreflop(view, action, types);
  if (canAskNet(view, types)) {
    final job =
        (view, action, types, random.nextInt(1 << 31), effort.depth);
    return kIsWeb ? _net(job) : compute(_net, job);
  }
  if (canSolve(view)) {
    if (!kIsWeb) {
      return compute(_river,
          (view, action, types, random.nextInt(1 << 31), effort.depth));
    }
    final solver = await _inPieces(
        RiverSolver(view, optionsFor(view, action), types: types),
        riverRoundsFor(effort.depth));
    return reviewRiver(view, action, types, random, solver);
  }
  if (kIsWeb) return _gradeInPieces(view, action, types, random, effort);
  final options = optionsFor(view, action);
  final all = [for (final _ in options) <double>[]];
  final each = (effort.hands / 4 / _workers).ceil();
  var played = 0;
  do {
    played += each * _workers;
    final parts = await Future.wait([
      for (var i = 0; i < _workers; i++)
        compute(_work, (view, options, types, random.nextInt(1 << 31), each))
    ]);
    for (var o = 0; o < all.length; o++) {
      for (final p in parts) {
        all[o].addAll(p[o]);
      }
    }
  } while (played < effort.hands &&
      !isSettled(view, action, options, all,
          all.first.length * effort.hands ~/ played));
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
  final all = [for (final _ in options) <double>[]];
  var played = 0;
  while (played < effort.hands) {
    final part =
        playOut(view, options, types, random.nextInt(1 << 31), 8);
    for (var o = 0; o < all.length; o++) {
      all[o].addAll(part[o]);
    }
    played += 8;
    if (played >= effort.hands ~/ 4 &&
        played % 40 == 0 &&
        isSettled(view, action, options, all,
            all.first.length * effort.hands ~/ played)) {
      break;
    }
    await rest();
  }
  return judge(view, action, options, all, types, random);
}

/// What an opponent does, worked out without holding up the table.
Future<PlayerAction> decideInBackground(TableView view, PlayerType type,
    List<PlayerType?> types, Random random) async {
  if (!canSolve(view)) return decide(view, type, random, types: types);
  if (!kIsWeb) {
    return compute(_decide, (view, type, types, random.nextInt(1 << 31)));
  }
  final options = regOptions(view);
  final solver =
      await _inPieces(RiverSolver(view, options, types: types), regRounds ~/ 2);
  return pick(view, options, solver.solution(), random, habits[type]!);
}

PlayerAction _decide((TableView, PlayerType, List<PlayerType?>, int) job) =>
    decide(job.$1, job.$2, Random(job.$4), types: job.$3);

/// For browsers, with a short break after every piece to draw the table.
Future<RiverSolver> _inPieces(RiverSolver solver, int rounds) async {
  final clock = Stopwatch()..start();
  for (var n = 0; n < rounds; n++) {
    solver.run(1);
    if (clock.elapsedMilliseconds < 12) continue;
    await Future<void>.delayed(const Duration(milliseconds: 4));
    clock.reset();
  }
  return solver;
}

Decision _river(
        (TableView, PlayerAction, List<PlayerType?>, int, Depth) job) =>
    reviewRiver(job.$1, job.$2, job.$3, Random(job.$4),
        riverSolver(job.$1, job.$2, job.$3, job.$5));

Decision _net((TableView, PlayerAction, List<PlayerType?>, int, Depth) job) =>
    reviewByNet(job.$1, job.$2, job.$3, Random(job.$4), depth: job.$5);

Decision _judge(
        (TableView, PlayerAction, List<PlayerAction>, Rollouts,
                List<PlayerType?>, int)
            job) =>
    judge(job.$1, job.$2, job.$3, job.$4, job.$5, Random(job.$6));

Rollouts _work(
        (TableView, List<PlayerAction>, List<PlayerType?>, int, int) job) =>
    playOut(job.$1, job.$2, job.$3, job.$4, job.$5);
