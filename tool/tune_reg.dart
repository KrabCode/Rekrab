// Scores the regular on the decisions tool/solve_postflop.dart saved, by the
// big blinds it loses against the solver's own play, or makes it play like the
// solver.
//
// dart run tool/tune_reg.dart score <seconds> <workers>
//   Writes what the regular sees and does to build/reg_spots.jsonl.
// dart run tool/tune_reg.dart fit [write]
//   Fits trees to those, and scores them on flops they did not see. With write
//   it then fits every flop and saves lib/bots/reg_solved.dart.
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:rekrab/bots/reg.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/engine/cards.dart';
import 'package:rekrab/engine/holdem.dart';

import 'solve_postflop.dart' show preflop;

Future<void> main(List<String> args) async {
  if (args[0] == 'fit') return _fit(args.length > 1);
  final seconds = int.parse(args[1]), workers = int.parse(args[2]);
  // Shuffled, so that a run that is cut short still covers every flop.
  final lines = File('build/postflop_spots.jsonl').readAsLinesSync()
    ..shuffle(Random(1));
  final parts = await Future.wait([
    for (var w = 0; w < workers; w++)
      _start(
          [for (var i = w; i < lines.length; i += workers) lines[i]], w, seconds)
  ]);
  final rows = [for (final p in parts) ...p];
  File('build/reg_spots.jsonl')
      .writeAsStringSync([for (final r in rows) '${jsonEncode(r)}\n'].join());
  _print('${rows.length} of ${lines.length} decisions');
  _table(rows);
}

Future<List<Map<String, Object?>>> _start(
        List<String> lines, int seed, int seconds) =>
    Isolate.run(() {
      final random = Random(seed);
      final clock = Stopwatch()..start();
      return [
        for (final line in lines)
          if (clock.elapsed.inSeconds < seconds)
            _score(jsonDecode(line) as Map<String, dynamic>, random)
      ];
    });

Map<String, Object?> _score(Map<String, dynamic> row, Random random) {
  final view = replay(row);
  final spot = RegSpot(view, random, hands: 60, deals: 60);
  final menu = [for (final m in row['menu'] as List) (m as List)[1] as int];
  final plays = List.filled(menu.length, 0.0, growable: true);
  const times = 2;
  for (var i = 0; i < times; i++) {
    final action = regPostflop(view, random, 1);
    var at = 0;
    if (action.move == Move.call) {
      at = view.toCall > 0 ? 1 : 0;
    } else if (action.move == Move.raise) {
      final first = view.toCall > 0 ? 2 : 1;
      at = menu.length - 1;
      for (var m = first; m < menu.length; m++) {
        if ((menu[m] - action.to).abs() < (menu[at] - action.to).abs()) at = m;
      }
    }
    plays[at] += 1 / times;
  }
  var solver = row['plays'] as List, evs = row['evs'] as List;
  if (view.toCall == 0) {
    // Other sizes count as the nearest one the regular uses.
    final sizes = switch (view.street) {
      Street.flop => [.33, .67],
      Street.turn => [.67],
      _ => [.75],
    };
    final own = [
      0,
      for (final s in sizes)
        [for (var i = 1; i < menu.length; i++) i].reduce((a, b) =>
            (menu[b] - s * view.pot).abs() < (menu[a] - s * view.pot).abs()
                ? b
                : a)
    ];
    int nearest(int i) => i == 0
        ? 0
        : [for (var o = 1; o < own.length; o++) o].reduce((a, b) =>
            (menu[own[b]] - menu[i]).abs() < (menu[own[a]] - menu[i]).abs()
                ? b
                : a);
    final merged = List.filled(own.length, 0.0);
    final mine = List.filled(own.length, 0.0);
    for (var i = 0; i < menu.length; i++) {
      merged[nearest(i)] += solver[i] as num;
      mine[nearest(i)] += plays[i];
    }
    solver = merged;
    plays.setRange(0, own.length, mine);
    plays.length = own.length;
    evs = [for (final o in own) evs[o]];
  }
  return {
    'flop': row['flop'],
    'street': view.street.index,
    'raises': view.events
        .where((e) => e.street == view.street && e.isAggressive)
        .length,
    'tree': regTree(view),
    'features': regFeatures(view, spot),
    'solver': solver,
    'evs': evs,
    'pot': row['size'],
    'real': row['real'],
    'reg': plays,
  };
}

TableView replay(Map<String, dynamic> row) {
  final board = [for (final c in row['board'] as List) parseCard(c as String)];
  final cards = row['hole'] as String;
  final hole = [
    parseCard(cards.substring(0, 2)),
    parseCard(cards.substring(2)),
  ];
  final [opener as int, other as int, again as int] = row['pot'] as List;
  final hand = preflop((opener, other, again), board);
  final players = [...hand.liveSeats]
    ..sort((a, b) => (a + 5) % 6 - (b + 5) % 6);
  for (final step in row['line'] as List) {
    if (step is String) {
      hand.advance();
      continue;
    }
    final [kind, to as int] = step as List;
    hand.act(switch (kind) {
      'fold' => const PlayerAction.fold(),
      'check' || 'call' => const PlayerAction.call(),
      _ => PlayerAction.raise(to.clamp(
          hand.minRaiseTo(hand.toAct!), hand.maxRaiseTo(hand.toAct!))),
    });
  }
  final seat = players[row['player'] as int];
  if (hand.toAct != seat) throw StateError('$row');
  hand.seats[seat].hole = hole;
  return TableView.of(hand, seat);
}

