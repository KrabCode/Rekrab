// Times full reviews on one core and checks that repeats agree:
// dart run tool/time_coach.dart <seed>
import 'dart:math';

import 'package:rekrab/bots/bot.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/engine/holdem.dart';

void main(List<String> args) {
  final random = Random(int.parse(args[0]));
  final times = <int>[];
  var same = 0, near = 0;
  final types = [for (var i = 0; i < 6; i++) PlayerType.values[i % 4]];
  final total = Stopwatch()..start();
  for (var n = 0; total.elapsed.inSeconds < 30; n++) {
    final h = HoldemHand(
        stacks: List.filled(6, 1000),
        button: n % 6,
        smallBlind: 1,
        bigBlind: 2,
        random: random);
    while (!h.finished) {
      final seat = h.toAct;
      if (seat == null) {
        h.advance();
        continue;
      }
      final view = TableView.of(h, seat);
      final action = decide(view, types[seat], random);
      if (!usesChart(view)) {
        final watch = Stopwatch()..start();
        final first = review(view, action, types, random).grade.index;
        times.add(watch.elapsedMilliseconds);
        final gap =
            (first - review(view, action, types, random).grade.index).abs();
        if (gap == 0) same++;
        if (gap == 1) near++;
      }
      h.act(action);
    }
  }
  times.sort();
  // ignore: avoid_print
  print('${times.length} reviews, median ${times[times.length ~/ 2]} ms, '
      '90% under ${times[times.length * 9 ~/ 10]} ms, max ${times.last} ms, '
      '$same same grade, $near one apart');
}
