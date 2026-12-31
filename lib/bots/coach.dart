import 'dart:math';
import 'dart:typed_data';

import '../engine/cards.dart';
import '../engine/holdem.dart';
import 'bot.dart';
import 'charts.dart';
import 'habits.dart';
import 'ranges.dart';
import 'reads.dart';
import 'reg.dart';
import 'river.dart';
import 'solver_net.dart';
import 'table_view.dart';
import 'tracked_ranges.dart';

enum Grade { good, close, mistake, blunder }

class OptionValue {
  const OptionValue(this.label, this.value);

  final String label;

  /// Estimated chips won on average from here, where folding is 0.
  final double value;

  List<Object> toJson() => [label, value];
  static OptionValue fromJson(List<dynamic> j) =>
      OptionValue(j[0] as String, (j[1] as num).toDouble());
}

/// Who had what in front of them when a decision was made, by seat.
class TableSnapshot {
  TableSnapshot.of(TableView view)
      : button = view.button,
        stacks = view.stacks,
        bets = view.bets,
        pfr = preflopRaiser(view.events),
        live = [
          for (var i = 0; i < view.stacks.length; i++)
            i == view.seat || view.opponents.contains(i)
        ];

  TableSnapshot.fromJson(Map<String, dynamic> j)
      : button = j['button'] as int,
        stacks = (j['stacks'] as List).cast<int>(),
        bets = (j['bets'] as List).cast<int>(),
        pfr = j['pfr'] as int?,
        live = (j['live'] as List).cast<bool>();

  final int button;
  final List<int> stacks;
  final List<int> bets;
  final List<bool> live;

  /// Who made the last raise before the flop.
  final int? pfr;

  Map<String, dynamic> toJson() =>
      {
        'button': button,
        'stacks': stacks,
        'bets': bets,
        'live': live,
        'pfr': pfr,
      };
}

class Decision {
  const Decision({
    required this.street,
    required this.pot,
    required this.toCall,
    required this.board,
    required this.chosen,
    required this.best,
    required this.grade,
    required this.reason,
    this.cost = 0,
    this.equity,
    this.options = const [],
    this.table,
  });

  final Street street;
  final int pot;
  final int toCall;
  final List<int> board;
  final String chosen;
  final String best;
  final Grade grade;
  final String reason;

  /// Estimated chips given up against the best option.
  final double cost;
  final double? equity;
  final List<OptionValue> options;
  final TableSnapshot? table;

  Map<String, dynamic> toJson() => {
        'street': street.name,
        'pot': pot,
        'toCall': toCall,
        'board': board,
        'chosen': chosen,
        'best': best,
        'grade': grade.name,
        'reason': reason,
        'cost': cost,
        'equity': equity,
        'options': [for (final o in options) o.toJson()],
        'table': table?.toJson(),
      };

  static Decision fromJson(Map<String, dynamic> j) => Decision(
        street: Street.values.byName(j['street'] as String),
        pot: j['pot'] as int,
        toCall: j['toCall'] as int,
        board: (j['board'] as List).cast<int>(),
        chosen: j['chosen'] as String,
        best: j['best'] as String,
        grade: Grade.values.byName(j['grade'] as String),
        reason: j['reason'] as String,
        cost: (j['cost'] as num).toDouble(),
        equity: (j['equity'] as num?)?.toDouble(),
        options: [
          for (final o in j['options'] as List)
            OptionValue.fromJson(o as List)
        ],
        table: j['table'] == null
            ? null
            : TableSnapshot.fromJson(j['table'] as Map<String, dynamic>),
      );
}

/// Grades one choice using only what the player could see at the time.
///
/// Preflop is compared to charts. Postflop, and for big preflop calls,
/// every option is played out many times against the opponents' likely hands.
/// Against one regular, what a solver learned answers instead.
Decision review(TableView view, PlayerAction action, List<PlayerType?> types,
    Random random,
    {int rollouts = fullRollouts, Depth depth = Depth.solved}) {
  if (usesChart(view)) return reviewPreflop(view, action, types);
  if (canAskNet(view, types)) {
    return reviewByNet(view, action, types, random, depth: depth);
  }
  if (canSolve(view)) {
    return reviewRiver(
        view, action, types, random, riverSolver(view, action, types, depth));
  }
  final options = optionsFor(view, action);
  return judge(
      view,
      action,
      options,
      playOut(view, options, types, random.nextInt(1 << 31), rollouts),
      types,
      random);
}

/// Whether the networks know this kind of spot: only regulars, after the flop.
bool canAskNet(TableView view, List<PlayerType?> types) =>
    view.street != Street.preflop &&
    view.opponents.every((s) => types[s] == PlayerType.reg);

/// How hard the coach looks at a spot against regulars.
enum Depth {
  /// Only the quick network.
  quick,

