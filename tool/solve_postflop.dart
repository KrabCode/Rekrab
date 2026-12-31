// Solves flops with GTOpen, with the ranges the regular brings to them, and
// saves decisions from all over each tree for tool/value_data.dart. Start GTOpen
// first. It replaces the postflop spot that is open there.
//
// dart run tool/solve_postflop.dart <seed> <seconds>
//   Adds to coach/data/postflop_spots.jsonl, about 25 seconds per flop with a GPU.
// dart run tool/solve_postflop.dart <seed> <seconds> flops
//   Three players, to coach/data/three_spots.jsonl. A whole flop only fits on a
//   graphics card with some of everyone's hands and few sizes.
// dart run tool/solve_postflop.dart <seed> <seconds> shoves
//   Two players again, who can go all in at any time.
// dart run tool/solve_postflop.dart <seed> <seconds> rivers
// dart run tool/solve_postflop.dart <seed> <seconds> late_turns
//   Two players on the river or from the turn on, to coach/data/rivers.jsonl or
//   late_turns.jsonl, for raises over raises and boards with pairs. Whole flops
//   hardly ever get there. WALKS sets how many lines to follow through each.
// dart run tool/solve_postflop.dart <seed> <seconds> turns
// dart run tool/solve_postflop.dart <seed> <seconds> three_rivers
//   Three players from the turn or the river on, to coach/data/three_turns.jsonl or
//   three_rivers.jsonl, with all the hands the networks think they still have.
//   Turns take 6 seconds each.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:rekrab/bots/charts.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/ranges.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/bots/tracked_ranges.dart';
import 'package:rekrab/engine/cards.dart';
import 'package:rekrab/engine/holdem.dart';

const _bb = 100;

/// Opener, other player and re-raise size in chips, more often if more common.
const _pots = [
  (0, 2, 0), (0, 2, 0), (0, 2, 0), (5, 2, 0), (5, 2, 0), (4, 2, 0), //
  (3, 2, 0), (1, 2, 0), (1, 2, 0), (0, 2, 950), (0, 1, 950), (5, 0, 750), //
  (5, 2, 950), (1, 2, 900),
];

/// In big blinds, more often if more common.
const _stacks = [100, 100, 100, 100, 100, 100, 40, 60, 150, 200];

/// Bets and raises in % of the pot, mixed so that every size gets seen.
const _flops = ['33,67', '33,67', '33,67,120', '25,75', '50,100'];
const _turns = ['67', '33,67', '67,130', '50,100'];
const _rivers = ['75', '33,75', '75,150', '50,100'];
const _raises = ['80', '80', '50', '120', '60,130'];

final _client = HttpClient();

/// Opener and both callers.
const _threes = [
  (0, 1, 2), (0, 1, 2), (5, 0, 2), (5, 0, 2), (5, 0, 2), (4, 0, 2), //
  (3, 0, 2), (4, 5, 2), (5, 1, 2), (3, 1, 2),
];

const _biggest = 4e8;

/// GTOpen has its own calls for three players.
String _api = '';

