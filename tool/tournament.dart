// Compares ways for a bot to decide after the flop. All play like a TAG before.
//
// dart run tool/tournament.dart alone <approach> <seconds> <workers>
//   One seat uses the approach, the other five are today's mixed types.
//   Whenever it picks something else than usual, both choices are played on
//   from there with the real cards.
// dart run tool/tournament.dart attack <type> <seconds> <workers>
//   All six play one type. How much could one of them gain by thinking, with
//   everyone's type known? The less, the harder that type is to exploit.
// dart run tool/tournament.dart together <seconds> <workers>
//   Six approaches at one table. Every deal is played six times, so each of
//   them gets every seat.
import 'dart:isolate';
import 'dart:math';

import 'package:rekrab/bots/bot.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/bots/thinker.dart';
import 'package:rekrab/engine/holdem.dart';

const _bb = 5;
const _replays = 24;
const _effort = .3;

class _Total {
  int hands = 0, thoughts = 0, changes = 0;
  double gain = 0, squares = 0;
  final times = <int>[];
}

typedef _Approach = PlayerAction Function(
    TableView view, List<PlayerType> types, Random random);

_Approach _think(int count, {double caution = 1, bool stranger = false}) =>
    (view, types, random) => think(view, PlayerType.tag,
        stranger ? List.filled(6, null) : types, random,
        count: count, caution: caution, effort: _effort);

final _approaches = <String, _Approach>{
  'today': (view, _, random) =>
      decide(view, PlayerType.tag, random, effort: _effort),
  'informed': (view, types, random) => decide(view, PlayerType.tag, random,
      effort: _effort, types: types),
  'think30': _think(30),
  'think100': _think(100),
  'think300': _think(300),
  'eager': _think(100, caution: 0),
  'stranger': _think(100, stranger: true),
};

const _finalists = [
  'today', 'informed', 'think30', 'think100', 'think300', 'eager', //
];

Future<void> main(List<String> args) => switch (args[0]) {
      'alone' => _alone(args[1], int.parse(args[2]), int.parse(args[3])),
      'attack' => _alone(args[1], int.parse(args[2]), int.parse(args[3]),
          attacked: PlayerType.values.byName(args[1])),
      _ => _together(int.parse(args[1]), int.parse(args[2])),
    };

Future<void> _alone(String name, int seconds, int workers,
    {PlayerType? attacked}) async {
  final parts = await Future.wait([
    for (var i = 0; i < workers; i++)
      Isolate.run(() => attacked == null
          ? _run(_approaches[name]!, seconds, i + 1)
          : _run(
              (view, types, random) => think(view, attacked, types, random,
                  count: 100, effort: _effort),
              seconds,
              i + 1,
              attacked: attacked))
  ]);
  final hands = parts.fold(0, (a, p) => a + p.hands);
  final (mean, error) = _summary(
      hands,
      parts.fold(0.0, (a, p) => a + p.gain),
      parts.fold(0.0, (a, p) => a + p.squares));
  final thoughts = parts.fold(0, (a, p) => a + p.thoughts);
  final changes = parts.fold(0, (a, p) => a + p.changes);
  final times = [for (final p in parts) ...p.times]..sort();
  // ignore: avoid_print
  print('${attacked == null ? 'alone' : 'attack'} $name: ${mean.toStringAsFixed(1)} ± ${error.toStringAsFixed(1)} '
      'bb/100 over $hands hands, changed $changes of $thoughts choices, '
      'median ${times[times.length ~/ 2]} ms, '
      '90% under ${times[times.length * 9 ~/ 10]} ms');
}

/// The average per 100 and how far off it may be, 19 times out of 20.
(double, double) _summary(int n, double sum, double squares) {
  final mean = sum / n;
  return (mean * 100, 196 * sqrt((squares / n - mean * mean) / n));
}

Future<void> _together(int seconds, int workers) async {
  final parts = await Future.wait([
    for (var i = 0; i < workers; i++)
      Isolate.run(() => _table(seconds, i + 1))
  ]);
  final deals = [for (final p in parts) ...p];
  for (var a = 0; a < 6; a++) {
    final (mean, error) = _summary(
        deals.length,
        deals.fold(0.0, (sum, d) => sum + d[a]),
        deals.fold(0.0, (sum, d) => sum + d[a] * d[a]));
    // ignore: avoid_print
    print('together ${_finalists[a]}: ${mean.toStringAsFixed(1)} '
        '± ${error.toStringAsFixed(1)} bb/100 over ${deals.length * 6} hands');
  }
}