  /// The networks that know what everyone could still have.
  tracked,

  /// The same with more hands and boards, and the river is also solved against
  /// one opponent.
  solved
}

Opinions askCoach(TableView view, List<PlayerAction> options, Depth depth) {
  if (depth == Depth.quick) {
    final answer = askNet(view, options, detail: 2);
    return (average: answer, each: [answer]);
  }
  final opinions = askTrackedNets(view, options,
      detail: depth == Depth.tracked ? 1 : 3);
  if (depth == Depth.tracked ||
      view.street != Street.river ||
      view.opponents.length > 1) {
    return opinions;
  }
  final solved = solveRiver(view, options);
  // Both are off in their own way, so the middle is closer than either.
  NetAnswer between(NetAnswer answer) => (
        values: [
          for (var i = 0; i < options.length; i++)
            (answer.values[i] + solved.values[i]) / 2
        ],
        mix: answer.mix,
        equity: solved.equity,
      );
  return (
    average: between(opinions.average),
    each: [for (final answer in opinions.each) between(answer)],
  );
}

/// The mildest grade that any of them gives, so that a mistake is only called
/// one when nothing speaks for the move.
Grade mildest(TableView view, Opinions opinions, int chosen) {
  final pot = view.pot + view.toCall;
  return [
    for (final (:values, :mix, equity: _) in [
      opinions.average,
      ...opinions.each,
    ])
      gradeByNet((values.reduce(max) - values[chosen]) / pot, mix[chosen])
  ].reduce((a, b) => a.index < b.index ? a : b);
}

Decision reviewByNet(TableView view, PlayerAction action,
    List<PlayerType?> types, Random random, {Depth depth = Depth.solved}) {
  final options = optionsFor(view, action);
  final opinions = askCoach(view, options, depth);
  final (:values, mix: _, :equity) = opinions.average;
  final chosen = options
      .indexWhere((o) => o.move == action.move && o.to == action.to);
  return judge(view, action, options, [for (final v in values) [v]], types,
      random,
      known: (
        equity: equity,
        grade: mildest(view, opinions, chosen),
        folds: null,
      ));
}

/// The river against one opponent who strays from the solver by their habit.
/// Everything that can happen is known, so nothing has to be played out.
RiverSolver riverSolver(TableView view, PlayerAction action,
        List<PlayerType?> types, Depth depth) =>
    RiverSolver(view, optionsFor(view, action), types: types)
      ..run(riverRoundsFor(depth));

int riverRoundsFor(Depth depth) => switch (depth) {
      Depth.quick => 60,
      Depth.tracked => 120,
      Depth.solved => 300,
    };

Decision reviewRiver(TableView view, PlayerAction action,
    List<PlayerType?> types, Random random, RiverSolver solver) {
  final options = optionsFor(view, action);
  final (:values, mix: _, :equity) =
      solver.solution(habits[types[view.opponents.single]]!);
  final chosen = options
      .indexWhere((o) => o.move == action.move && o.to == action.to);
  return judge(view, action, options, [for (final v in values) [v]], types,
      random,
      known: (
        equity: equity,
        grade: _gradeOfShare((values.reduce(max) - values[chosen]) /
            (view.pot + view.toCall)),
        folds: solver.folds[chosen],
      ));
}

bool usesChart(TableView view) =>
    view.street == Street.preflop && !view.isBigPreflopCall;

String actionLabel(TableView view, PlayerAction action) =>
    switch (action.move) {
      Move.fold => 'Fold',
      Move.call => view.toCall == 0 ? 'Check' : 'Call ${view.toCall}',
      Move.raise => action.to == view.maxRaiseTo
          ? 'All in ${action.to}'
          : view.currentBet == 0
              ? 'Bet ${action.to}'
              : 'Raise to ${action.to}',
    };

// ---- Preflop ----

/// By what the solver loses with the move, in big blinds.
(Grade, Move, double) _bySolver(TableView view, PlayerAction action,
    SolvedSpot solved, List<PlayerType?> types) {
  final hand = classOf(view.hole);
  final values = {
    Move.fold: 0.0,
    if (solved.callValue[hand] != noValue) Move.call: solved.callValue[hand],
    if (view.canRaise) Move.raise: solved.raiseValue[hand],
  };
  final best =
      values.keys.reduce((a, b) => values[b]! > values[a]! ? b : a);
  final value = values[action.move];
  // Limping was only solved for the small blind.
  if (value == null) return (Grade.mistake, best, 0);

  // Small pairs earn more against players who pay off sets too often.
  if (action.move == Move.call &&
      hand % 14 == 0 &&
      types[view.lastAggressor ?? view.seat] != PlayerType.reg &&
      (view.preflopRaises == 1 || view.preflopRaises == 2 && view.hasRaised)) {
    return (Grade.good, Move.call, 0);
  }
  final cost = values[best]! - value;
  // The same slip matters less when there is more to win.
  final scale =
      sqrt(max(1, (view.pot + view.toCall) / view.bigBlind / 2.5));
  final grade = cost <= .03 * scale
      ? Grade.good
      : cost <= .15 * scale
          ? Grade.close
          : cost <= scale
              ? Grade.mistake
              : Grade.blunder;
  // Good hands often have more than one good move.
  return grade == Grade.good
      ? (grade, action.move, 0)
      : (grade, best, cost * view.bigBlind);
}

