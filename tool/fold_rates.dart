// How often each type folds, by spot, to compare with published rates:
// dart run tool/fold_rates.dart <seed> <seconds>
// Each line is: spot type folds chances
import 'dart:math';

import 'package:rekrab/bots/bot.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/engine/holdem.dart';

void main(List<String> args) {
  final random = Random(int.parse(args[0]));
  final seconds = int.parse(args[1]);
  final counts = <String, List<int>>{};
  final watch = Stopwatch()..start();
  for (var n = 0; watch.elapsed.inSeconds < seconds; n++) {
    final types = [
      for (var i = 0; i < 6; i++) PlayerType.values[random.nextInt(4)]
    ];
    final h = HoldemHand(
        stacks: List.filled(6, 1000),
        button: n % 6,
        smallBlind: 5,
        bigBlind: 10,
        random: random);
    while (!h.finished) {
      final seat = h.toAct;
      if (seat == null) {
        h.advance();
        continue;
      }
      final view = TableView.of(h, seat);
      final action = decide(view, types[seat], random);
      if (_spot(view) case final spot?) {
        final c = counts['$spot ${types[seat].name}'] ??= [0, 0];
        if (action.move == Move.fold) c[0]++;
        c[1]++;
      }
      h.act(action);
    }
  }
  // ignore: avoid_print
  counts.forEach((k, c) => print('$k ${c[0]} ${c[1]}'));
}

String? _spot(TableView view) {
  if (view.toCall == 0) return null;
  if (view.street == Street.preflop) {
    final raiser = view.lastAggressor;
    if (view.preflopRaises == 1 &&
        !view.preflop.any((e) => e.kind == EventKind.call)) {
      return '${positionName(view.position)}-vs-'
          '${positionName(view.positionOf(raiser!))}';
    }
    if (view.preflopRaises == 2 &&
        view.preflop.any((e) => e.seat == view.seat && e.isAggressive)) {
      return '3bet-${positionName(view.position)}';
    }
    if (view.preflopRaises == 3 &&
        view.preflop.where((e) => e.isAggressive).elementAt(1).seat ==
            view.seat) {
      return '4bet';
    }
    return null;
  }
  // Heads-up against a single bet.
  if (view.opponents.length != 1) return null;
  final raises = view.events
      .where((e) => e.street == view.street && e.isAggressive)
      .length;
  if (raises != 1) return null;
  final size = view.toCall / (view.pot - view.toCall);
  return '${view.street.name}-${size < .42 ? 33 : size < .62 ? 50 : size < .87 ? 75 : 100}';
}