Future<void> main(List<String> args) async {
  final random = Random(int.parse(args[0]));
  final seconds = int.parse(args[1]);
  if (args.elementAtOrNull(2) == 'turns' ||
      args.elementAtOrNull(2) == 'three_rivers') {
    await _solveTurns(args[0], seconds, random, args[2] == 'three_rivers');
    return;
  }
  if (args.elementAtOrNull(2) == 'rivers' ||
      args.elementAtOrNull(2) == 'late_turns') {
    await _solveLate(args[0], seconds, random, args[2] == 'rivers');
    return;
  }
  if (args.elementAtOrNull(2) == 'flops') {
    await _solveFlops(args[0], seconds, random);
    return;
  }
  final out = File('coach/data/postflop_spots.jsonl');
  final clock = Stopwatch()..start();
  for (var n = 0; clock.elapsed.inSeconds < seconds; n++) {
    final pot = _pots[random.nextInt(_pots.length)];
    final deck = [for (var c = 0; c < 52; c++) c]..shuffle(random);
    final board = deck.take(3).toList();
    final stack = _stacks[random.nextInt(_stacks.length)];
    final hand = preflop(pot, board, stack);
    final players = [...hand.liveSeats]
      ..sort((a, b) => (a + 5) % 6 - (b + 5) % 6);
    final view = TableView.of(hand, players[0]);
    final types = List<PlayerType?>.filled(6, PlayerType.reg);
    String range(int seat) {
      final w = readOpponent(view, seat, types: types).weights!;
      return [
        for (var i = 0; i < 169; i++)
          if (w[i] > .01) '${nameOfClass(i)}:${w[i].toStringAsFixed(3)}'
      ].join(',');
    }

    String one(List<String> of) => of[random.nextInt(of.length)];
    final shoves = args.elementAtOrNull(2) == 'shoves';
    final raise = shoves ? one(const ['80,a', 'a', '60,a']) : one(_raises);
    final flopBets =
        shoves ? one(const ['33,a', '67,a', '33,100,a', '50,200,a']) : one(_flops);
    final turnBets =
        shoves ? const ['67,a', '33,a', '50,150,a', '100,a'] : _turns;
    final riverBets =
        shoves ? const ['75,a', '33,a', '50,200,a', '150,a'] : _rivers;
    Map<String, String> sizes(String bet, String raise) =>
        {'bet': bet, 'raise': raise, 'donk': bet};
    final ranges = [range(players[0]), range(players[1])];
    Future<bool> build(double most, List<Map<String, String>> menu) async {
      try {
        await _ask('spot', {
          'board': board.map(_text).join(),
          'range_oop': ranges[0],
          'range_ip': ranges[1],
          'starting_pot': hand.pot / _bb,
          'effective_stack': hand.seats[players[0]].stack / _bb,
          'oop': menu,
          'ip': menu,
          'allin_threshold': 60,
          'max_raises': 3,
        });
      } on HttpException {
        return false;
      }
      final tree = (await _ask('status'))['tree'] as Map<String, dynamic>;
      return (tree['vram_mb'] as num) <= most * (tree['gpu_cap_mb'] as num);
    }

    // What does not fit on the graphics card at once takes much longer, so then
    // there are fewer sizes to pick from.
    final few = raise.split(',').first;
    if (!await build(1, [
          sizes(flopBets, raise),
          sizes(raise == few || shoves ? one(turnBets) : '67', raise),
          sizes(raise == few || shoves ? one(riverBets) : '75', raise),
        ]) &&
        !await build(3, [
          sizes(flopBets, few),
          sizes(one(shoves ? const ['67,a'] : const ['67', '50', '100']), few),
          sizes(one(shoves ? const ['75,a'] : const ['75', '50', '120']), few),
        ])) {
      stdout.writeln('$pot $stack bb skipped, too big');
      continue;
    }
    await _ask('solve', {'max_iterations': 300, 'target_exploit_pct': .5});
    Map<String, dynamic> status;
    do {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      status = await _ask('status');
    } while (status['state'] == 'running');
    final rows = <String>[];
    // Looking up a flop or a turn takes GTOpen about a second.
    final seen = <String, Map<String, dynamic>>{};
    for (var walk = 0; walk < 24; walk++) {
      await _walk('${args[0]}-$n', [pot.$1, pot.$2, pot.$3], stack, walk < 12,
          random, rows, seen);
    }
    out.writeAsStringSync(rows.join(), mode: FileMode.append);
    stdout.writeln('$pot $stack bb ${board.map(_text).join()} off by '
        '${(status['exploit_pct'] as num).toStringAsFixed(2)}% of the pot, '
        '${rows.length} decisions, ${clock.elapsed.inSeconds} s');
  }
  _client.close();
}