/// By how the hand ranks, where nothing was solved. [chart] is made by hand.
(Grade, Move, double) _byRank(
    TableView view, PlayerAction action, PreflopChart? chart) {
  final hand = percentileOf(view.hole);
  final name = handName(view.hole);
  final raises = view.preflopRaises;
  final position = view.position;
  final free = view.toCall == 0;
  final (raiseTop, callTop) = switch (raises) {
    1 => (
        solidRanges.threeBet,
        solidRanges.continueVsOpen(
            position,
            view.positionOf(view.lastAggressor!),
            view.currentBet / view.bigBlind)
      ),
    2 => (
        solidRanges.fourBet,
        solidRanges.continueVsThreeBet(position, opened: view.hasRaised)
      ),
    _ => (.01, .035),
  };
  final raise = chart?.raise.contains(name) ?? hand <= raiseTop;
  final call = chart?.call.contains(name) ?? hand <= callTop;
  final played =
      chart == null ? callTop : shareOf(chart.raise) + shareOf(chart.call);

  final bestMove = raise && view.canRaise
      ? Move.raise
      : raise || call || free
          ? Move.call
          : Move.fold;

  final Grade grade0;
  if (action.move == bestMove) {
    grade0 = Grade.good;
  } else if (free && action.move == Move.fold) {
    grade0 = Grade.mistake;
  } else if (action.move == Move.fold) {
    // Folding the bottom of the range costs little, folding the top a lot.
    grade0 = hand <= (raises > 1 ? .025 : .05)
        ? Grade.blunder
        : hand <= played / 2
            ? Grade.mistake
            : Grade.close;
  } else if (bestMove == Move.fold) {
    final beyond = hand - played;
    final cheap = action.move == Move.call
        ? view.toCall <= view.bigBlind
        : raises == 0;
    grade0 = beyond <= .06
        ? Grade.close
        : beyond <= .25 || cheap
            ? Grade.mistake
            : Grade.blunder;
  } else if (action.move == Move.raise) {
    // Raising a hand that is only good enough to call or check.
    grade0 = hand <= .15 || raises == 0 && hand <= .4
        ? Grade.close
        : Grade.mistake;
  } else {
    // Calling with a hand that wants a raise.
    grade0 = raises == 0 || raises == 1 && hand <= .02
        ? Grade.mistake
        : Grade.close;
  }
  return (grade0, bestMove, 0);
}

Decision reviewPreflop(
    TableView view, PlayerAction action, List<PlayerType?> types) {
  final name = handName(view.hole);
  final raises = view.preflopRaises;
  final position = view.position;
  final free = view.toCall == 0;

  final spot = chartSpot(view, types);
  final solved = spot?.solved;
  final raiser =
      raises == 0 ? null : view.positionOf(view.lastAggressor!);
  final (grade0, bestMove, cost) = solved == null
      ? _byRank(view, action, spot?.chart)
      : _bySolver(view, action, solved, types);
  var grade = grade0;

  final move = switch (bestMove) {
    Move.raise => 'raise',
    Move.call => free ? 'check' : 'call',
    Move.fold => 'fold',
  };
  final situation = switch (raises) {
    0 => spot!.kind == ChartKind.limped ? ' over limpers' : '',
    1 => ' facing a ${_width(raiser!, spot?.raiser)}'
        '${positionName(raiser)} raise',
    2 => ' facing a '
        '${spot?.raiser == tightRaiser ? 'tight ' : ''}'
        '${positionName(raiser!)} re-raise',
    _ => ' facing a re-raise',
  };
  var reason = free && action.move == Move.fold
      ? 'Checking is free.'
      : '$name from ${positionName(position)} is a $move$situation.';

  final bb = view.bigBlind;
  // With few chips, all in is a normal size.
  final shove = action.to == view.maxRaiseTo && action.to <= 20 * bb;
  if (action.move == Move.raise &&
      !shove &&
      grade.index < Grade.mistake.index) {
    final usual = switch (raises) {
      0 => bb * (3 + view.limpers),
      1 => view.currentBet * 4,
      _ => (view.currentBet * 2.5).round(),
    };
    if (action.to > usual * 3 && action.to > view.minRaiseTo) {
      grade = Grade.mistake;
      reason += ' Far too big, around $usual is enough.';
    } else if (action.to > usual * 1.7 && action.to > view.minRaiseTo) {
      grade = Grade.close;
      reason += ' A bit big, around $usual is enough.';
    }
  }

  return Decision(
    street: view.street,
    pot: view.pot,
    toCall: view.toCall,
    board: view.board,
    table: TableSnapshot.of(view),
    chosen: actionLabel(view, action),
    best: switch (bestMove) {
      Move.fold => 'Fold',
      Move.call => free ? 'Check' : 'Call ${view.toCall}',
      Move.raise => 'Raise',
    },
    grade: grade,
    reason: reason,
    cost: cost,
  );
}