void _table(List<Map<String, Object?>> rows) {
  _print('Big blinds lost per 100 decisions, and how often it bets or raises, '
      'calls and folds against the solver');
  for (final real in [true, false]) {
    for (var street = 1; street < 4; street++) {
      for (final (name, test) in [
        ('unbet', (int n) => n == 0),
        ('facing a bet', (int n) => n == 1),
        ('facing a raise', (int n) => n > 1),
      ]) {
        final some = [
          for (final r in rows)
            if (r['real'] == real &&
                r['street'] == street &&
                test(r['raises']! as int) &&
                !(r['evs']! as List).contains(null))
              r
        ];
        if (some.length < 30) continue;
        var lost = 0.0, pots = 0.0;
        final reg = List.filled(3, 0.0), solver = List.filled(3, 0.0);
        for (final r in some) {
          final a = r['reg']! as List, b = r['solver']! as List;
          final evs = r['evs']! as List;
          final facing = (r['raises']! as int) > 0;
          for (var i = 0; i < evs.length; i++) {
            final by = ((b[i] as num) - (a[i] as num)) * (evs[i] as num);
            lost += by;
            pots += by / (r['pot']! as num);
            final kind = facing ? min(i, 2) : (i == 0 ? 1 : 2);
            reg[kind] += a[i] as num;
            solver[kind] += b[i] as num;
          }
        }
        String mix(List<double> of) => [
              for (final i in [2, 1, 0])
                '${(100 * of[i] / some.length).round()}'.padLeft(3)
            ].join('/');
        _print('${real ? 'usual' : 'rare '} '
            '${['', 'flop', 'turn', 'river'][street].padRight(6)}'
            '${name.padRight(15)}${'${some.length}'.padLeft(6)}'
            '${(100 * lost / some.length).toStringAsFixed(1).padLeft(8)} bb'
            '${(100 * pots / some.length).toStringAsFixed(1).padLeft(7)}% pot'
            '   reg ${mix(reg)}   solver ${mix(solver)}');
      }
    }
  }
}

// ---- Fitting ----

class _Row {
  _Row(Map<String, dynamic> j)
      : flop = j['flop'] as String,
        x = [for (final v in j['features'] as List) (v as num).toDouble()],
        plays = [for (final v in j['solver'] as List) (v as num).toDouble()],
        reg = [for (final v in j['reg'] as List) (v as num).toDouble()] {
    final evs = [for (final v in j['evs'] as List) (v as num).toDouble()];
    final best = evs.reduce(max), pot = j['pot'] as num;
    losses = [for (final e in evs) (best - e) / pot];
    while (plays.length < 3) {
      plays.add(0);
      reg.add(0);
      losses.add(0);
    }
    // Splits also have to tell apart hands that lose a lot by the same move.
    y = [...plays, for (final l in losses) min(l, .5) * 2];
  }

  final String flop;
  final List<double> x, plays, reg;
  late final List<double> losses, y;

  double cost(List<double> mix) {
    var sum = 0.0;
    for (var i = 0; i < 3; i++) {
      sum += mix[i] * losses[i];
    }
    return sum;
  }
}

class _Leaf {
  _Leaf(this.rows) {
    final mix = _mean([for (final r in rows) r.plays]);
    final lost = _mean([for (final r in rows) r.losses]);
    // The solver knows its hand better than the leaf does, so moves that lose
    // with the leaf as a whole are played less.
    for (var i = 0; i < 3; i++) {
      mix[i] *= exp(-lost[i] * _sharp);
    }
    final sum = mix.fold(0.0, (a, b) => a + b);
    this.mix = [for (final m in mix) m / sum];
    _split();
  }

  final List<_Row> rows;
  late final List<double> mix;
  double gain = 0;
  int feature = -1;
  double most = 0;
  _Leaf? low, high;