/// Every board comes from another hand, with what the networks think both still
/// have.
Future<void> _solveLate(
    String seed, int seconds, Random random, bool river) async {
  final out = File('coach/data/${river ? 'rivers' : 'late_turns'}.jsonl');
  final walks = int.parse(Platform.environment['WALKS'] ?? '12');
  final clock = Stopwatch()..start();
  String one(List<String> of) => of[random.nextInt(of.length)];
  var n = 0;
  while (clock.elapsed.inSeconds < seconds) {
    final pot = _pots[random.nextInt(_pots.length)];
    final deck = [for (var c = 0; c < 52; c++) c]..shuffle(random);
    final board = deck.take(river ? 5 : 4).toList();
    final ranks = {for (final c in board) rankOf(c)}.length;
    // Boards with pairs are half of them, and with two pairs or trips a quarter.
    final wanted = board.length - const [0, 0, 1, 2][n % 4];
    if (ranks != wanted) continue;
    final stack = _stacks[random.nextInt(_stacks.length)];
    final hand = preflop(pot, board, stack);
    final line = <Object>[];
    while (!hand.finished && hand.board.length < board.length) {
      if (hand.toAct == null) {
        hand.advance();
        line.add(_text(hand.board.last));
        continue;
      }
      final view = TableView.of(hand, hand.toAct!);
      final facing = view.toCall > 0;
      if (view.canRaise && random.nextInt(facing ? 8 : 3) == 0) {
        final to = view.potRaiseTo(const [.33, .5, .67, 1.0][random.nextInt(4)]);
        line.add([facing ? 'raise' : 'bet', to]);
        hand.act(PlayerAction.raise(to));
      } else {
        line.add([facing ? 'call' : 'check', view.toCall]);
        hand.act(const PlayerAction.call());
      }
    }
    if (hand.finished || hand.toAct == null) continue;
    final players = [...hand.liveSeats]
      ..sort((a, b) => (a + 5) % 6 - (b + 5) % 6);
    final known = trackRanges(TableView.of(hand, players.first));
    final ranges = [for (final seat in players) _combosIn(known[seat]!)];
    Map<String, String> menu() {
      final bet = one(
          const ['33,75', '75', '50,150', '75,a', '33,100,a', '50,200']);
      return {
        'bet': bet,
        'raise': one(
            const ['50,100', '80', '60,a', '100,a', '40,150', '50,100,a']),
        'donk': bet,
      };
    }

    final menus = [menu(), menu(), menu()];
    try {
      await _ask('spot', {
        'board': board.map(_text).join(),
        'range_oop': ranges[0],
        'range_ip': ranges[1],
        'starting_pot': hand.pot / _bb,
        'effective_stack': hand.seats[players[0]].stack / _bb,
        'oop': menus,
        'ip': menus,
        'allin_threshold': 60,
        'max_raises': river ? 4 : 3,
      });
      await _ask('solve', {'max_iterations': 400, 'target_exploit_pct': .3});
      Map<String, dynamic> status;
      do {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        status = await _ask('status');
      } while (status['state'] == 'running');
      final rows = <String>[];
      final seen = <String, Map<String, dynamic>>{};
      for (var walk = 0; walk < walks; walk++) {
        await _walk('$seed-$n', [pot.$1, pot.$2, pot.$3], stack, walk % 4 == 0,
            random, rows, seen,
            before: line);
      }
      n++;
      out.writeAsStringSync(rows.join(), mode: FileMode.append);
      stdout.writeln('$pot $stack bb ${board.map(_text).join()} off by '
          '${(status['exploit_pct'] as num?)?.toStringAsFixed(2)}%, '
          '${rows.length} decisions, ${clock.elapsed.inMilliseconds} ms');
    } on HttpException catch (e) {
      n++;
      stdout.writeln('$pot $stack bb skipped: $e');
    }
  }
  _client.close();
}

/// The hands in [range] as GTOpen reads them.
String _combosIn(List<double> range) {
  final most = range.reduce(max);
  return [
    for (var i = 0; i < range.length; i++)
      if (range[i] > most * .003)
        '${_text(combos[i].$1)}${_text(combos[i].$2)}:'
            '${(range[i] / most).toStringAsFixed(4)}'
  ].join(',');
}