/// How a raiser compares to a solid one, when the chart is not their own.
String _width(int raiser, int? charted) =>
    charted == null || charted == raiser
        ? ''
        : solidRanges.open[charted] < solidRanges.open[raiser]
            ? 'tight '
            : 'loose ';

// ---- By playing it out ----

/// How many times each option is played out unless asked otherwise.
const fullRollouts = 2400;

/// Chips won from here, by option and then by rollout. The same rollout uses
/// the same cards for every option, so luck mostly cancels out.
typedef Rollouts = List<List<double>>;

List<PlayerAction> optionsFor(TableView view, PlayerAction action) {
  final raises = <int>{
    if (view.canRaise) ...[
      view.potRaiseTo(.33),
      view.potRaiseTo(.67),
      view.potRaiseTo(1),
      if (view.maxRaiseTo <= view.potRaiseTo(1) * 2) view.maxRaiseTo,
    ],
    if (action.move == Move.raise) action.to,
  }.toList()
    ..sort();
  return [
    if (view.toCall > 0 || action.move == Move.fold) const PlayerAction.fold(),
    const PlayerAction.call(),
    for (final to in raises) PlayerAction.raise(to),
  ];
}

/// Plays every option to the end of the hand [count] times. Opponents hold
/// cards that fit their actions and play their own style. Before the flop the
/// player carries on as [self], a solid TAG, or a regular against regulars.
Rollouts playOut(TableView view, List<PlayerAction> options,
    List<PlayerType?> types, int seed, int count,
    {PlayerType? self}) {
  final random = Random(seed);
  if (self == null && view.street != Street.preflop) {
    return _playOutAfter(view, options, types, random, count);
  }
  self ??= _selfAgainst(view, types);
  final known = CardSet(view.hole)..addAll(view.board);
  final reads = {
    for (final seat in view.opponents)
      seat: readOpponent(view, seat, types: types)
  };
  final results = [for (final _ in options) <double>[]];
  Map<int, List<int>> draw(CardSet used) {
    final holes = <int, List<int>>{};
    // A random order keeps the first seat from always getting first pick.
    for (final seat in [...view.opponents]..shuffle(random)) {
      used.addAll(holes[seat] = reads[seat]!.sample(used, random));
    }
    return holes;
  }

  // Before the flop nearly every hand ends early, so boards are cheap.
  final each = view.street == Street.preflop ? 1 : handsPerBoard;
  for (var n = 0; n < max(1, count ~/ each); n++) {
    final used = CardSet.of(known);
    final first = draw(used);
    final deck = runOut(view.board, used, random).sublist(view.board.length);
    final hands = [
      first,
      for (var i = 1; i < each; i++) draw(CardSet.of(known)..addAll(deck)),
    ];
    final luck = random.nextInt(1 << 31);
    for (var o = 0; o < options.length; o++) {
      var won = 0.0;
      if (options[o].move != Move.fold) {
        for (var i = 0; i < each; i++) {
          won += _playOnce(view, options[o], hands[i], deck, types, self,
              Random(luck + i));
        }
      }
      results[o].add(won / each);
    }
  }
  return results;
}

/// After the flop, where everything that opponents did says what they have.
/// Every board is played against several hands at once and gives one result,
/// their average.
Rollouts _playOutAfter(TableView view, List<PlayerAction> options,
    List<PlayerType?> types, Random random, int count) {
  final ranges = _handsOf(view, types);
  final self = between([for (final s in view.opponents) answers[types[s]]!]);
  final cards = view.opponents.length * 2;
  final results = [for (final _ in options) <double>[]];
  for (final first
      in _deals(view, ranges, max(1, count ~/ handsPerBoard), random)) {
    final used = CardSet(view.hole)
      ..addAll(view.board)
      ..addAll(first);
    final deck = runOut(view.board, used, random).sublist(view.board.length);
    final all = [
      first,
      for (final h in drawTogether(ranges, handsPerBoard - 1, random))
        if (h.length == cards && !deck.any(h.contains)) h
    ];
    final luck = random.nextInt(1 << 31);
    for (var o = 0; o < options.length; o++) {
      var won = 0;
      if (options[o].move != Move.fold) {
        for (var n = 0; n < all.length; n++) {
          won += _playOn(view, options[o], _dealt(view, all[n]), deck, types,
              self, Random(luck + n));
        }
      }
      results[o].add(won / all.length);
    }
  }
  return results;
}

