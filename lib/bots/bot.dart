import 'dart:math';

import '../engine/holdem.dart';
import 'charts.dart';
import 'ranges.dart';
import 'reads.dart';
import 'reg.dart';
import 'table_view.dart';

/// Lower [effort] thinks faster but less precisely. Knowing the opponents'
/// [types] sharpens what TAGs, LAGs and nits put them on after the flop.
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
      : type == PlayerType.reg
          ? regPostflop(view, random, effort)
          : _postflop(view, _styles[type]!, random, effort, types);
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

class _Style {
  const _Style({
    required this.iterations,
    required this.reads,
    required this.valueBet,
    required this.valueRaise,
    required this.continuationBet,
    required this.riverBluff,
    required this.bluffRaise,
    required this.callMargin,
  });

  final int iterations;

  /// What this type assumes an opponent holds.
  final Read Function(TableView view, int seat, List<PlayerType?>? types)
      reads;

  /// Edges run from 0 (a fair share of the pot) to 1 (always winning).
  final double valueBet;
  final double valueRaise;
  final double continuationBet;
  final double riverBluff;
  final double bluffRaise;

  /// Extra equity wanted beyond the pot odds. Negative means calling too much.
  final double callMargin;
}

Read _read(TableView view, int seat, List<PlayerType?>? types) =>
    readOpponent(view, seat, types: types);

final _styles = {
  PlayerType.station: _Style(
    iterations: 60,
    reads: (view, _, __) => Read(0, 1, _stationRespect(view)),
    valueBet: .5,
    valueRaise: .85,
    continuationBet: .06,
    riverBluff: .03,
    bluffRaise: .01,
    callMargin: -.04,
  ),
  PlayerType.nit: _Style(
    iterations: 150,
    reads: (view, seat, types) => Read(
        0, .45, min(1, readOpponent(view, seat, types: types).strength)),
    valueBet: .3,
    valueRaise: .65,
    continuationBet: .4,
    riverBluff: .06,
    bluffRaise: .02,
    callMargin: .04,
  ),
  PlayerType.tag: _Style(
    iterations: 350,
    reads: _read,
    valueBet: .2,
    valueRaise: .55,
    continuationBet: .55,
    riverBluff: .3,
    bluffRaise: .08,
    callMargin: .01,
  ),
  PlayerType.lag: _Style(
    iterations: 350,
    reads: _read,
    valueBet: .15,
    valueRaise: .5,
    continuationBet: .7,
    riverBluff: .4,
    bluffRaise: .14,
    callMargin: 0,
  ),
};

/// Stations put opponents on any two cards, and only big bets worry them.
int _stationRespect(TableView view) {
  final size = view.toCall / (view.pot - view.toCall);
  if (view.street == Street.flop) return size >= .95 ? 1 : 0;
  return size >= .95
      ? 2
      : size >= .6
          ? 1
          : 0;
}

int _iterations(int full, double effort) => max(30, (full * effort).round());

PlayerAction _postflop(
    TableView view, _Style style, Random random, double effort,
    List<PlayerType?>? types) {
  final reads = [
    for (final seat in view.opponents) style.reads(view, seat, types)
  ];
  final eq = equity(view.hole, view.board, reads, random,
      _iterations(style.iterations, effort));
  final fair = 1 / (reads.length + 1);
  final edge = (eq - fair) / (1 - fair);
  final roll = random.nextDouble();

  if (view.toCall == 0) {
    if (edge > style.valueBet && roll < .85) {
      final size = edge > .6 ? .75 : .5;
      return _raiseTo(
          view, view.potRaiseTo(size + (random.nextDouble() - .5) * .2));
    }
    final bluffable = reads.length <= 2 && eq < .45;
    final bluff = view.street == Street.river
        ? (eq < .25 ? style.riverBluff : 0)
        : view.lastAggressor == view.seat
            ? style.continuationBet
            : style.riverBluff / 2;
    if (bluffable && roll < bluff) {
      return _raiseTo(
          view, view.potRaiseTo(view.street == Street.flop ? .4 : .65));
    }
    return const PlayerAction.call();
  }

  if (view.canRaise) {
    if (edge > style.valueRaise && roll < .7) {
      return _raiseTo(view, view.potRaiseTo(.8));
    }
    final drawing = view.street != Street.river && eq > .25 && eq < .45;
    if (drawing && reads.length == 1 && roll < style.bluffRaise) {
      return _raiseTo(view, view.potRaiseTo(.8));
    }
  }
  return eq > view.potOdds + style.callMargin
      ? const PlayerAction.call()
      : const PlayerAction.fold();
}