/// Every board comes from another hand, with what the networks think everyone
/// still has.
Future<void> _solveTurns(
    String seed, int seconds, Random random, bool river) async {
  _api = 'mw/';
  final out = File('coach/data/${river ? 'three_rivers' : 'three_turns'}.jsonl');
  final walks = int.parse(Platform.environment['WALKS'] ?? '14');
  final clock = Stopwatch()..start();
  String one(List<String> of) => of[random.nextInt(of.length)];
  for (var n = 0; clock.elapsed.inSeconds < seconds;) {
    final (opener, first, second) = _threes[random.nextInt(_threes.length)];
    final deck = [for (var c = 0; c < 52; c++) c]..shuffle(random);
    final board = deck.take(river ? 5 : 4).toList();
    // Pairs on the board are half of the rivers.
    if (river && ({for (final c in board) rankOf(c)}.length < 5) != n.isOdd) {
      continue;
    }
    final stack = _stacks[random.nextInt(_stacks.length)];
    final hand = preflop(
        (opener, first, 0), board, stack, second);
    final players = [...hand.liveSeats]
      ..sort((a, b) => (a + 5) % 6 - (b + 5) % 6);
    // Half of the streets are checked, and in the others somebody bets.
    var better = random.nextInt(6);
    var bet = const [.33, .5, .67, 1.0][random.nextInt(4)];
    final line = <Object>[];
    while (!hand.finished && hand.board.length < board.length) {
      if (hand.toAct == null) {
        hand.advance();
        line.add(_text(hand.board.last));
        better = random.nextInt(6);
        bet = const [.33, .5, .67, 1.0][random.nextInt(4)];
        continue;
      }
      final seat = hand.toAct!;
      final view = TableView.of(hand, seat);
      if (seat == players.elementAtOrNull(better) && view.toCall == 0) {
        final to = view.potRaiseTo(bet);
        line.add(['bet', to]);
        hand.act(PlayerAction.raise(to));
      } else {
        line.add([view.toCall > 0 ? 'call' : 'check', view.toCall]);
        hand.act(const PlayerAction.call());
      }
    }
    if (hand.finished || hand.toAct == null) continue;
    final view = TableView.of(hand, players.first);
    final known = trackRanges(view);
    final ranges = [
      for (final seat in players)
        () {
          final range = known[seat]!;
          final most = range.reduce(max);
          return [
            for (var i = 0; i < range.length; i++)
              if (range[i] > most * .01)
                '${_text(combos[i].$1)}${_text(combos[i].$2)}:'
                    '${(range[i] / most).toStringAsFixed(4)}'
          ].join(',');
        }()
    ];
    Map<String, String> sizes(List<String> bets) => {
          'bet': one(bets),
          'raise': one(river
              ? const ['50,100', '80', '60,a', '100,a', '50,a']
              : const ['80', '60,a', '100,a', 'a', '80']),
        };
    try {
      await _ask('spot', {
        'board': board.map(_text).join(),
        'ranges': ranges,
        'starting_pot': hand.pot / _bb,
        'stacks': [for (final p in players) hand.seats[p].stack / _bb],
        'sizes': [
          {'bet': '67', 'raise': '80'},
          sizes(const ['33,75', '67', '50,130', '67,a', '100,a', '75,200']),
          sizes(const ['33,75', '75', '50,150', '75,a', '100,a', '75,250']),
        ],
        'allin_threshold': 60,
        'max_raises': river ? 3 : 2,
      });
      await _ask('solve', {'max_iterations': river ? 300 : 120, 'target_exploit_pct': 1});
      Map<String, dynamic> status;
      do {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        status = await _ask('status');
      } while (status['state'] == 'running');
      if (status['state'] == 'error') throw HttpException('${status['error']}');
      final solved = clock.elapsed.inSeconds;
      final rows = <String>[];
      final seen = <String, Map<String, dynamic>>{};
      for (var walk = 0; walk < walks; walk++) {
        await _walk('$seed-$n', [opener, first, 0, second], stack, walk.isEven,
            random, rows, seen,
            before: line);
      }
      n++;
      out.writeAsStringSync(rows.join(), mode: FileMode.append);
      stdout.writeln('$opener $first $second $stack bb '
          '${board.map(_text).join()} $line off by '
          '${(status['exploit_pct'] as num).toStringAsFixed(2)}% after '
          '${status['iteration']}, ${ranges.map((r) => r.split(',').length)} '
          'hands, ${rows.length} decisions, solved $solved, '
          'done ${clock.elapsed.inSeconds} s');
    } on HttpException catch (e) {
      stdout.writeln('$opener $first $second $stack bb skipped: $e');
    }
  }
  _client.close();
}