/// Cards for all opponents at once, without the draws where two of them wanted
/// the same card. Never empty, even if no two of their hands go together.
List<List<int>> _deals(
    TableView view, List<Float64List> ranges, int count, Random random) {
  final cards = view.opponents.length * 2;
  for (var tries = 0; tries < 20; tries++) {
    final deals = drawTogether(ranges, count, random)
        .where((d) => d.length == cards)
        .toList();
    if (deals.isNotEmpty) return deals;
  }
  final known = [...view.hole, ...view.board];
  final deck = [
    for (var c = 0; c < 52; c++)
      if (!known.contains(c)) c
  ]..shuffle(random);
  return [deck.sublist(0, cards)];
}

/// The cards from [drawTogether] by seat.
Map<int, List<int>> _dealt(TableView view, List<int> cards) => {
      for (final (i, seat) in view.opponents.indexed)
        seat: [cards[i * 2], cards[i * 2 + 1]]
    };

const handsPerBoard = 8;


/// How likely each opponent holds each hand.
List<Float64List> _handsOf(TableView view, List<PlayerType?> types) {
  final ranges = trackRanges(view, types: types);
  for (final seat in view.opponents) {
    final range = ranges[seat]!;
    for (var i = 0; i < range.length; i++) {
      final (a, b) = combos[i];
      if (view.hole.contains(a) || view.hole.contains(b)) range[i] = 0;
    }
  }
  return [for (final seat in view.opponents) ranges[seat]!];
}

int _playOn(TableView view, PlayerAction first, Map<int, List<int>> holes,
    List<int> deck, List<PlayerType?> types, Habit self, Random dice) {
  final hand = view.imagine(holes, deck)..act(first);
  while (!hand.finished && !hand.seats[view.seat].folded) {
    final seat = hand.toAct;
    seat == null
        ? hand.advance()
        : hand.act(playByNet(TableView.of(hand, seat), dice, .25,
            seat == view.seat ? self : habits[types[seat]]!));
  }
  return hand.seats[view.seat].stack - view.stack;
}

PlayerType _selfAgainst(TableView view, List<PlayerType?> types) =>
    view.opponents.every((s) => types[s] == PlayerType.reg)
        ? PlayerType.reg
        : PlayerType.tag;

double _playOnce(TableView view, PlayerAction first, Map<int, List<int>> holes,
    List<int> deck, List<PlayerType?> types, PlayerType self, Random random) {
  final hand = view.imagine(holes, deck)..act(first);
  while (!hand.finished) {
    final seat = hand.toAct;
    if (seat == null) {
      hand.advance();
      continue;
    }
    final type = seat == view.seat ? self : types[seat]!;
    hand.act(decide(TableView.of(hand, seat), type, random, effort: .12));
    if (hand.seats[view.seat].folded) break;
  }
  return (hand.seats[view.seat].stack - view.stack).toDouble();
}

/// By the share of the pot that [chosen] loses against [best].
Grade gradeOf(TableView view, List<double> best, List<double> chosen) {
  // Only count what is unlikely to be luck of the draw.
  final gaps = [for (var n = 0; n < best.length; n++) best[n] - chosen[n]];
  final proven = max(0.0, _mean(gaps) - 2 * _standardError(gaps));
  return _gradeOfShare(proven / (view.pot + view.toCall));
}

Grade _gradeOfShare(double share) => share <= .05
    ? Grade.good
    : share <= .15
        ? Grade.close
        : share <= .40
            ? Grade.mistake
            : Grade.blunder;

/// The network is closer than playing out, so the limits are tighter. A move
/// that the solver mixes in is as good as the best one.
Grade gradeByNet(double share, double played) => played > .15 || share <= .03
    ? Grade.good
    : share <= .08
        ? Grade.close
        : share <= .25
            ? Grade.mistake
            : Grade.blunder;

/// Whether playing on up to [count] is unlikely to change the grade.
bool isSettled(TableView view, PlayerAction action, List<PlayerAction> options,
    Rollouts rollouts, int count) {
  final chosen = rollouts[options
      .indexWhere((o) => o.move == action.move && o.to == action.to)];
  final played = chosen.length;
  var low = 0.0, high = 0.0;
  for (final other in rollouts) {
    if (identical(other, chosen)) continue;
    final gaps = [for (var n = 0; n < played; n++) other[n] - chosen[n]];
    final error = _standardError(gaps);
    // What will be taken off for luck in the end.
    final middle = _mean(gaps) - 2 * error * sqrt(played / count);
    low = max(low, middle - error);
    high = max(high, middle + error);
  }
  final pot = view.pot + view.toCall;
  return _gradeOfShare(low / pot) == _gradeOfShare(high / pot);
}

