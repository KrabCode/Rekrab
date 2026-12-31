// Which way of carrying on wins the most against each type, after the flop and
// against one opponent. Both sides get the same cards and dice each time:
// dart run tool/tune_answers.dart <seconds> <workers> <type>...
// The best goes into `answers` in lib/bots/habits.dart.
import 'dart:isolate';
import 'dart:math';

import 'package:rekrab/bots/bot.dart';
import 'package:rekrab/bots/habits.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/reg.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/engine/holdem.dart';

const _bb = 10;

final _ways = <String, Habit>{
  'like the solver': const Habit(),
  'bets more': const Habit(bet: .8),
  'bets much more': const Habit(bet: 1.6),
  'never bluffs': const Habit(bluff: -3),
  'value only': const Habit(bet: 1.2, bluff: -4),
  'bluffs more': const Habit(bluff: .8),
  'bluffs much more': const Habit(bluff: 1.6),
  'calls more': const Habit(call: .8),
  'calls less': const Habit(call: -.8),
  'folds to bets, bluffs': const Habit(call: -.8, bluff: 1),
  'calls, never bluffs': const Habit(call: .8, bluff: -3),
};

Future<void> main(List<String> args) async {
  final seconds = int.parse(args[0]), workers = int.parse(args[1]);
  for (final name in args.skip(2)) {
    final type = PlayerType.values.byName(name);
    final parts = await Future.wait([
      for (var i = 1; i <= workers; i++) Isolate.run(() => _run(type, seconds, i))
    ]);
    final hands = [for (final p in parts) ...p];
    final names = _ways.keys.toList();
    double mean(double Function(List<double>) of) =>
        hands.fold(0.0, (s, h) => s + of(h)) / hands.length;
    // ignore: avoid_print
    print('$name, ${hands.length} hands');
    for (var i = 0; i < names.length; i++) {
      final gain = mean((h) => h[i] - h[0]);
      final spread = mean((h) => pow(h[i] - h[0] - gain, 2).toDouble());
      // ignore: avoid_print
      print('  ${names[i].padRight(22)} ${mean((h) => h[i]).toStringAsFixed(2)} bb, '
          '${gain.toStringAsFixed(2)} ± ${(2 * sqrt(spread / hands.length)).toStringAsFixed(2)}');
    }
  }
}

/// Big blinds won from the flop on by every way, hand by hand.
List<List<double>> _run(PlayerType type, int seconds, int seed) {
  final random = Random(seed);
  final all = <List<double>>[];
  final clock = Stopwatch()..start();
  while (clock.elapsed.inSeconds < seconds) {
    final hero = random.nextInt(6);
    final types = [
      for (var s = 0; s < 6; s++) s == hero ? PlayerType.reg : type
    ];
    final deck = List.generate(52, (i) => i)..shuffle(random);
    HoldemHand start() => HoldemHand(
        stacks: List.filled(6, 100 * _bb),
        button: 0,
        smallBlind: _bb ~/ 2,
        bigBlind: _bb,
        deck: List.of(deck));
    final before = <PlayerAction>[];
    final h = start();
    while (!h.finished && h.street == Street.preflop) {
      final seat = h.toAct;
      if (seat == null) {
        h.advance();
        continue;
      }
      final a = decide(TableView.of(h, seat), types[seat], random);
      before.add(a);
      h.act(a);
    }
    final left = h.seats.where((s) => !s.folded).length;
    if (h.finished || left != 2 || h.seats[hero].folded) continue;
    final luck = random.nextInt(1 << 31);
    all.add([
      for (final way in _ways.values)
        () {
          final hand = start();
          before.forEach(hand.act);
          final dice = Random(luck);
          final from = hand.seats[hero].stack;
          while (!hand.finished) {
            final seat = hand.toAct;
            seat == null
                ? hand.advance()
                : hand.act(playByNet(TableView.of(hand, seat), dice, .25,
                    seat == hero ? way : habits[type]!));
          }
          return (hand.seats[hero].stack - from) / _bb;
        }()
    ]);
  }
  return all;
}
