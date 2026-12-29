// Solves the game before the flop with GTOpen and writes lib/bots/solved.dart.
// Start GTOpen first, https://github.com/MatthewPDingle/GTOpen. It replaces
// whatever game is open in its Preflop Lab. Takes about two minutes with a GPU.
//
// dart run tool/solve_preflop.dart [most seconds per game, 60 if left out]
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:rekrab/bots/charts.dart';

/// Seats in the order they act, as indexes into positionName.
const _order = [3, 4, 5, 0, 1, 2];
const _names = ['UTG', 'HJ', 'CO', 'BTN', 'SB', 'BB'];

final _client = HttpClient();

/// The raise sizes are the ones the bots use.
Map<String, Object?> _game(double open, {int seats = 6, bool limp = false}) => {
      'positions': _names.sublist(6 - seats),
      'stack': 100.0,
      'posts': [for (var i = 0; i < seats - 2; i++) 0.0, .5, 1.0],
      'ante': 0.0,
      'limp': limp,
      'open_raises': [open],
      'open_raises_by_seat': [
        for (var i = 0; i < seats; i++) i == seats - 2 ? [3.0] : <double>[]
      ],
      'raise_mults': [3.0],
      'raise_mults_oop': [3.8],
      'fourbet_mults': [2.3],
      'max_raises': 5,
      'add_allin': false,
      'allin_threshold': .4,
      'rake_pct': 0.0,
      'rake_cap': 0.0,
      'no_flop_no_drop': true,
      'realization': 'leafnet',
      'leaf_net': 'v4',
      'leaf_net_3p': 'v1',
    };

Future<void> main(List<String> args) async {
  final seconds = args.isEmpty ? 60 : int.parse(args[0]);
  await _solve(_game(2.5, seats: 3, limp: true), seconds);
  final limp = await _node([0]);
  final lines = <String>[];
  for (final (big, open) in [(false, 2.5), (true, 3.0)]) {
    await _solve(_game(open), seconds);
    await _readTree(big, lines, limp);
  }
  File('lib/bots/solved.dart').writeAsStringSync('''
// Made by tool/solve_preflop.dart with GTOpen. Do not edit.

/// See [SolvedSpot] for what is in here.
const solvedSpots = {
${lines.join('\n')}
};
'''
      .replaceFirst('[SolvedSpot]', 'SolvedSpot in charts.dart'));
  _client.close();
}

Future<void> _readTree(bool big, List<String> lines, _Node limp) async {
  void add(ChartSpot spot, _Node node) =>
      lines.add("  '${spot.key}':\n      r'${node.encoded}',");
  for (var o = 0; o < 5; o++) {
    final path = List.filled(o, 0, growable: true);
    final open = await _node(path);
    // Limping is only solved for the small blind, in a smaller game.
    if (_order[o] == 1) open.addLimp(limp);
    add(ChartSpot(ChartKind.open, _order[o], big: big), open);
    path.add(open.raise);
    for (var h = o + 1; h < 6; h++) {
      final facing = [...path, for (var i = o + 1; i < h; i++) 0];
      final raise = await _node(facing);
      add(ChartSpot.vsRaise(_order[h], _order[o], big: big), raise);
      final again = [...facing, raise.raise];
      for (var c = h + 1; c < 6; c++) {
        add(
            ChartSpot(ChartKind.cold, _order[c],
                raiser: _order[h], opener: _order[o], big: big),
            await _node([...again, for (var i = h + 1; i < c; i++) 0]));
      }
      final back = [...again, for (var i = h + 1; i < 6; i++) 0];
      final reraise = await _node(back);
      add(ChartSpot.vsReraise(_order[o], _order[h], big: big), reraise);
      add(
          ChartSpot(ChartKind.vsFourBet, _order[h],
              raiser: _order[o], big: big),
          await _node([...back, reraise.raise]));
    }
  }
}

class _Node {
  _Node(Map<String, dynamic> node, Map<String, dynamic> evs) {
    final kinds = [for (final a in node['actions'] as List) a['kind']];
    final call = kinds.indexOf('call');
    raise = kinds.lastIndexWhere((k) => k != 'call' && k != 'fold');
    List<double> part(Object? all, int action) => [
          for (final x in (all! as List).skip(action * 169).take(169))
            (x as num).toDouble()
        ];
    final fold = part(evs['evs'], 0);
    List<double> value(int action) {
      final v = part(evs['evs'], action);
      return [for (var i = 0; i < 169; i++) v[i] - fold[i]];
    }

    raiseValue = value(raise);
    callValue = call < 0 ? null : value(call);
    final reach = part(node['reach'], 0);
    final calls = call < 0 ? null : part(node['strategy'], call);
    final raises = part(node['strategy'], raise);
    for (var i = 0; i < 169; i++) {
      if (reach[i] > .02) {
        callShare[i] = calls?[i] ?? 0;
        raiseShare[i] = raises[i];
        continue;
      }
      // Hands that never get here have no strategy, only values.
      final c = callValue?[i] ?? -1, r = raiseValue[i];
      if (r > 0 && r > c) {
        raiseShare[i] = 1;
      } else if (c > 0) {
        callShare[i] = 1;
      }
    }
  }

  late final int raise;
  final callShare = List.filled(169, 0.0), raiseShare = List.filled(169, 0.0);
  late List<double>? callValue;
  late final List<double> raiseValue;

  void addLimp(_Node limp) => callValue = [
        for (var i = 0; i < 169; i++)
          max(0, raiseValue[i]) -
              max(0, max(limp.raiseValue[i] - limp.callValue![i],
                  -limp.callValue![i]))
      ];

  String get encoded => encodeSpot(callShare, raiseShare,
      callValue ?? List.filled(169, noValue), raiseValue);
}

Future<_Node> _node(List<int> path) async => _Node(
    await _ask('node', {'path': path}),
    await _ask('action-evs', {'path': path, 'hands': false}));

Future<void> _solve(Map<String, Object?> game, int seconds) async {
  await _ask('spot', game);
  await _ask('solve', {'iterations': 4000, 'target_gap': .01});
  final clock = Stopwatch()..start();
  Map<String, dynamic> status;
  do {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    status = await _ask('status');
    if (clock.elapsed.inSeconds >= seconds && status['stopping'] != true) {
      await _ask('stop', {});
    }
  } while (status['state'] == 'running');
  stdout.writeln('${status['iteration']} rounds, off by '
      '${(status['gap_total'] as num).toStringAsFixed(4)} big blinds');
}

Future<Map<String, dynamic>> _ask(String what, [Object? body]) async {
  final url = Uri.parse('http://127.0.0.1:3737/api/preflop/$what');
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