/// Turns finished [rollouts] of [options] into a graded decision.
Decision judge(TableView view, PlayerAction action, List<PlayerAction> options,
    Rollouts rollouts, List<PlayerType?> types, Random random,
    {({double equity, Grade grade, double? folds})? known}) {
  final values = [for (final r in rollouts) _mean(r)];
  final chosen = options
      .indexWhere((o) => o.move == action.move && o.to == action.to);
  var best = chosen;
  for (var i = 0; i < values.length; i++) {
    if (values[i] > values[best]) best = i;
  }
  final cost = values[best] - values[chosen];
  final grade = checksToRaiser(view, action, types)
      ? Grade.good
      : known?.grade ??
          gradeOf(view, rollouts[best], rollouts[chosen]);

  final contenders = view.street == Street.preflop
      ? view.opponents.where((s) => view.preflop.any((e) =>
          e.seat == s && (e.isAggressive || e.kind == EventKind.call)))
      : view.opponents;
  final eq = known?.equity ??
      (view.street != Street.preflop
          ? _equityAfter(view, types, random)
          : equity(
      view.hole,
      view.board,
      [for (final s in contenders) readOpponent(view, s, types: types)],
      random,
      2500));

  return Decision(
    street: view.street,
    pot: view.pot,
    toCall: view.toCall,
    board: view.board,
    table: TableSnapshot.of(view),
    chosen: actionLabel(view, action),
    best: actionLabel(view, options[grade == Grade.good ? chosen : best]),
    grade: grade,
    reason: _explain(view, action, options[best], grade, eq, types,
        callValue: values[options.indexWhere((o) => o.move == Move.call)],
        bluff: grade == Grade.good && action.move == Move.raise
            ? _bluff(view, action, eq, types, random, known?.folds,
                best: _beatsNotBetting(options, values, chosen))
            : null,
        cbet: _cbet(view, options, rollouts, types, random,
            least: known == null ? 0 : view.pot * .02)),
    cost: grade == Grade.good ? 0 : cost,
    equity: eq,
    options: [
      for (var i = 0; i < options.length; i++)
        OptionValue(actionLabel(view, options[i]), values[i])
    ],
  );
}

double _equityAfter(TableView view, List<PlayerType?> types, Random random) {
  final cards = view.opponents.length * 2;
  final all = [
    for (final h in drawTogether(_handsOf(view, types), 2500, random))
      if (h.length == cards) h
  ];
  return all.fold(0.0, (sum, h) {
        final used = CardSet(view.hole)
          ..addAll(view.board)
          ..addAll(h);
        return sum +
            potShare(view.hole, _dealt(view, h).values.toList(),
                runOut(view.board, used, random));
      }) /
      max(1, all.length);
}

/// Checking the flop to a regular who raised last before it. The solver does so
/// with nearly every hand and loses nothing, but the bots call too many bets
/// they do not expect.
bool checksToRaiser(
    TableView view, PlayerAction action, List<PlayerType?> types) {
  final raiser = view.lastAggressor;
  return view.street == Street.flop &&
      view.toCall == 0 &&
      action.move == Move.call &&
      raiser != null &&
      view.opponents.contains(raiser) &&
      !view.inPositionTo(raiser) &&
      view.opponents.every((s) => types[s] == PlayerType.reg);
}

bool _beatsNotBetting(
    List<PlayerAction> options, List<double> values, int chosen) {
  if (options[chosen].move != Move.raise) return false;
  for (var i = 0; i < options.length; i++) {
    if (options[i].move != Move.raise && values[i] > values[chosen]) {
      return false;
    }
  }
  return true;
}

const _betSmall = 'Dry board, bet small.';
const _betBig = 'Wet board, bet big.';

