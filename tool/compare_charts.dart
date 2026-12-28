// Plays preflop spots out and compares the charts with the old hand ranking:
// dart run tool/compare_charts.dart <seed>
import 'dart:math';

import 'package:rekrab/bots/bot.dart';
import 'package:rekrab/bots/charts.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/bots/ranges.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/engine/holdem.dart';

int _ranking(TableView v) {
  final p = percentileOf(v.hole);
  final open = solidRanges.open[v.position];
  if (v.preflopRaises == 0) {
    final limped = v.limpers > 0;
    if (p <= (limped ? open * .7 : open)) return 2;
    return limped && p <= open * 1.3 ? 1 : 0;
  }
  if (p <= solidRanges.threeBet) return 2;
  return p <= solidRanges.continueVsOpen(v.position,
              v.positionOf(v.lastAggressor!), v.currentBet / v.bigBlind)
      ? 1 : 0;
}

int _chart(TableView v, List<PlayerType?> types) {
  final name = handName(v.hole);
  final chart = chartSpot(v, types)!.chart;
  return chart.raise.contains(name) ? 2 : chart.call.contains(name) ? 1 : 0;
}

void main(List<String> args) {
  final random = Random(int.parse(args[0]));
  final total = Stopwatch()..start();
  while (total.elapsed.inSeconds < 45) {
    final types = [
      for (var i = 0; i < 6; i++) PlayerType.values[random.nextInt(4)]
    ];
    final h = HoldemHand(
        stacks: List.filled(6, 500),
        button: random.nextInt(6),
        smallBlind: 2,
        bigBlind: 5,
        random: random);
    final hero = random.nextInt(6);
    while (!h.finished && h.street == Street.preflop) {
      final seat = h.toAct;
      if (seat == null) break;
      final v = TableView.of(h, seat);
      if (seat == hero) {
        if (!usesChart(v) || v.toCall == 0 || chartSpot(v, types) == null) break;
        final a = _ranking(v), b = _chart(v, types);
        // Only the spots they disagree on can tell them apart.
        if (a == b) {
          // ignore: avoid_print
          print('same');
          break;
        }
        final to = v.preflopRaises == 0
            ? v.bigBlind * (3 + v.limpers)
            : (v.currentBet * 3.5).round();
        final options = [
          const PlayerAction.fold(),
          const PlayerAction.call(),
          PlayerAction.raise(v.clampRaise(to)),
        ];
        final r = playOut(v, options, types, random.nextInt(1 << 31), 2000);
        final ev = [for (final x in r) x.reduce((p, q) => p + q) / x.length / 5];
        // ignore: avoid_print
        print('diff ${v.preflopRaises} ${positionName(v.position)} '
            '${handName(v.hole)} $a $b ${ev.map((e) => e.toStringAsFixed(3)).join(' ')}');
        break;
      }
      h.act(decide(v, types[seat], random));
    }
  }
}
