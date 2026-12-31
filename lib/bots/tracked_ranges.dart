import 'dart:math';
import 'dart:typed_data';

import '../engine/holdem.dart';
import 'habits.dart';
import 'ranges.dart';
import 'reads.dart';
import 'reg.dart';
import 'solver_net.dart';
import 'spot_features.dart';
import 'table_view.dart';

/// Every two cards, the lower one first.
final combos = [
  for (var a = 0; a < 52; a++)
    for (var b = a + 1; b < 52; b++) (a, b)
];

final _known = <String, Float64List>{};

final _regulars = List<PlayerType?>.filled(6, PlayerType.reg);

/// How likely each of the 1326 hands is for everyone left, if they have played
/// like their [types], or else like regulars. With [atRiver] it is what they
/// had before anyone acted there.
Map<int, Float64List> trackRanges(TableView view,
    {List<PlayerType?>? types, bool atRiver = false}) {
  final board = {...view.board};
  types ??= _regulars;
  final seats = [view.seat, ...view.opponents];
  final ranges = <int, Float64List>{};
  for (final seat in seats) {
    final weights = _before(view, seat, types);
    final range = ranges[seat] = Float64List(combos.length);
    for (var i = 0; i < range.length; i++) {
      final (a, b) = combos[i];
      if (board.contains(a) || board.contains(b)) continue;
      range[i] = weights[classOf([a, b])];
    }
  }

  final rest = [
    for (var c = 0; c < 52; c++)
      if (!board.contains(c)) c
  ];
  final added = List.filled(view.stacks.length, 0);
  for (final e in view.events) {
    added[e.seat] += e.added;
  }
  final hand = HoldemHand(
      stacks: [
        for (var s = 0; s < added.length; s++) view.stacks[s] + added[s]
      ],
      button: view.button,
      smallBlind: view.smallBlind,
      bigBlind: view.bigBlind,
      deck: [...rest.take(12), ...view.board, ...rest.skip(12)]);
  // Everything that led here, to find what was worked out before.
  final done = StringBuffer(
      '${view.button} ${view.bigBlind} ${hand.seats.map((s) => s.startStack)}'
      ' ${types.map((t) => t?.index)}');
  for (final e in view.events) {
    if (e.kind == EventKind.blind) continue;
    while (hand.toAct == null && !hand.finished) {
      hand.advance();
    }
    final range = ranges[e.seat];
    done.write(' ${e.seat} ${e.kind.index} ${e.to}');
    if (range != null &&
        e.street != Street.preflop &&
        !(atRiver && e.street == Street.river)) {
      final key = '$done | ${hand.board}';
      final known = _known[key];
      if (known != null) {
        range.setAll(0, known);
      } else {
        _narrow(hand, e, range, habits[types[e.seat] ?? PlayerType.reg]!);
        if (_known.length > 100) _known.clear();
        _known[key] = Float64List.fromList(range);
      }
    }
    hand.act(switch (e.kind) {
      EventKind.fold => const PlayerAction.fold(),
      EventKind.check || EventKind.call => const PlayerAction.call(),
      _ => PlayerAction.raise(e.to),
    });
  }
  return ranges;
}

/// How likely each kind of hand is from the play before the flop.
List<double> _before(TableView view, int seat, List<PlayerType?> types) {
  final read = readOpponent(view, seat, types: types);
  if (read.weights case final weights?) return weights;
  return [
    for (var i = 0; i < 169; i++)
      percentileOfClass(i) >= read.from && percentileOfClass(i) <= read.to
          ? 1
          : .01
  ];
}

/// Weighs every hand in [range] by how often someone with this [habit] does [e]
/// with it.
void _narrow(HoldemHand hand, HandEvent e, Float64List range, Habit habit) {
  final view = TableView.of(hand, e.seat);
  final done = switch (e.kind) {
    EventKind.fold => const PlayerAction.fold(),
    EventKind.check || EventKind.call => const PlayerAction.call(),
    _ => PlayerAction.raise(e.to),
  };
  // The bet that was made takes the place of the ones close to it.
  final options = [
    for (final o in regOptions(view))
      if (o.move != Move.raise ||
          done.move != Move.raise ||
          (o.to - done.to).abs() > (view.pot + view.toCall) * .2)
        o,
    if (done.move == Move.raise) done,
  ];
  final at = options.indexWhere((o) => o.move == done.move && o.to == done.to);
  final hole = hand.seats[e.seat].hole;
  // Together such hands are too rare to matter, and there are many.
  final least = range.reduce(max) * .001;
  for (var i = 0; i < range.length; i++) {
    if (range[i] == 0) continue;
    if (range[i] < least) {
      range[i] *= .1;
      continue;
    }
    final (a, b) = combos[i];
    if (hand.board.contains(a) || hand.board.contains(b)) continue;
    // Higher card first, as they are dealt.
    hand.seats[e.seat].hole = [b, a];
    final answer = askNet(TableView.of(hand, e.seat), options, detail: .5);
    final mix = withHabit(answer, options, habit, view.pot + view.toCall);
    // Nobody plays exactly by the network.
    range[i] *= max(mix[at], .02);
  }
  hand.seats[e.seat].hole = hole;
}

/// Hands drawn from [range], which can come up more than once.
List<List<int>> drawHands(Float64List range, int count, Random random) {
  final totals = Float64List(range.length);
  var total = 0.0;
  for (var i = 0; i < range.length; i++) {
    totals[i] = total += range[i];
  }
  return [
    for (var n = 0; n < count; n++)
      () {
        // Evenly spread, which is less of a gamble than drawing each one.
        final roll = (n + random.nextDouble()) / count * total;
        var low = 0, high = range.length - 1;
        while (low < high) {
          final middle = (low + high) >> 1;
          if (totals[middle] > roll) {
            high = middle;
          } else {
            low = middle + 1;
          }
        }
        final (a, b) = combos[low];
        return [b, a];
      }()
  ];
}

/// A hand from each of the [ranges], [count] times.
List<List<int>> drawTogether(
    List<Float64List> ranges, int count, Random random) {
  final hands = [for (final r in ranges) drawHands(r, count, random)];
  // They come in order, which would pair up similar hands.
  for (final h in hands.skip(1)) {
    h.shuffle(random);
  }
  return together(hands);
}

/// How the ranges do now, after all that was played.
RangeField trackedField(TableView view, Random random,
    {int hands = 120, int deals = 60}) {
  final ranges = trackRanges(view);
  if (view.street == Street.river) hands *= RangeField.riverHands;
  return RangeField(view, random, deals: deals, known: [
    drawHands(ranges[view.seat]!, hands, random),
    drawTogether([for (final s in view.opponents) ranges[s]!], hands, random),
  ]);
}