/// What the board says about a continuation bet against one opponent, and only
/// when playing it out agrees beyond chance.
({String? size, String? suits}) _cbet(
    TableView view,
    List<PlayerAction> options,
    Rollouts rollouts,
    List<PlayerType?> types,
    Random random,
    {double least = 0}) {
  bool beats(List<double> a, List<double> b) => _beats(a, b, least);
  const nothing = (size: null, suits: null);
  if (view.street != Street.flop ||
      view.toCall > 0 ||
      !view.canRaise ||
      view.opponents.length != 1 ||
      view.lastAggressor != view.seat) {
    return nothing;
  }
  List<double> after(PlayerAction action) => rollouts[options
      .indexWhere((o) => o.move == action.move && o.to == action.to)];
  final check = after(const PlayerAction.call());
  final small = after(PlayerAction.raise(view.potRaiseTo(.33)));
  final big = after(PlayerAction.raise(view.potRaiseTo(.67)));

  if (beats(check, small) && beats(check, big)) {
    return boardShift(view, types, random) < -_shifted
        ? (size: null, suits: 'This board suits the caller.')
        : nothing;
  }
  if (!beats(small, check) && !beats(big, check)) return nothing;
  // Stations pay big bets on any board, so the board is not the reason.
  final station = types[view.opponents.single] == PlayerType.station;
  return (
    size: station
        ? null
        : isDry(view.board) && beats(small, big)
            ? _betSmall
            : isWet(view.board) && beats(big, small)
                ? _betBig
                : null,
    suits: boardShift(view, types, random) > _shifted
        ? 'This board suits the raiser.'
        : null,
  );
}

bool _beats(List<double> a, List<double> b, double least) {
  final gaps = [for (var n = 0; n < a.length; n++) a[n] - b[n]];
  return _mean(gaps) > 2 * _standardError(gaps) + least;
}

/// Three times what chance does to [boardShift]. Even 7-6-5 only shifts .03.
const _shifted = .018;

/// How much equity the flop gave to all the hands the player could have,
/// against all those of the one opponent.
double boardShift(TableView view, List<PlayerType?> types, Random random,
    {int count = 12000}) {
  final own = readOpponent(view, view.seat,
      types: [...types]..[view.seat] = _selfAgainst(view, types));
  final other = readOpponent(view, view.opponents.single, types: types);
  double against(List<int> board) {
    var total = 0.0;
    for (var n = 0; n < count; n++) {
      final used = CardSet(board);
      final mine = own.sample(used, random);
      used.addAll(mine);
      final theirs = other.sample(used, random);
      used.addAll(theirs);
      total += potShare(mine, [theirs], runOut(board, used, random));
    }
    return total / count;
  }

  return against(view.board) - against(const []);
}

/// Names a bet with a weak hand. It is a good bluff when it is the [best] move
/// and enough folds pay for it.
String? _bluff(TableView view, PlayerAction action, double eq,
    List<PlayerType?> types, Random random, double? known,
    {required bool best}) {
  final fair = 1 / (view.opponents.length + 1);
  if (view.street == Street.preflop || eq > fair * .7) return null;
  final risk = action.to - view.bets[view.seat];
  final need = risk / (risk + view.pot);
  final folds = known ?? foldsTo(view, action, types, random);
  return '${best && folds >= need ? 'Good bluff' : 'Bluff'}: ${(folds * 100).round()}% folds, '
      '${(need * 100).round()}% needed.';
}

/// How often everyone folds to a bet or raise right away.
double foldsTo(TableView view, PlayerAction action, List<PlayerType?> types,
    Random random, {int count = 600}) {
  if (view.street != Street.preflop) {
    return view.opponents.length == 1
        ? _foldsAlone(view, action, types)
        : _foldsTogether(view, action, types, random, count);
  }
  final reads = {
    for (final seat in view.opponents)
      seat: readOpponent(view, seat, types: types)
  };
  var folds = 0;
  for (var n = 0; n < count; n++) {
    final used = CardSet(view.hole)..addAll(view.board);
    final holes = <int, List<int>>{};
    for (final seat in [...view.opponents]..shuffle(random)) {
      used.addAll(holes[seat] = reads[seat]!.sample(used, random));
    }
    final hand = view.imagine(holes, const [])..act(action);
    while (!hand.finished) {
      final seat = hand.toAct;
      if (seat == null || seat == view.seat) break;
      final reply = decide(TableView.of(hand, seat), types[seat]!, random,
          effort: .12);
      if (reply.move != Move.fold) break;
      hand.act(reply);
    }
    if (hand.finished) folds++;
  }
  return folds / count;
}

double _foldsAlone(
    TableView view, PlayerAction action, List<PlayerType?> types) {
  final villain = view.opponents.single;
  final range = _handsOf(view, types).single;
  var folds = 0.0, all = 0.0;
  for (var i = 0; i < range.length; i++) {
    if (range[i] == 0) continue;
    folds += range[i] * _foldsWith(view, action, villain, i, types);
    all += range[i];
  }
  return all == 0 ? 0 : folds / all;
}