/// Solved with some of everyone's hands and one size, or it would not fit.
Future<void> _solveFlops(String seed, int seconds, Random random) async {
  _api = 'mw/';
  final out = File('coach/data/three_spots.jsonl');
  final clock = Stopwatch()..start();
  String one(List<String> of) => of[random.nextInt(of.length)];
  final types = List<PlayerType?>.filled(6, PlayerType.reg);
  for (var n = 0; clock.elapsed.inSeconds < seconds; n++) {
    final (opener, first, second) = _threes[random.nextInt(_threes.length)];
    final deck = [for (var c = 0; c < 52; c++) c]..shuffle(random);
    final board = deck.take(3).toList();
    final stack = const [100, 100, 100, 100, 60, 40, 150][random.nextInt(7)];
    final hand = preflop((opener, first, 0), board, stack, second);
    final players = [...hand.liveSeats]
      ..sort((a, b) => (a + 5) % 6 - (b + 5) % 6);
    final view = TableView.of(hand, players[0]);
    final ranges = [
      for (final seat in players)
        () {
          final w = readOpponent(view, seat, types: types).weights!;
          final hands = [
            for (var i = 0; i < 169; i++)
              if (w[i] > .02)
                for (final h in handsOfClass[i])
                  if (!h.any(board.contains)) (h, w[i])
          ]..shuffle(random);
          return hands
              .take(100)
              .map((h) => '${h.$1.map(_text).join()}:${h.$2.toStringAsFixed(3)}')
              .join(',');
        }()
    ];
    final flop = '$seed-$n', pot = [opener, first, 0, second];
    Future<String> solve(List<int> cards, List<String> ranges, num size,
        List<num> stacks, List<Map<String, String>> sizes, double off) async {
      Future<num> build(int most) async => (await _ask('spot', {
        'board': cards.map(_text).join(),
        'ranges': [for (final r in ranges) r.split(',').take(most).join(',')],
        'starting_pot': size,
        'stacks': stacks,
        'sizes': sizes,
        'allin_threshold': 60,
        'max_raises': 2,
      }))['entries'] as num;
      // GTOpen only works out best answers in trees up to this size.
      final most = cards.length == 3 ? 100 : 1326;
      final entries = await build(most);
      if (cards.length == 3 && entries > _biggest) {
        await build((most * _biggest / entries * .97).floor());
      }
      await _ask('solve', {'max_iterations': 200, 'target_exploit_pct': off});
      Map<String, dynamic> status;
      do {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        status = await _ask('status');
      } while (status['state'] == 'running');
      if (status['state'] == 'error') throw StateError('${status['error']}');
      return (status['exploit_pct'] as num).toStringAsFixed(2);
    }

    try {
      final stacks = [for (final p in players) hand.seats[p].stack / _bb];
      Map<String, String> sizes(String bet) => {'bet': bet, 'raise': '80'};
      final off = await solve(board, ranges, hand.pot / _bb, stacks,
          [sizes(one(const ['33', '50', '67', '100'])), {'bet': '67', 'raise': ''}, {'bet': '75', 'raise': ''}], 1.5);
      final rows = <String>[];
      final seen = <String, Map<String, dynamic>>{};
      final solved = clock.elapsed.inSeconds;
      for (var walk = 0; walk < 12; walk++) {
        await _walk(flop, pot, stack, walk < 7, random, rows, seen);
      }
      final walked = clock.elapsed.inSeconds;
      out.writeAsStringSync(rows.join(), mode: FileMode.append);
      stdout.writeln('$pot $stack bb ${board.map(_text).join()} off by $off%, '
          '${rows.length} decisions, solved $solved, '
          'walked $walked, done ${clock.elapsed.inSeconds} s');
    } on Exception catch (e) {
      stdout.writeln('$pot $stack bb skipped: $e');
    }
  }
  _client.close();
}

/// Plays the hand to the flop, with the button in seat 0.
HoldemHand preflop((int, int, int) pot, List<int> board,
    [int stack = 100, int? third]) {
  final (opener, other, again) = pot;
  final rest = [
    for (var c = 0; c < 52; c++)
      if (!board.contains(c)) c
  ];
  final hand = HoldemHand(
      stacks: List.filled(6, stack * _bb),
      button: 0,
      smallBlind: _bb ~/ 2,
      bigBlind: _bb,
      deck: [...rest.take(12), ...board, ...rest.skip(12)]);
  while (hand.street == Street.preflop && hand.toAct != null) {
    final seat = hand.toAct!;
    hand.act(seat == opener && hand.currentBet == _bb
        ? PlayerAction.raise(opener == 1 ? 300 : 250)
        : seat == other && again > 0 && hand.currentBet < again
            ? PlayerAction.raise(again)
            : seat == opener || seat == other || seat == third
                ? const PlayerAction.call()
                : const PlayerAction.fold());
  }
  hand.advance();
  return hand;
}

