import 'dart:math';

import '../engine/holdem.dart';
import 'charts.dart';
import 'habits.dart';
import 'ranges.dart';
import 'reads.dart';
import 'reg.dart';
import 'table_view.dart';

/// Lower [effort] thinks faster but less precisely.
PlayerAction decide(TableView view, PlayerType type, Random random,
    {double effort = 1, List<PlayerType?>? types}) {
  final action = view.street == Street.preflop
      ? switch (type) {
          PlayerType.station => _stationPreflop(view, random),
          PlayerType.nit => _preflop(view, tightRanges, random, bluffs: 0, effort: effort),
          PlayerType.tag => _preflop(view, solidRanges, random, bluffs: .2, effort: effort),
          PlayerType.lag => _preflop(view, looseRanges, random, bluffs: .35, effort: effort),
          PlayerType.reg => _chartPreflop(view, random, effort),
        }
      : playByNet(view, random, effort, habits[type]!, types);
  // Never fold for free.
  if (action.move == Move.fold && view.toCall == 0) {
    return const PlayerAction.call();
  }
  return action;
}

PlayerAction _raiseTo(TableView view, num to) {
  if (!view.canRaise) return const PlayerAction.call();
  var target = view.clampRaise(to.round());
  if (target > view.maxRaiseTo * .6) target = view.maxRaiseTo;
  return PlayerAction.raise(target);
}

PlayerAction _stationPreflop(TableView view, Random random) {
  final hand = percentileOf(view.hole) + (random.nextDouble() - .5) * .08;
  final price = view.toCall / view.bigBlind;
  if (hand < .05 && view.preflopRaises < 2) {
    return _raiseTo(view, view.currentBet * 3 + view.bigBlind);
  }
  final limit = price <= 2
      ? .60
      : price <= 5
          ? .45
          : price <= 12
              ? .25
              : price <= 40
                  ? .10
                  : .035;
  return hand < limit ? const PlayerAction.call() : const PlayerAction.fold();
}

final _regulars = List<PlayerType?>.filled(6, PlayerType.reg);

/// Plays the solved strategy the coach grades with, at the same frequencies.
PlayerAction _chartPreflop(TableView view, Random random, double effort) {
  final spot = view.isBigPreflopCall
      ? null
      : chartSpot(view, _regulars);
  if (spot == null) {
    return _preflop(view, solidRanges, random,
        bluffs: 0, effort: effort, types: _regulars);
  }
  if (spot.solved case final solved?) {
    final hand = classOf(view.hole);
    final roll = random.nextDouble();
    if (roll < solved.raiseShare[hand]) {
      return _raiseTo(
          view,
          spot.kind == ChartKind.vsFourBet
              ? view.maxRaiseTo
              : _preflopSize(view));
    }
    return roll < solved.raiseShare[hand] + solved.callShare[hand]
        ? const PlayerAction.call()
        : const PlayerAction.fold();
  }
  final name = handName(view.hole);
  final chart = spot.chart!;
  return chart.raise.contains(name)
      ? _raiseTo(view, _preflopSize(view))
      : chart.call.contains(name)
          ? const PlayerAction.call()
          : const PlayerAction.fold();
}

num _preflopSize(TableView view) => switch (view.preflopRaises) {
      0 => view.bigBlind * ((view.position == 1 ? 3 : 2.5) + view.limpers),
      1 => view.currentBet *
          (view.inPositionTo(view.lastAggressor!) ? 3 : 3.8),
      _ => view.currentBet * 2.3,
    };

PlayerAction _preflop(TableView view, PreflopRanges ranges, Random random,
    {required double bluffs,
    required double effort,
    List<PlayerType?>? types}) {
  final hand = percentileOf(view.hole);
  final bb = view.bigBlind;

  if (view.isBigPreflopCall) {
    if (hand <= .01) return _raiseTo(view, view.maxRaiseTo);
    final reads = _preflopReads(view, types);
    final eq = equity(view.hole, view.board, reads, random, _iterations(300, effort));
    return eq > view.potOdds + .03
        ? const PlayerAction.call()
        : const PlayerAction.fold();
  }

  switch (view.preflopRaises) {
    case 0:
      final open = ranges.open[view.position];
      final limpers = view.limpers;
      if (hand <= (limpers > 0 ? open * .7 : open)) {
        return _raiseTo(view, _preflopSize(view));
      }
      return limpers > 0 && hand <= open * 1.3
          ? const PlayerAction.call()
          : const PlayerAction.fold();
    case 1:
      final limit = ranges.continueVsOpen(view.position,
          view.positionOf(view.lastAggressor!), view.currentBet / bb);
      final bluff = hand > limit &&
          hand < limit + .10 &&
          random.nextDouble() < bluffs;
      if (hand <= ranges.threeBet || bluff) {
        return _raiseTo(view, _preflopSize(view));
      }
      return hand <= limit
          ? const PlayerAction.call()
          : const PlayerAction.fold();
    default:
      final canReraise = view.preflopRaises == 2 ? ranges.fourBet : .01;
      if (hand <= canReraise) return _raiseTo(view, _preflopSize(view));
      final limit = view.preflopRaises == 2
          ? ranges.continueVsThreeBet(view.position, opened: view.hasRaised)
          : view.preflopRaises == 3 && view.hasRaised
              ? ranges.keepThreeBet
              : .035;
      return hand <= limit
          ? const PlayerAction.call()
          : const PlayerAction.fold();
  }
}

/// Reads on everyone who has put chips in by choice.
List<Read> _preflopReads(TableView view, List<PlayerType?>? types) => [
      for (final seat in view.opponents)
        if (view.preflop.any((e) =>
            e.seat == seat && (e.isAggressive || e.kind == EventKind.call)))
          readOpponent(view, seat, types: types)
    ];

int _iterations(int full, double effort) => max(30, (full * effort).round());