double _foldsTogether(TableView view, PlayerAction action,
    List<PlayerType?> types, Random random, int count) {
  var folds = 0.0, all = 0;
  for (final cards in drawTogether(_handsOf(view, types), count, random)) {
    if (cards.length < view.opponents.length * 2) continue;
    final hand = view.imagine(_dealt(view, cards), const [])..act(action);
    var chance = 1.0;
    while (!hand.finished && hand.toAct != null && hand.toAct != view.seat) {
      final seat = hand.toAct!;
      chance *= _foldShare(TableView.of(hand, seat), types[seat]!);
      hand.act(const PlayerAction.fold());
    }
    folds += chance;
    all++;
  }
  return all == 0 ? 0 : folds / all;
}

double _foldShare(TableView reply, PlayerType type) {
  final options = regOptions(reply);
  return withHabit(askNet(reply, options, detail: .5), options, habits[type]!,
          reply.pot + reply.toCall)
      .first;
}

/// How often [villain] folds the hand at [combo] to [action].
double _foldsWith(TableView view, PlayerAction action, int villain, int combo,
    List<PlayerType?> types) {
  final (a, b) = combos[combo];
  final hand = view.imagine({villain: [b, a]}, const [])..act(action);
  return _foldShare(TableView.of(hand, villain), types[villain]!);
}

double _mean(List<double> values) =>
    values.reduce((a, b) => a + b) / values.length;

double _standardError(List<double> values) {
  final mean = _mean(values);
  final squares =
      values.fold(0.0, (sum, v) => sum + (v - mean) * (v - mean));
  return sqrt(squares) / values.length;
}

/// What the one opponent's type has to do with it, if anything.
String? _typeTip(TableView view, PlayerAction action, PlayerAction best,
    Grade grade, double eq, List<PlayerType?> types,
    {required bool bluffed}) {
  if (view.street == Street.preflop || view.opponents.length != 1) return null;
  final good = grade == Grade.good;
  return switch (types[view.opponents.single]) {
    // Bluffing does not work, and betting for value does.
    PlayerType.station
        when !good &&
            (action.move == Move.raise &&
                    (best.move != Move.raise || best.to < action.to) &&
                    eq < .5 ||
                best.move == Move.raise &&
                    eq > .5 &&
                    (action.move != Move.raise || best.to > action.to)) =>
      'Stations call too much.',
    PlayerType.nit
        when good
            ? bluffed
            : best.move == Move.raise && action.move != Move.raise && eq < .5 =>
      'Nits fold too much.',
    PlayerType.nit
        when !good && action.move == Move.call && best.move == Move.fold =>
      'Nits rarely bluff.',
    PlayerType.lag
        when !good && action.move == Move.fold && best.move == Move.call =>
      'LAGs bluff a lot.',
    _ => null,
  };
}

String _explain(TableView view, PlayerAction action, PlayerAction best,
    Grade grade, double eq, List<PlayerType?> types,
    {String? bluff,
    required double callValue,
    required ({String? size, String? suits}) cbet}) {
  final win = '${(eq * 100).round()}%';
  final need = '${(view.potOdds * 100).round()}%';
  final facts = view.toCall > 0
      ? '$win equity, $need needed to call.'
      : '$win equity.';
  final tip = _typeTip(view, action, best, grade, eq, types,
      bluffed: bluff != null && bluff.startsWith('Good'));
  if (grade == Grade.good) {
    final size = action.move == Move.raise ? cbet.size : null;
    return [facts, bluff, tip, size ?? cbet.suits].nonNulls.join(' ');
  }

  final advice = switch ((action.move, best.move)) {
    (Move.fold, _) when view.toCall == 0 =>
      'Checking is free.',
    (Move.fold, Move.raise) => [
        if (callValue <= 0 && eq >= view.potOdds)
          "Villain's later bets cost more than a call wins.",
        eq > .5 ? 'Raise for value.' : 'Raising gets enough folds.',
      ].join(' '),
    (Move.fold, _) => eq >= view.potOdds
        ? 'The price was good.'
        : 'Later bets make up for the price.',
    (Move.call, Move.fold) => eq < view.potOdds
        ? 'The price was too high.'
        : "Villain's later bets cost more than you win.",
    (Move.call, Move.raise) => eq > .5
        ? 'Bet for value.'
        : view.toCall == 0
            ? 'Betting gets enough folds.'
            : 'Raising gets enough folds.',
    (Move.raise, Move.raise) => action.to > best.to
        ? cbet.size == _betSmall
            ? _betSmall
            : eq < .35
                ? 'A smaller bluff risks less.'
                : 'Smaller keeps worse hands in.'
        : cbet.size == _betBig
            ? _betBig
            : 'Bigger earns more.',
    (Move.raise, Move.call) =>
      'Worse hands fold, better ones call.',
    (Move.raise, _) => 'Not enough folds for a bluff.',
    _ => '',
  };
  final suits = action.move != best.move ? cbet.suits : null;
  return [facts, advice, tip, suits].nonNulls.join(' ').trim();
}