/// Big blinds won per hand by each finalist, by deal.
List<List<double>> _table(int seconds, int seed) {
  final random = Random(seed);
  final clock = Stopwatch()..start();
  final deals = <List<double>>[];
  const types = [
    PlayerType.tag, PlayerType.tag, PlayerType.tag, //
    PlayerType.tag, PlayerType.tag, PlayerType.tag,
  ];
  while (clock.elapsed.inSeconds < seconds) {
    final deck = List.generate(52, (i) => i)..shuffle(random);
    final button = random.nextInt(6);
    final luck = random.nextInt(1 << 30);
    final won = List.filled(6, 0.0);
    for (var shift = 0; shift < 6; shift++) {
      final h = HoldemHand(
          stacks: List.filled(6, 100 * _bb),
          button: button,
          smallBlind: _bb ~/ 2,
          bigBlind: _bb,
          deck: List.of(deck));
      while (!h.finished) {
        final seat = h.toAct;
        if (seat == null) {
          h.advance();
          continue;
        }
        // The same dice in the same spot, whoever sits there.
        final dice = Random(luck + seat * 1000 + h.events.length);
        h.act(_approaches[_finalists[(seat + shift) % 6]]!(
            TableView.of(h, seat), types, dice));
      }
      for (var seat = 0; seat < 6; seat++) {
        won[(seat + shift) % 6] += h.seats[seat].net / _bb / 6;
      }
    }
    deals.add(won);
  }
  return deals;
}

_Total _run(_Approach approach, int seconds, int seed,
    {PlayerType? attacked}) {
  final random = Random(seed);
  final total = _Total();
  final clock = Stopwatch()..start();
  while (clock.elapsed.inSeconds < seconds) {
    final types = [
      attacked ?? PlayerType.tag,
      for (var i = 1; i < 6; i++)
        attacked ?? PlayerType.values[random.nextInt(4)]
    ];
    final h = HoldemHand(
        stacks: List.filled(6, 100 * _bb),
        button: total.hands % 6,
        smallBlind: _bb ~/ 2,
        bigBlind: _bb,
        random: random);
    var gain = 0.0;
    while (!h.finished && !h.seats[0].folded) {
      final seat = h.toAct;
      if (seat == null) {
        h.advance();
        continue;
      }
      final view = TableView.of(h, seat);
      final usual = decide(view, types[seat], random, effort: _effort);
      if (seat != 0 || h.street == Street.preflop) {
        h.act(usual);
        continue;
      }
      final watch = Stopwatch()..start();
      final choice = approach(view, types, random);
      total.times.add(watch.elapsedMilliseconds);
      total.thoughts++;
      if (choice.move != usual.move || choice.to != usual.to) {
        total.changes++;
        gain += _compare(h, view, choice, usual, types, random);
      }
      h.act(choice);
    }
    total
      ..hands += 1
      ..gain += gain
      ..squares += gain * gain;
  }
  return total;
}

/// Big blinds gained by [a] over [b] when everyone plays on as usual.
double _compare(HoldemHand h, TableView view, PlayerAction a, PlayerAction b,
    List<PlayerType> types, Random random) {
  final holes = {for (var i = 0; i < 6; i++) i: h.seats[i].hole};
  final dealt = {...h.board, for (final hole in holes.values) ...hole};
  final rest = [
    for (var c = 0; c < 52; c++)
      if (!dealt.contains(c)) c
  ];
  var sum = 0.0;
  for (var n = 0; n < _replays; n++) {
    rest.shuffle(random);
    final luck = random.nextInt(1 << 31);
    double play(PlayerAction first) {
      final dice = Random(luck);
      final hand = view.imagine(holes, List.of(rest))..act(first);
      while (!hand.finished && !hand.seats[0].folded) {
        final seat = hand.toAct;
        seat == null
            ? hand.advance()
            : hand.act(decide(TableView.of(hand, seat), types[seat], dice,
                effort: _effort));
      }
      return hand.seats[0].stack.toDouble();
    }

    sum += play(a) - play(b);
  }
  return sum / _replays / _bb;
}
