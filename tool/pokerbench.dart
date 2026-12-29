// Compares the coach and the regular with a solver, on heads-up spots after
// the flop from PokerBench, which has the solver's favourite move for each.
// https://huggingface.co/datasets/RZ412/PokerBench, Apache 2.0. Its spots are
// picked so that fold, check, call and bet or raise each make up a quarter, so
// read the rows one by one and not as a total.
//
// dart run tool/pokerbench.dart <coach|reg> <seconds> <workers> <seed> <csv>
//   Results are added to build/pokerbench.jsonl.
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:rekrab/bots/bot.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/river.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/engine/cards.dart';
import 'package:rekrab/engine/holdem.dart';

const _bb = 20;
const _seats = ['BTN', 'SB', 'BB', 'UTG', 'HJ', 'CO'];
final _types = List<PlayerType?>.filled(6, PlayerType.reg);

Future<void> main(List<String> args) async {
  final mode = args[0];
  final seconds = int.parse(args[1]), workers = int.parse(args[2]);
  final seed = int.parse(args[3]);
  final lines = File(args[4]).readAsLinesSync().skip(1).toList()
    ..shuffle(Random(seed));
  final parts = await Future.wait([
    for (var w = 0; w < workers; w++)
      _start(mode, seconds, seed + w,
          [for (var i = w; i < lines.length; i += workers) lines[i]])
  ]);
  final rows = [for (final p in parts) ...p.$1];
  final skipped = parts.fold(0, (sum, p) => sum + p.$2);
  File('build/pokerbench.jsonl').writeAsStringSync(
      [for (final r in rows) '${jsonEncode({'mode': mode, 'seed': seed, ...r})}\n']
          .join(),
      mode: FileMode.append);
  _print('${rows.length} spots, $skipped could not be replayed');
  mode == 'coach' ? _coachTable(rows) : _regTable(rows);
}

Future<(List<Map<String, Object>>, int)> _start(
        String mode, int seconds, int seed, List<String> lines) =>
    Isolate.run(() => _work(mode, seconds, seed, lines));

(List<Map<String, Object>>, int) _work(
    String mode, int seconds, int seed, List<String> lines) {
  final random = Random(seed);
  final rows = <Map<String, Object>>[];
  var skipped = 0;
  final clock = Stopwatch()..start();
  for (final line in lines) {
    if (clock.elapsed.inSeconds >= seconds) break;
    final spot = _replay(line);
    if (spot == null) {
      skipped++;
      continue;
    }
    final (view, solver) = spot;
    rows.add({
      'line': line,
      'street': view.street.name,
      'solver': _name(view, solver.move),
      ...mode == 'coach'
          ? _coach(view, solver, random)
          : _reg(view, random),
    });
  }
  return (rows, skipped);
}

/// What the coach would say about the solver's own move.
Map<String, Object> _coach(TableView view, PlayerAction solver, Random random) {
  final options = optionsFor(view, solver);
  final solved =
      canSolveRiver(view, _types) ? solveRiver(view, options) : null;
  final rollouts = solved != null
      ? [for (final v in solved.values) [v]]
      : playOut(view, options, _types, random.nextInt(1 << 31), fullRollouts);
  final values = [
    for (final r in rollouts) r.reduce((a, b) => a + b) / r.length
  ];
  final best = values.indexOf(values.reduce(max));
  final d = judge(view, solver, options, rollouts, _types, random,
      knownEquity: solved?.equity);
  return {
    'grade': d.grade.name,
    'best': _name(view, options[best].move),
    'cost': d.cost / (view.pot + view.toCall),
  };
}

/// How often the regular makes each move.
Map<String, Object> _reg(TableView view, Random random) {
  const times = 20;
  final moves = <String, double>{};
  for (var i = 0; i < times; i++) {
    final move = _name(view, decide(view, PlayerType.reg, random).move);
    moves[move] = (moves[move] ?? 0) + 1 / times;
  }
  return {'moves': moves};
}

String _name(TableView view, Move move) => switch (move) {
      Move.fold => 'fold',
      Move.call => view.toCall > 0 ? 'call' : 'check',
      Move.raise => view.toCall > 0 ? 'raise' : 'bet',
    };