  void _split() {
    final outputs = rows.first.y.length;
    final total = List.filled(outputs, 0.0);
    for (final r in rows) {
      for (var o = 0; o < outputs; o++) {
        total[o] += r.y[o];
      }
    }
    double score(List<double> sums, int n) =>
        sums.fold(0.0, (a, b) => a + b * b) / n;
    final whole = score(total, rows.length);
    for (var f = 0; f < rows.first.x.length; f++) {
      final values = [for (final r in rows) r.x[f]]..sort();
      final cuts = {
        for (var q = 1; q < 24; q++) values[values.length * q ~/ 24]
      };
      for (final cut in cuts) {
        final sums = List.filled(outputs, 0.0);
        final flops = <String>{}, others = <String>{};
        var n = 0;
        for (final r in rows) {
          if (r.x[f] > cut) {
            others.add(r.flop);
            continue;
          }
          n++;
          flops.add(r.flop);
          for (var o = 0; o < outputs; o++) {
            sums[o] += r.y[o];
          }
        }
        if (min(n, rows.length - n) < 60) continue;
        if (min(flops.length, others.length) < 6) continue;
        final g = score(sums, n) +
            score([for (var o = 0; o < outputs; o++) total[o] - sums[o]],
                rows.length - n) -
            whole;
        if (g > gain) {
          gain = g;
          feature = f;
          most = cut;
        }
      }
    }
  }

  void grow() {
    low = _Leaf([for (final r in rows) if (r.x[feature] <= most) r]);
    high = _Leaf([for (final r in rows) if (r.x[feature] > most) r]);
  }

  List<double> find(List<double> x) =>
      low == null ? mix : (x[feature] <= most ? low! : high!).find(x);

  void write(List<List<num>> steps) {
    if (low == null) {
      steps.add([-1, for (final m in mix) double.parse(m.toStringAsFixed(3))]);
      return;
    }
    final at = steps.length;
    steps.add([]);
    low!.write(steps);
    steps[at] = [
      feature,
      double.parse(most.toStringAsFixed(4)) + .00005,
      steps.length
    ];
    high!.write(steps);
  }
}

var _sharp = 0.0;

List<double> _mean(List<List<double>> of) => [
      for (var i = 0; i < of.first.length; i++)
        of.fold(0.0, (sum, x) => sum + x[i]) / of.length
    ];

_Leaf _tree(List<_Row> rows, int leaves) {
  final root = _Leaf(rows);
  final open = [root];
  while (open.length < leaves) {
    final best = open.reduce((a, b) => b.gain > a.gain ? b : a);
    if (best.gain <= 0) break;
    best.grow();
    open
      ..remove(best)
      ..addAll([best.low!, best.high!]);
  }
  return root;
}

void _fit(bool write) {
  final groups = <String, List<_Row>>{};
  for (final line in File('build/reg_spots.jsonl').readAsLinesSync()) {
    final j = jsonDecode(line) as Map<String, dynamic>;
    if ((j['evs'] as List).contains(null)) continue;
    final row = _Row(j);
    // Lines the solver hardly takes are not solved well.
    if (row.cost(row.plays) > .05) continue;
    (groups[j['tree'] as String] ??= []).add(row);
  }
  final flops = {for (final g in groups.values) for (final r in g) r.flop}
      .toList();
  final unseen = {for (var i = 0; i < flops.length; i += 4) flops[i]};
  _print('${flops.length} flops, ${unseen.length} to test on. '
      'Lost per decision in % of the pot:');
  for (final MapEntry(key: name, value: rows) in groups.entries) {
    final seen = [for (final r in rows) if (!unseen.contains(r.flop)) r];
    final test = [for (final r in rows) if (unseen.contains(r.flop)) r];
    if (test.isEmpty || seen.length < 200) continue;
    String lost(List<double> Function(_Row) mix) =>
        (100 * test.fold(0.0, (sum, r) => sum + r.cost(mix(r))) / test.length)
            .toStringAsFixed(2);
    String mixes(List<double> Function(_Row) mix) =>
        _mean([for (final r in test) mix(r)])
            .map((x) => (100 * x).round())
            .join('/');
    final out = StringBuffer('${name.padRight(8)} ${rows.length} rows: '
        'solver ${lost((r) => r.plays)}, regular ${lost((r) => r.reg)}');
    _Leaf? last;
    for (final sharp in [0.0, 10.0, 30.0]) {
      _sharp = sharp;
      for (final leaves in [12, 30, 60]) {
        last = _tree(seen, leaves);
        out.write(', $leaves/$sharp ${lost((r) => last!.find(r.x))}');
      }
    }
    _print('$out\n         solver ${mixes((r) => r.plays)}, '
        'regular ${mixes((r) => r.reg)}, tree ${mixes((r) => last!.find(r.x))}');
  }
  if (!write) return;
  _sharp = 30;
  final text = StringBuffer('''
// Made by tool/tune_reg.dart from flops solved with GTOpen. Do not edit.

/// See solvedMix in reg.dart for how to read these.
const regSolved = <String, List<List<double>>>{
''');
  for (final MapEntry(key: name, value: rows) in groups.entries) {
    if (rows.length < 600) continue;
    final steps = <List<num>>[];
    _tree(rows, 60).write(steps);
    text.writeln("  '$name': [");
    for (final s in steps) {
      text.writeln('    [${s.map((x) => x is double ? double.parse(x.toStringAsFixed(5)) : x).join(', ')}],');
    }
    text.writeln('  ],');
  }
  File('lib/bots/reg_solved.dart').writeAsStringSync('$text};\n');
}

// ignore: avoid_print
void _print(Object text) => print(text);
