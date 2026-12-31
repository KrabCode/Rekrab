import 'dart:math';

import '../engine/holdem.dart';
import 'bot.dart';
import 'coach.dart';
import 'reads.dart';
import 'table_view.dart';

/// Plays out every option after the flop [count] times and takes the best.
/// The usual choice of this type stands unless another is better by [caution]
/// standard errors.
///
/// [types] are the opponents as this bot sees them, null when unknown.
PlayerAction think(TableView view, PlayerType type, List<PlayerType?> types,
    Random random, {required int count, double effort = 1, double caution = 1}) {
  final usual = decide(view, type, random, effort: effort);
  if (view.street == Street.preflop || count == 0) return usual;
  final options = optionsFor(view, usual);
  final rollouts = playOut(
      view,
      options,
      [for (final t in types) t ?? PlayerType.tag],
      random.nextInt(1 << 31),
      count,
      self: type);
  final start = options
      .indexWhere((o) => o.move == usual.move && o.to == usual.to);
  var best = start;
  var bestGain = 0.0;
  for (var i = 0; i < options.length; i++) {
    if (i == start) continue;
    var sum = 0.0, squares = 0.0;
    final played = rollouts[i].length;
    for (var n = 0; n < played; n++) {
      final gap = rollouts[i][n] - rollouts[start][n];
      sum += gap;
      squares += gap * gap;
    }
    final gain = sum / played;
    final error = sqrt(max(0, squares / played - gain * gain) / played);
    if (gain > error * caution && gain > bestGain) {
      best = i;
      bestGain = gain;
    }
  }
  return options[best];
}