/// Plays the line up to the decision. Bets are rounded to big blinds in the
/// data, so they are moved to the nearest legal size.
(TableView, PlayerAction)? _replay(String line) {
  // The list of moves is quoted and has commas of its own.
  final quoted = line.split('"');
  final before = (quoted.length == 3 ? quoted[0] : line).split(',');
  if (quoted.length != 3) return null;
  final after = quoted[2].split(',');
  final preflop = before[1].split('/');
  final flop = before[2];
  final actions = before[6].split('/').where((a) => a.isNotEmpty).toList();
  final hole = [
    parseCard(after[3].substring(0, 2)),
    parseCard(after[3].substring(2, 4)),
  ];
  final board = [
    for (var i = 0; i < 6; i += 2) parseCard(flop.substring(i, i + 2)),
    for (final c in [before[3], before[4]])
      if (c.length == 2) parseCard(c),
  ];
  final players = {preflop[0], preflop[2]}.map(_seats.indexOf).toList()
    ..sort((a, b) => (a + 5) % 6 - (b + 5) % 6);
  final hero = players[after[2] == 'OOP' ? 0 : 1];

  final rest = [
    for (var c = 0; c < 52; c++)
      if (!hole.contains(c) && !board.contains(c)) c
  ];
  final deck = [
    for (var i = 0; i < 6; i++)
      ...(1 + i) % 6 == hero ? hole : [rest.removeLast(), rest.removeLast()],
    ...board,
  ];
  final hand = HoldemHand(
      stacks: List.filled(6, 100 * _bb),
      button: 0,
      smallBlind: _bb ~/ 2,
      bigBlind: _bb,
      deck: deck);

  bool play(int seat, String move, double to) {
    if (hand.toAct != seat) return false;
    switch (move) {
      case 'fold':
        hand.act(const PlayerAction.fold());
      case 'call' || 'check':
        if ((hand.toCall(seat) > 0) != (move == 'call')) return false;
        hand.act(const PlayerAction.call());
      default:
        if (!hand.canRaise(seat)) return false;
        hand.act(PlayerAction.raise(_size(hand, seat, to)));
    }
    return true;
  }

  for (var i = 0; i < preflop.length; i += 2) {
    final seat = _seats.indexOf(preflop[i]);
    while (hand.toAct != seat) {
      if (hand.toAct == null || players.contains(hand.toAct)) return null;
      hand.act(const PlayerAction.fold());
    }
    final move = preflop[i + 1];
    final call = move == 'call';
    if (!play(seat, call ? 'call' : 'raise',
        call ? 0 : double.parse(move.replaceAll('bb', '')))) {
      return null;
    }
  }
  while (hand.toAct != null) {
    if (players.contains(hand.toAct)) return null;
    hand.act(const PlayerAction.fold());
  }
  hand.advance();
  for (var i = 0; i < actions.length; i++) {
    if (actions[i] == 'dealcards') {
      if (hand.toAct != null || hand.finished) return null;
      hand.advance();
      i++;
      continue;
    }
    final parts = actions[i].split('_');
    if (!play(players[parts[0] == 'OOP' ? 0 : 1], parts[1].toLowerCase(),
        parts.length > 2 ? double.parse(parts[2]) : 0)) {
      return null;
    }
  }
  if (hand.toAct != hero) return null;
  final answer = after[4].trim().split(' ');
  final view = TableView.of(hand, hero);
  return switch (answer[0]) {
    'Fold' when view.toCall > 0 => (view, const PlayerAction.fold()),
    'Call' when view.toCall > 0 => (view, const PlayerAction.call()),
    'Check' when view.toCall == 0 => (view, const PlayerAction.call()),
    'Bet' || 'Raise' when view.canRaise => (
        view,
        PlayerAction.raise(_size(hand, hero, double.parse(answer[1])))
      ),
    _ => null,
  };
}

int _size(HoldemHand hand, int seat, double blinds) {
  final most = hand.maxRaiseTo(seat);
  final to = (blinds * _bb).round();
  return to > most * .95 ? most : to.clamp(hand.minRaiseTo(seat), most);
}

const _moves = ['fold', 'call', 'raise', 'check', 'bet'];

void _coachTable(List<Map<String, Object>> rows) {
  _print('How the coach grades the solver\'s move, and what it prefers:');
  for (final (name, some) in _groups(rows)) {
    String share(bool Function(Map<String, Object>) test) =>
        '${(100 * some.where(test).length / some.length).round()}%'.padLeft(4);
    _print('${name.padRight(14)}${'${some.length}'.padLeft(5)}  '
        '${[for (final g in Grade.values) '${g.name}${share((r) => r['grade'] == g.name)}'].join('  ')}'
        '   best: ${[for (final m in _moves) if (some.any((r) => r['best'] == m)) '$m${share((r) => r['best'] == m)}'].join('  ')}');
  }
}

void _regTable(List<Map<String, Object>> rows) {
  _print('What the regular does where the solver prefers one move:');
  for (final (name, some) in _groups(rows)) {
    _print('${name.padRight(14)}${'${some.length}'.padLeft(5)}  ${[
      for (final m in _moves)
        if (some.any((r) => (r['moves'] as Map).containsKey(m)))
          '$m${'${(100 * some.fold(0.0, (sum, r) => sum + ((r['moves'] as Map)[m] as double? ?? 0)) / some.length).round()}%'.padLeft(4)}'
    ].join('  ')}');
  }
}

Iterable<(String, List<Map<String, Object>>)> _groups(
    List<Map<String, Object>> rows) sync* {
  for (final street in ['flop', 'turn', 'river']) {
    for (final move in _moves) {
      final some = rows
          .where((r) => r['street'] == street && r['solver'] == move)
          .toList();
      if (some.isNotEmpty) yield ('$street $move', some);
    }
  }
}

// ignore: avoid_print
void _print(String text) => print(text);
