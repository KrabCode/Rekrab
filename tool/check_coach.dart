// Scores ways to grade on decisions from tool/solve_postflop.dart, all on the
// same ones. Only flops the network was not trained on count, every sixth.
//
// dart run tool/check_coach.dart <seconds> <workers> <from>.jsonl <way>...
//   Ways are quick, tracked, solved, river (only its solver) and rollouts. With each way that is
//   too slow for all of them, the others stop at the same decisions.
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/river.dart';
import 'package:rekrab/engine/holdem.dart';

import 'solve_postflop.dart' show replay;

/// [grades] has the right grade of every option, then those of each way.
typedef _Row = (
  int street,
  List<double> lost,
  List<List<double>> guessed,
  List<List<Grade>> grades
);

Future<void> main(List<String> args) async {
  final seconds = int.parse(args[0]), workers = int.parse(args[1]);
  final ways = args.skip(3).toList();
  final lines = <String>[];
  await for (final line in File(args[2])
      .openRead()
      .transform(utf8.decoder)
      .transform(const LineSplitter())) {
    final from = line.indexOf('-') + 1;
    if (!line.endsWith('}')) continue;
    // ALL is for ways that never learned from any of them.
    if (Platform.environment.containsKey('ALL') ||
        int.parse(line.substring(from, line.indexOf('"', from))) % 6 == 0) {
      lines.add(line);
    }
  }
  lines.shuffle(Random(5));
  final parts = await Future.wait([
    for (var w = 0; w < workers; w++)
      _start([for (var i = w; i < lines.length; i += workers) lines[i]], w,
          seconds, ways)
  ]);
  final rows = [for (final p in parts) ...p];
  for (final (street, name) in const [(1, 'flop'), (2, 'turn'), (3, 'river'), (0, 'all')]) {
    final some = [for (final r in rows) if (street == 0 || r.$1 == street) r];
    if (some.isEmpty) continue;
    for (var w = 0; w < ways.length; w++) {
      var regret = 0.0, off = 0.0;
      var options = 0, fine = 0, down = 0, bad = 0, through = 0;
      var graded = 0, same = 0, called = 0, wrongly = 0;
      for (final (_, lost, guessed, grades) in some) {
        for (var i = 0; i < lost.length && grades[w + 1].isNotEmpty; i++) {
          final given = grades[w + 1][i], right = grades[0][i];
          graded++;
          if (given == right) same++;
          if (given.index >= Grade.mistake.index) {
            called++;
            if (right == Grade.good) wrongly++;
          }
        }
        final guess = guessed[w];
        regret += lost[guess.indexOf(guess.reduce(min))];
        for (var i = 0; i < lost.length; i++) {
          options++;
          off += (min(3, guess[i]) - min(3, lost[i])).abs();
          if (lost[i] <= .02) {
            fine++;
            if (guess[i] > .15) down++;
          } else if (lost[i] > .2) {
            bad++;
            if (guess[i] <= .15) through++;
          }
        }
      }
      String share(num a, num b) =>
          '${(100 * a / max(1, b)).toStringAsFixed(2).padLeft(6)}%';
      // ignore: avoid_print
      print('${name.padRight(6)}${ways[w].padRight(9)}${'${some.length}'.padLeft(6)}'
          ' spots: favourite loses${share(regret, some.length)}, gaps off'
          '${share(off, options)}, fine marked down${share(down, fine)}, '
          'bad let through${share(through, bad)}'
          '${graded == 0 ? '' : ', same grade${share(same, graded)}, '
              'of $called called a mistake or worse good${share(wrongly, called)}'}');
    }
  }
}

Future<List<_Row>> _start(
        List<String> lines, int seed, int seconds, List<String> ways) =>
    Isolate.run(() {
      final random = Random(seed);
      final types = List<PlayerType?>.filled(6, PlayerType.reg);
      final clock = Stopwatch()..start();
      final rows = <_Row>[];
      for (final line in lines) {
        if (clock.elapsed.inSeconds >= seconds) break;
        final row = jsonDecode(line) as Map<String, dynamic>;
        if ((row['evs'] as List).contains(null)) continue;
        final view = replay(row);
        if ((row['pot'] as List).length > 3 && view.opponents.length < 2) {
          continue;
        }
        if ((ways.contains('river') || ways.contains('both')) && view.street != Street.river) continue;
        final pot = view.pot + view.toCall;
        List<double> gaps(List<double> values) {
          final top = values.reduce(max);
          return [for (final v in values) (top - v) / pot];
        }

        final lost = gaps([
          for (final v in row['evs'] as List) (v as num) * 1.0 * view.bigBlind
        ]);
        final plays = row['plays'] as List;
        var own = 0.0;
        for (var i = 0; i < lost.length; i++) {
          own += lost[i] * (plays[i] as num);
        }
        if (own > .05) continue;
        final options = [
          for (final m in row['menu'] as List)
            switch ((m as List)[0]) {
              'fold' => const PlayerAction.fold(),
              'check' || 'call' => const PlayerAction.call(),
              _ => PlayerAction.raise(view.clampRaise(m[1] as int)),
            }
        ];
        final guessed = <List<double>>[];
        final grades = [
          [
            for (var i = 0; i < lost.length; i++)
              gradeByNet(lost[i], (plays[i] as num).toDouble())
          ]
        ];
        for (final way in ways) {
          final depth = Depth.values.asNameMap()[way];
          if (depth != null) {
            final opinions = askCoach(view, options, depth);
            guessed.add(gaps(opinions.average.values));
            grades.add([
              for (var i = 0; i < options.length; i++)
                mildest(view, opinions, i)
            ]);
            continue;
          }
          if (way == 'river') {
            grades.add(const []);
            guessed.add(gaps(solveRiver(view, options).values));
            continue;
          }
          final played = playOut(
              view, options, types, random.nextInt(1 << 31), 2400);
          final values = [
            for (final r in played) r.reduce((a, b) => a + b) / r.length
          ];
          final best = played[values.indexOf(values.reduce(max))];
          guessed.add(gaps(values));
          grades.add([for (final r in played) gradeOf(view, best, r)]);
        }
        rows.add((view.street.index, lost, guessed, grades));
      }
      return rows;
    });
