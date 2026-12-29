// Scores the coach on the decisions tool/solve_postflop.dart saved. The solver
// knows what every option is worth, so this counts what the coach's favourite
// really loses, how often it marks down a fine move, and how often it lets a
// bad one through. Everyone is a regular, since the solver's opponents are
// balanced too.
//
// dart run tool/tune_coach.dart <seconds> <workers> <rollouts> <player type
//   that carries on for you>...
//   Writes every value to build/coach_spots.jsonl.
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/river.dart';
import 'package:rekrab/engine/holdem.dart';

import 'tune_reg.dart' show replay;

const _names = [
  'decisions', 'pot lost by favourite', 'options', 'value off by', //
  'fine', 'marked down', 'bad', 'let through',
];

Future<void> main(List<String> args) async {
  final seconds = int.parse(args[0]), workers = int.parse(args[1]);
  final rollouts = int.parse(args[2]);
  final lines = File('build/postflop_spots.jsonl').readAsLinesSync()
    ..shuffle(Random(7));
  final selves = [for (final a in args.skip(3)) PlayerType.values.byName(a)];
  final parts = await Future.wait([
    for (var w = 0; w < workers; w++)
      _start([for (var i = w; i < lines.length; i += workers) lines[i]],
          seconds, rollouts, w, selves)
  ]);
  File('build/coach_spots.jsonl')
      .writeAsStringSync([for (final p in parts) ...p.$2].join());
  for (final self in selves) {
    for (final street in ['flop', 'turn', 'river', 'all']) {
      final sums = List.filled(_names.length, 0.0);
      for (final p in parts) {
        for (final MapEntry(:key, :value) in p.$1.entries) {
          final [who, where] = key.split(' ');
          if (who != self.name || street != 'all' && where != street) continue;
          for (var i = 0; i < sums.length; i++) {
            sums[i] += value[i];
          }
        }
      }
      String share(int a, int b) =>
          '${(100 * sums[a] / max(1, sums[b])).toStringAsFixed(1)}%';
      // ignore: avoid_print
      print('${self.name.padRight(8)}${street.padRight(6)}'
          '${sums[0].round()} decisions: favourite loses ${share(1, 0)} of '
          'the pot, values off by ${share(3, 2)}, fine moves marked down '
          '${share(5, 4)} of ${sums[4].round()}, bad moves let through '
          '${share(7, 6)} of ${sums[6].round()}');
    }
  }
}

Future<(Map<String, List<double>>, List<String>)> _start(List<String> lines, int seconds,
        int rollouts, int seed, List<PlayerType> selves) =>
    Isolate.run(() {
      final random = Random(seed);
      final types = List<PlayerType?>.filled(6, PlayerType.reg);
      final sums = <String, List<double>>{};
      final raw = <String>[];
      final clock = Stopwatch()..start();
      for (final line in lines) {
        if (clock.elapsed.inSeconds >= seconds) break;
        final row = jsonDecode(line) as Map<String, dynamic>;
        if ((row['evs'] as List).contains(null)) continue;
        final view = replay(row);
        final evs = [for (final v in row['evs'] as List) (v as num) * 100.0];
        final plays = [for (final v in row['plays'] as List) v as num];
        final pot = view.pot + view.toCall;
        final top = evs.reduce(max);
        // Lines the solver hardly takes are not solved well.
        var own = 0.0;
        for (var i = 0; i < evs.length; i++) {
          own += plays[i] * (top - evs[i]);
        }
        if (own > .05 * pot) continue;
        final options = [
          for (final m in row['menu'] as List)
            switch ((m as List)[0]) {
              'fold' => const PlayerAction.fold(),
              'check' || 'call' => const PlayerAction.call(),
              _ => PlayerAction.raise(view.clampRaise(m[1] as int)),
            }
        ];
        final seed = random.nextInt(1 << 31);
        for (final self in selves) {
          final s = sums['${self.name} ${view.street.name}'] ??=
              List.filled(_names.length, 0);
          final played = canSolveRiver(view, types)
              ? [for (final v in solveRiver(view, options).values) [v]]
              : playOut(view, options, types, seed, rollouts, self: self);
          final values = [
            for (final r in played) r.reduce((a, b) => a + b) / r.length
          ];
          final best = values.indexOf(values.reduce(max));
          raw.add('${jsonEncode({
                'self': self.name,
                'street': view.street.name,
                'pot': pot,
                'spot': [row['pot'], row['board'], row['line'], row['hole'], row['menu']],
                'evs': evs,
                'values': values,
                // How far off each gap to the favourite can be by luck.
                'errors': [
                  for (var i = 0; i < values.length; i++)
                    _error(played[best], played[i])
                ],
              })}\n');
          s[0]++;
          s[1] += (top - evs[best]) / pot;
          for (var i = 0; i < evs.length; i++) {
            final lost = (top - evs[i]) / pot;
            s[2]++;
            s[3] += ((values[best] - values[i]) / pot - lost).abs();
            final grade = gradeOf(view, played[best], played[i],
                solved: canSolveRiver(view, types));
            if (lost <= .02) {
              s[4]++;
              if (grade.index >= Grade.mistake.index) s[5]++;
            } else if (lost > .2) {
              s[6]++;
              if (grade.index <= Grade.close.index) s[7]++;
            }
          }
        }
      }
      return (sums, raw);
    });

double _error(List<double> a, List<double> b) {
  final gaps = [for (var i = 0; i < a.length; i++) a[i] - b[i]];
  final mean = gaps.reduce((x, y) => x + y) / gaps.length;
  return sqrt(gaps.fold(0.0, (s, g) => s + (g - mean) * (g - mean))) /
      gaps.length;
}