/// The table as it was at a saved decision.
TableView replay(Map<String, dynamic> row) {
  final board = [for (final c in row['board'] as List) parseCard(c as String)];
  final cards = row['hole'] as String;
  final hole = [
    parseCard(cards.substring(0, 2)),
    parseCard(cards.substring(2)),
  ];
  final pot = (row['pot'] as List).cast<int>();
  final hand = preflop((pot[0], pot[1], pot[2]), board,
      row['stack'] as int? ?? 100, pot.length > 3 ? pot[3] : null);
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

/// One decision, with what each move is worth when the player carries on in the
/// best way. The solver's own values are far too low for moves it never makes,
/// since it has not learned to carry on from there.
Future<Map<String, dynamic>> _look(List<Object> path) async {
  final node = await _ask('node', {'path': path});
  if (node['node_type'] != 'action') return node;
  final player = node['player'] as int;
  final best = await _ask('exploit', {'path': path, 'exploiter': player});
  final values = {
    for (final h in best['hands'] as List) (h as Map)['combo']: h['evs']
  };
  for (final h in ((node['players'] as List)[player] as Map)['hands'] as List) {
    (h as Map)['evs'] = values[h['combo']];
  }
  return node;
}

/// Follows one line, by the solver's own play or, to see more of the rare
/// ones, half at random. [before] is what led to a tree that starts on the turn.
Future<void> _walk(String flop, List<int> pot, int stack, bool real, Random random,
    List<String> rows, Map<String, Map<String, dynamic>> seen,
    {List<Object> before = const []}) async {
  final path = <Map<String, Object>>[];
  final line = <Object>[...before];
  while (true) {
    final node = seen['$path'] ??= await _look(path);
    if (node['node_type'] == 'chance') {
      final cards = node['available_cards'] as List;
      final card = cards[line.any((x) => x is String)
          ? random.nextInt(cards.length)
          : random.nextInt(3) * 16] as String;
      path.add({'type': 'card', 'card': card});
      line.add(card);
      continue;
    }
    if (node['node_type'] != 'action') return;
    final player = node['player'] as int;
    final actions = node['actions'] as List;
    final hands = ((node['players'] as List)[player] as Map)['hands'] as List;
    final weights = [
      for (final h in hands) (h['reach'] as num) * (h['valid'] as num)
    ];
    final total = weights.fold(0.0, (a, b) => a + b);
    if (total <= 0) return;
    Map<String, dynamic> pick() {
      var at = random.nextDouble() * total;
      for (var i = 0; i < hands.length; i++) {
        if ((at -= weights[i]) <= 0) return hands[i] as Map<String, dynamic>;
      }
      return hands.last as Map<String, dynamic>;
    }

    final menu = [
      for (final a in actions) [a['kind'], ((a['amount'] as num) * _bb).round()]
    ];
    for (var i = 0; i < 20; i++) {
      final h = pick();
      if (h['evs'] == null) continue;
      rows.add('${jsonEncode({
            'flop': flop,
            'pot': pot,
            'stack': stack,
            'board': node['board'],
            'line': line,
            'player': player,
            'hole': h['combo'],
            'menu': menu,
            'plays': _short(h['strategy'] as List),
            'evs': _short(h['evs'] as List),
            'size': node['pot'],
            'real': real,
          })}\n');
    }
    var next = random.nextInt(actions.length);
    if (real || random.nextBool()) {
      var at = random.nextDouble();
      final plays = pick()['strategy'] as List;
      next = plays.length - 1;
      for (var i = 0; i < plays.length; i++) {
        if ((at -= plays[i] as num) <= 0) {
          next = i;
          break;
        }
      }
    }
    path.add({'type': 'action', 'index': next});
    line.add(menu[next]);
  }
}

List<Object?> _short(List<dynamic> values) => [
      for (final v in values)
        v == null ? null : double.parse((v as num).toStringAsFixed(4))
    ];

String _text(int card) =>
    '${rankChars[rankOf(card)]}${suitChars[suitOf(card)]}';

Future<Map<String, dynamic>> _ask(String what, [Object? body]) async {
  final url = Uri.parse('http://127.0.0.1:3737/api/$_api$what');
  final request =
      body == null ? await _client.getUrl(url) : await _client.postUrl(url);
  // GTOpen closes idle connections.
  request.persistentConnection = false;
  if (body != null) {
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode(body));
  }
  final response = await request.close();
  final text = await utf8.decodeStream(response);
  if (response.statusCode != 200) throw HttpException('$what: $text');
  return jsonDecode(text) as Map<String, dynamic>;
}
