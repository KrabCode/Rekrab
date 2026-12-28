// Three seats each: dart run tool/duel.dart <seed> <bb> <type> <type>
import 'dart:math';

import 'package:rekrab/bots/bot.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/engine/holdem.dart';

void main(List<String> args) {
  final random = Random(int.parse(args[0]));
  final bb = int.parse(args[1]);
  final a = PlayerType.values.byName(args[2]);
  final b = PlayerType.values.byName(args[3]);
  final watch = Stopwatch()..start();
  var hands = 0, sum = 0.0, squares = 0.0;
  while (watch.elapsed.inSeconds < 40) {
    final types = [
      for (var i = 0; i < 6; i++)
        i.isEven ? a : b
    ]..shuffle(random);
    final h = HoldemHand(
        stacks: List.filled(6, 1000),
        button: hands % 6,
        smallBlind: bb ~/ 2,
        bigBlind: bb,
        random: random);
    while (!h.finished) {
      final seat = h.toAct;
      seat == null
          ? h.advance()
          : h.act(decide(TableView.of(h, seat), types[seat], random));
    }
    var net = 0;
    for (var i = 0; i < 6; i++) {
      if (types[i] == a) net += h.seats[i].net;
    }
    final perSeat = net / bb / 3 * 100;
    sum += perSeat;
    squares += perSeat * perSeat;
    hands++;
  }
  final mean = sum / hands;
  final error = sqrt((squares / hands - mean * mean) / hands);
  // ignore: avoid_print
  print('bb$bb seed${args[0]}: ${a.name} vs ${b.name} ${mean.toStringAsFixed(1)} '
      '± ${error.toStringAsFixed(1)} bb/100 over $hands hands');
}
