// Turns the decisions tool/solve_postflop.dart saved into numbers for
// tool/train_values.py.
//
// dart run tool/value_data.dart <workers> <from>.jsonl <to>.bin [tracked] [late]
//   From three_spots.jsonl it takes the ones with everyone still in, and adds
//   what matters with several opponents.
//   With tracked it adds what the hands do against those the network thinks
//   both still have, for the second network.
//   With late it takes only turns and rivers, and adds what matters there.
//   Rows of 32-bit floats: flop, street, bets on it, whether the line was the
//   solver's own, what the solver's own play loses, the spot, and for each of
//   six options: whether it exists, how often it is played, its value in pots
//   and what it is like. Flops are numbered in the order they first appear,
//   and named in <to>.flops.
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:rekrab/bots/spot_features.dart';
import 'package:rekrab/bots/tracked_ranges.dart';
import 'package:rekrab/engine/holdem.dart';

import 'solve_postflop.dart' show replay;

const _options = 6;

Future<void> main(List<String> args) async {
  final workers = int.parse(args[0]);
  final groups = <String, List<String>>{};
  await for (final line in File(args[1])
      .openRead()
      .transform(utf8.decoder)
      .transform(const LineSplitter())) {
    if (!line.endsWith('}')) continue; // Still being written.
    final from = line.indexOf('"flop":"') + 8;
    (groups[line.substring(from, line.indexOf('"', from))] ??= []).add(line);
  }
  final flops = groups.keys.toList();
  final next = [for (var w = 0; w < workers; w++) <(int, List<String>)>[]];
  for (var i = 0; i < flops.length; i++) {
    next[i % workers].add((i, groups[flops[i]]!));
  }
  groups.clear();
  final parts = await Future.wait([
    for (final n in next) _start(n, args.contains('tracked'), args.contains('late'))
  ]);
  final out = File(args[2]).openWrite();
  var width = 0, rows = 0;
  for (final (w, data) in parts) {
    if (w == 0) continue;
    width = w;
    rows += data.length ~/ w;
    out.add(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
  }
  await out.close();
  File('${args[2]}.flops').writeAsStringSync(flops.join('\n'));
  // ignore: avoid_print
  print('$rows decisions on ${flops.length} flops, $width numbers each');
}

Future<(int, Float32List)> _start(
        List<(int, List<String>)> flops, bool tracked, bool late) =>
    Isolate.run(() => _work(flops, tracked, late));

(int, Float32List) _work(
    List<(int, List<String>)> flops, bool tracked, bool late) {
  final all = <double>[];
  var width = 0;
  for (final (number, lines) in flops) {
    final random = Random(number);
    var last = '';
    RangeField? field, later;
    for (final line in lines) {
      final row = jsonDecode(line) as Map<String, dynamic>;
      final evs = row['evs'] as List;
      if (evs.contains(null)) continue;
      if (late && (row['board'] as List).length < 4) continue;
      final view = replay(row);
      final crowd = (row['pot'] as List).length > 3;
      if (crowd && view.opponents.length < 2) continue;
      final key = '${row['line']}${row['player']}';
      if (key != last) {
        field = RangeField(view, random);
        if (tracked) later = trackedField(view, random);
      }
      last = key;
      final pot = view.pot + view.toCall;
      final values = [for (final v in evs) (v as num) * view.bigBlind / pot];
      final plays = [for (final v in row['plays'] as List) (v as num).toDouble()];
      final top = values.reduce(max);
      var own = 0.0;
      for (var i = 0; i < values.length; i++) {
        own += plays[i] * (top - values[i]);
      }
      final start = all.length;
      all.addAll([
        number.toDouble(),
        view.street.index.toDouble(),
        view.events
            .where((e) => e.street == view.street && e.isAggressive)
            .length
            .toDouble(),
        row['real'] == true ? 1 : 0,
        own,
        ...spotFeatures(view, field!, field.handFeatures(view.hole)),
        if (later != null) ...[
          ...later.shape,
          ...later.handFeatures(view.hole),
        ],
        if (crowd) ...crowdFeatures(view, field),
        if (late) ...lateFeatures(view, later ?? field),
      ]);
      final menu = row['menu'] as List;
      for (var i = 0; i < _options; i++) {
        if (i >= menu.length || menu[i][0] == 'fold') {
          all.addAll([
            i < menu.length ? 1 : 0,
            i < menu.length ? plays[i] : 0,
            0,
            -1, 0, 0, 0, //
          ]);
          continue;
        }
        final action = switch (menu[i][0]) {
          'check' || 'call' => const PlayerAction.call(),
          _ => PlayerAction.raise(view.clampRaise(menu[i][1] as int)),
        };
        all.addAll([1, plays[i], values[i], ...optionFeatures(view, action)]);
      }
      width = all.length - start;
    }
  }
  return (width, Float32List.fromList(all));
}
