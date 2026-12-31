// Looks for kinds of spots where the bots or the coach are far from the solver,
// in decisions from tool/solve_postflop.dart. An average over all spots hides
// what is rare, so this sorts them by street, bets, board and hand.
//
// dart run tool/find_flaws.dart <seconds> <workers> <from>.jsonl...
//   With NET set the bots only use the quick network, as in play-outs.
//   Only boards the networks were not trained on count, or all with ALL set.
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/bots/reg.dart';
import 'package:rekrab/bots/solver_net.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/engine/cards.dart';
import 'package:rekrab/engine/evaluator.dart';
import 'package:rekrab/engine/holdem.dart';

import 'solve_postflop.dart' show replay;

/// What the bot loses more than the solver, how many options were graded, how
/// many good ones the coach called a mistake and how many bad ones it let pass.
typedef _Row = (
  List<String> kinds,
  double lost,
  int graded,
  int harsh,
  int lenient,
  String text
);

Future<void> main(List<String> args) async {
  final seconds = int.parse(args[0]), workers = int.parse(args[1]);
  final lines = <String>[];
  for (final path in args.skip(2)) {
    await for (final line in File(path)
        .openRead()
        .transform(utf8.decoder)
        .transform(const LineSplitter())) {
      final from = line.indexOf('-') + 1;
      if (!line.endsWith('}')) continue;
      if (Platform.environment.containsKey('ALL') ||
          int.parse(line.substring(from, line.indexOf('"', from))) % 6 == 0) {
        lines.add(line);
      }
    }
  }
  lines.shuffle(Random(7));
  final parts = await Future.wait([
    for (var w = 0; w < workers; w++)
      _score([for (var i = w; i < lines.length; i += workers) lines[i]], seconds)
  ]);
  final rows = [for (final p in parts) ...p];
  final groups = <String, List<_Row>>{};
  for (final r in rows) {
    for (var i = 0; i < r.$1.length; i++) {
      for (var j = i; j < r.$1.length; j++) {
        final kind = i == j ? r.$1[i] : '${r.$1[i]}, ${r.$1[j]}';
        (groups[kind] ??= []).add(r);
      }
    }
  }
  double mean(List<_Row> of, double Function(_Row) f) =>
      of.fold(0.0, (s, r) => s + f(r)) / of.length;
  String share(num n) => '${(100 * n).toStringAsFixed(1)}%';
  String about(List<_Row> of) {
    final graded = of.fold(0, (s, r) => s + r.$3);
    return 'bot loses ${share(mean(of, (r) => r.$2))}, coach too harsh '
        '${share(of.fold(0, (s, r) => s + r.$4) / graded)}, too lenient '
        '${share(of.fold(0, (s, r) => s + r.$5) / graded)}, ${of.length} spots';
  }

  stdout.writeln('all: ${about(rows)}');
  // Only what chance does not explain, two errors below the average.
  void worst(String title, double Function(_Row) f) {
    final low = {
      for (final MapEntry(:key, value: of) in groups.entries)
        if (of.length >= 40)
          key: () {
            final m = mean(of, f);
            return m - 2 * sqrt(mean(of, (r) => pow(f(r) - m, 2) * 1.0) / of.length);
          }()
    };
    final order = low.keys.toList()..sort((a, b) => low[b]!.compareTo(low[a]!));
    stdout.writeln('\n$title');
    for (final k in order.take(14)) {
      stdout.writeln('  $k: ${about(groups[k]!)}');
    }
  }

  worst('Where the bots lose the most', (r) => r.$2);
  worst('Where the coach is too harsh', (r) => r.$4 / r.$3);
  worst('Where the coach is too lenient', (r) => r.$5 / r.$3);
  rows.sort((a, b) => b.$2.compareTo(a.$2));
  stdout.writeln('\nWorst spots of the bots');
  for (final r in rows.take(12)) {
    stdout.writeln('  ${share(r.$2)} ${r.$6}');
  }
}

