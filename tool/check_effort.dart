// How often each level of the Coach slider gives the same grade as a very long
// count, against types other than the Reg, and how long it takes:
//
// dart run tool/check_effort.dart <seconds> <workers> <seed>
//   Against one Reg nothing is played out. tool/check_grades.py has that.
import 'dart:isolate';
import 'dart:math';

import 'package:rekrab/bots/bot.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/reg.dart';
import 'package:rekrab/bots/river.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/engine/holdem.dart';

const _levels = {'Fast': 800, 'Medium': 2400, 'Accurate': 8000};
const _long = 16000;

typedef _Spot = ({bool alone, int truth, List<(int, int)> given});

Future<void> main(List<String> args) async {
  final seconds = int.parse(args[0]), workers = int.parse(args[1]);
  final seed = int.parse(args[2]);
  final spots = [
    for (final part in await Future.wait([
      for (var i = 0; i < workers; i++)
        Isolate.run(() => _run(seconds, seed * 100 + i))
    ]))
      ...part
  ];
  for (final (name, some) in [
    ('all', spots),
    ('one opponent', [...spots.where((s) => s.alone)]),
    ('several', [...spots.where((s) => !s.alone)]),
  ]) {
    if (some.isEmpty) continue;
    for (var l = 0; l < _levels.length; l++) {
      final gaps = [for (final s in some) (s.given[l].$1 - s.truth).abs()];
      final wrong =
          some.where((s) => s.truth == 0 && s.given[l].$1 >= 2).length;
      final times = [for (final s in some) s.given[l].$2]..sort();
      // ignore: avoid_print
      print('$name, ${_levels.keys.elementAt(l)}: ${some.length} decisions, same '
          '${(100 * gaps.where((g) => g == 0).length / some.length).toStringAsFixed(1)}%, '
          'one apart ${(100 * gaps.where((g) => g == 1).length / some.length).toStringAsFixed(1)}%, '
          'good called a mistake $wrong, '
          'one core median ${times[times.length ~/ 2]} ms, 90% under ${times[times.length * 9 ~/ 10]} ms');
    }
  }
}

List<_Spot> _run(int seconds, int seed) {
  final random = Random(seed);
  final spots = <_Spot>[];
  final clock = Stopwatch()..start();
  while (true) {
    final types = [
      for (var i = 0; i < 6; i++) PlayerType.values[random.nextInt(4)]
    ];
    final h = HoldemHand(
        stacks: List.filled(6, 1000),
        button: random.nextInt(6),
        smallBlind: 5,
        bigBlind: 10,
        random: random);
    while (!h.finished) {
      if (clock.elapsed.inSeconds >= seconds) return spots;
      final seat = h.toAct;
      if (seat == null) {
        h.advance();
        continue;
      }
      final view = TableView.of(h, seat);
      final usual = decide(view, types[seat], random);
      if (!usesChart(view) && random.nextInt(4) == 0) {
        // Any move, since bad ones have to be noticed too.
        final options = optionsFor(view, usual);
        final action = options[random.nextInt(options.length)];
        spots.add((
          alone: view.opponents.length == 1,
          truth: _grade(view, action, options, types, _long, random).$1,
          given: [
            for (final hands in _levels.values)
              _grade(view, action, options, types, hands, random)
          ],
        ));
      }
      h.act(usual);
    }
  }
}

/// Like the app does it, but on one core.
(int, int) _grade(TableView view, PlayerAction action,
    List<PlayerAction> options, List<PlayerType?> types, int hands, Random random) {
  final watch = Stopwatch()..start();
  if (canSolve(view)) {
    final depth = _levels.values.toList().indexOf(hands);
    final solver = RiverSolver(view, optionsFor(view, action), types: types)
      ..run(depth < 0 ? 1200 : riverRoundsFor(Depth.values[depth]));
    final grade = reviewRiver(view, action, types, random, solver).grade;
    return (grade.index, watch.elapsedMilliseconds);
  }
  final all = [for (final _ in options) <double>[]];
  var played = 0;
  do {
    final part =
        playOut(view, options, types, random.nextInt(1 << 31), hands ~/ 4);
    for (var o = 0; o < all.length; o++) {
      all[o].addAll(part[o]);
    }
    played += hands ~/ 4;
  } while (played < hands &&
      !isSettled(view, action, options, all, all.first.length * hands ~/ played));
  final values = [for (final r in all) r.reduce((a, b) => a + b) / r.length];
  final best = all[values.indexOf(values.reduce(max))];
  final chosen = all[options
      .indexWhere((o) => o.move == action.move && o.to == action.to)];
  return (gradeOf(view, best, chosen).index, watch.elapsedMilliseconds);
}
