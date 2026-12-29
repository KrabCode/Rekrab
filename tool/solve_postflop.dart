// Solves flops with GTOpen, with the ranges the regular brings to them, and
// saves decisions from all over each tree for tool/tune_reg.dart. Start GTOpen
// first. It replaces the postflop spot that is open there.
//
// dart run tool/solve_postflop.dart <seed> <seconds>
//   Adds to build/postflop_spots.jsonl, about 25 seconds per flop with a GPU.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:rekrab/bots/charts.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/engine/cards.dart';
import 'package:rekrab/engine/holdem.dart';

const _bb = 100;

/// Opener, other player and re-raise size in chips, more often if more common.
const _pots = [
  (0, 2, 0), (0, 2, 0), (0, 2, 0), (5, 2, 0), (5, 2, 0), (4, 2, 0), //
  (3, 2, 0), (1, 2, 0), (1, 2, 0), (0, 2, 950), (0, 1, 950), (5, 0, 750), //
  (5, 2, 950), (1, 2, 900),
];

/// The bets the regular makes on each street, with one more for it to face.
const _menus = [
  ('33,67,120', '67', '75'), ('33,67', '33,67', '75'), //
  ('33,67', '67,130', '75'), ('33,67', '67', '33,75'),
  ('33,67', '67', '75,150'),
];

final _client = HttpClient();

Future<void> main(List<String> args) async {
  final random = Random(int.parse(args[0]));
  final seconds = int.parse(args[1]);
  final out = File('build/postflop_spots.jsonl');
  final clock = Stopwatch()..start();
  for (var n = 0; clock.elapsed.inSeconds < seconds; n++) {
    final pot = _pots[random.nextInt(_pots.length)];
    final deck = [for (var c = 0; c < 52; c++) c]..shuffle(random);
    final board = deck.take(3).toList();
    final hand = preflop(pot, board);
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

    Map<String, String> sizes(String bet) =>
        {'bet': bet, 'raise': '80', 'donk': bet};
    final (flop, turn, river) = _menus[random.nextInt(_menus.length)];
    final menu = [sizes(flop), sizes(turn), sizes(river)];
    await _ask('spot', {
      'board': board.map(_text).join(),
      'range_oop': range(players[0]),
      'range_ip': range(players[1]),
      'starting_pot': hand.pot / _bb,
      'effective_stack': hand.seats[players[0]].stack / _bb,
      'oop': menu,
      'ip': menu,
      'allin_threshold': 60,
      'max_raises': 3,
    });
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
      await _walk('${args[0]}-$n', pot, walk < 12, random, rows, seen);
    }
    out.writeAsStringSync(rows.join(), mode: FileMode.append);
    stdout.writeln('$pot ${board.map(_text).join()} off by '
        '${(status['exploit_pct'] as num).toStringAsFixed(2)}% of the pot, '
        '${rows.length} decisions, ${clock.elapsed.inSeconds} s');
  }
  _client.close();
}

/// Plays the hand to the flop, with the button in seat 0.
HoldemHand preflop((int, int, int) pot, List<int> board) {
  final (opener, other, again) = pot;
  final rest = [
    for (var c = 0; c < 52; c++)
      if (!board.contains(c)) c
  ];
  final hand = HoldemHand(
      stacks: List.filled(6, 100 * _bb),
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
            : seat == opener || seat == other
                ? const PlayerAction.call()
                : const PlayerAction.fold());
  }
  hand.advance();
  return hand;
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
/// ones, half at random.
Future<void> _walk(String flop, (int, int, int) pot, bool real, Random random,
    List<String> rows, Map<String, Map<String, dynamic>> seen) async {
  final path = <Map<String, Object>>[];
  final line = <Object>[];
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
            'pot': [pot.$1, pot.$2, pot.$3],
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
  final url = Uri.parse('http://127.0.0.1:3737/api/$what');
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