Future<List<_Row>> _score(List<String> lines, int seconds) => Isolate.run(() {
      final clock = Stopwatch()..start();
      final rows = <_Row>[];
      for (final line in lines) {
        if (clock.elapsed.inSeconds >= seconds) break;
        final row = jsonDecode(line) as Map<String, dynamic>;
        final evs = row['evs'] as List, plays = row['plays'] as List;
        if (evs.contains(null)) continue;
        final view = replay(row);
        if ((row['pot'] as List).length > 3 && view.opponents.length < 2) {
          continue;
        }
        final pot = view.pot + view.toCall;
        final top = evs.cast<num>().reduce(max);
        final lost = [for (final v in evs) (top - (v as num)) * view.bigBlind / pot];
        double cost(List<num> mix) => [
              for (var i = 0; i < lost.length; i++) lost[i] * mix[i]
            ].reduce((a, b) => a + b);
        final own = cost(plays.cast<num>());
        if (own > .05) continue;
        final options = [
          for (final m in row['menu'] as List)
            switch ((m as List)[0]) {
              'fold' => const PlayerAction.fold(),
              'check' || 'call' => const PlayerAction.call(),
              _ => PlayerAction.raise(view.clampRaise(m[1] as int)),
            }
        ];
        final mix = Platform.environment.containsKey('NET')
            ? askNet(view, options).mix
            : askReg(view, options).mix;
        final opinions = askCoach(view, options, Depth.tracked);
        var harsh = 0, lenient = 0;
        for (var i = 0; i < options.length; i++) {
          final right = gradeByNet(lost[i], (plays[i] as num).toDouble());
          final given = mildest(view, opinions, i);
          if (right == Grade.good && given.index >= Grade.mistake.index) harsh++;
          if (right.index >= Grade.mistake.index && given == Grade.good) lenient++;
        }
        rows.add((
          _kinds(view),
          cost(mix) - own,
          options.length,
          harsh,
          lenient,
          '${row['pot']} ${row['stack']} bb ${(row['board'] as List).join()} '
              '${row['hole']} ${row['line']} ${row['menu']} solver $plays '
              'bot ${[for (final m in mix) m.toStringAsFixed(2)]} worth $evs'
        ));
      }
      return rows;
    });

/// How a spot differs from others, one word for each way.
List<String> _kinds(TableView view) {
  final bets = view.events
      .where((e) => e.street == view.street && e.isAggressive)
      .length;
  final price = view.toCall / max(1, view.pot - view.toCall);
  final ranks = [for (final c in view.board) rankOf(c)];
  final most = ranks.map((r) => ranks.where((x) => x == r).length).reduce(max);
  final kinds = ranks.toSet().length;
  final suits = [for (final c in view.board) suitOf(c)];
  final flush = suits.map((s) => suits.where((x) => x == s).length).reduce(max);
  final deep = view.stack / view.pot;
  final made = categoryOf(evaluate(view.hole, view.board));
  final there = view.board.length < 5 ? 0 : categoryOf(evaluate(view.board));
  return [
    view.street.name,
    bets == 0 ? 'no bet' : bets > 2 ? '3+ bets' : '$bets bet${bets > 1 ? 's' : ''}',
    if (bets > 0)
      price < .4 ? 'small bet' : price < 1 ? 'normal bet' : price < 2 ? 'big bet' : 'huge bet',
    most > 2 ? 'trips on board' : ranks.length - kinds > 1 ? 'two pairs on board' : most > 1 ? 'paired board' : 'no pair on board',
    flush > 3 ? 'four of a suit' : flush > 2 ? 'three of a suit' : 'no flush there',
    made == there ? 'plays the board' : const ['high card', 'pair', 'two pair', 'trips', 'straight', 'flush', 'full house', 'quads', 'straight flush'][made],
    deep < 1 ? 'short' : deep > 5 ? 'deep' : 'normal stack',
    if (view.opponents.length > 1) 'several players',
  ];
}
