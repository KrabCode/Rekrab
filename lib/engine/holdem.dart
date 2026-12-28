import 'dart:math';

import 'evaluator.dart';

enum Street { preflop, flop, turn, river }

enum Move { fold, call, raise }

/// [to] is the total street commitment after a raise. Calling zero is a check.
class PlayerAction {
  const PlayerAction.fold()
      : move = Move.fold,
        to = 0;
  const PlayerAction.call()
      : move = Move.call,
        to = 0;
  const PlayerAction.raise(this.to) : move = Move.raise;

  final Move move;
  final int to;
}

enum EventKind { blind, fold, check, call, bet, raise }

class HandEvent {
  const HandEvent(this.seat, this.street, this.kind,
      {this.added = 0, this.to = 0, this.potBefore = 0, this.allIn = false});

  final int seat;
  final Street street;
  final EventKind kind;
  final int added;
  final int to;
  final int potBefore;
  final bool allIn;

  bool get isAggressive => kind == EventKind.bet || kind == EventKind.raise;
}

class SeatState {
  SeatState(this.stack) : startStack = stack;

  final int startStack;
  int stack;
  List<int> hole = const [];
  int streetBet = 0;
  int totalBet = 0;
  int won = 0;
  bool folded = false;

  /// The bet this seat last responded to on this street, null if yet to act.
  int? actedAt;

  bool get allIn => !folded && stack == 0;
  int get net => stack - startStack;
}

class Pot {
  const Pot(this.amount, this.eligible);
  final int amount;
  final List<int> eligible;
}

/// One hand of no-limit hold'em, from the blinds to the payout.
///
/// Drive it with [act] while [toAct] is set, and [advance] when it is null,
/// until [finished].
class HoldemHand {
  HoldemHand({
    required List<int> stacks,
    required this.button,
    required this.smallBlind,
    required this.bigBlind,
    Random? random,
    List<int>? deck,
  })  : assert(stacks.length > 2 && stacks.every((s) => s > 0)),
        seats = [for (final s in stacks) SeatState(s)],
        _deck = deck ?? (List.generate(52, (i) => i)..shuffle(random)) {
    for (var i = 0; i < count; i++) {
      seats[(button + 1 + i) % count].hole = [
        _deck[_dealt++],
        _deck[_dealt++],
      ]..sort((a, b) => b - a); // higher card first
    }
    _post((button + 1) % count, smallBlind);
    _post((button + 2) % count, bigBlind);
    currentBet = bigBlind;
    minRaise = bigBlind;
    _findNext((button + 2) % count);
  }

  /// Picks up a hand part-way through. The next cards come off [deck] in order.
  HoldemHand.midway({
    required this.seats,
    required this.button,
    required this.smallBlind,
    required this.bigBlind,
    required this.street,
    required this.currentBet,
    required this.minRaise,
    required this.toAct,
    required List<int> board,
    required List<HandEvent> events,
    required List<int> deck,
  }) : _deck = deck {
    this.board.addAll(board);
    this.events.addAll(events);
  }

  final List<SeatState> seats;
  final int button;
  final int smallBlind;
  final int bigBlind;
  final List<int> _deck;
  int _dealt = 0;

  final List<int> board = [];
  final List<HandEvent> events = [];
  Street street = Street.preflop;
  int currentBet = 0;
  int minRaise = 0;
  int? toAct;
  bool finished = false;

  /// True when hands went to showdown rather than everyone folding.
  bool showdown = false;

  /// Whose fold ended the hand, if one did.
  int? get lastFolder => finished && !showdown
      ? events.where((e) => e.kind == EventKind.fold).lastOrNull?.seat
      : null;

  int get count => seats.length;
  int get pot => seats.fold(0, (sum, s) => sum + s.totalBet);
  Iterable<int> get liveSeats =>
      Iterable<int>.generate(count).where((i) => !seats[i].folded);

  /// Betting is over but cards are still to come, so hands are turned up.
  bool get runningOut =>
      !finished &&
      toAct == null &&
      liveSeats.length > 1 &&
      liveSeats.where((i) => seats[i].stack > 0).length < 2;

  /// 0 button, 1 small blind, 2 big blind, 3 under the gun, and so on.
  int positionOf(int seat) => (seat - button + count) % count;

  int toCall(int seat) => min(currentBet - seats[seat].streetBet, seats[seat].stack);

  int maxRaiseTo(int seat) => seats[seat].streetBet + seats[seat].stack;

  /// The smallest legal raise. Less than a full raise only when all-in.
  int minRaiseTo(int seat) => min(currentBet + minRaise, maxRaiseTo(seat));

  /// A short all-in does not reopen the betting to those who already acted.
  bool canRaise(int seat) {
    final s = seats[seat];
    final reopened =
        s.actedAt == null || currentBet - s.actedAt! >= minRaise;
    return reopened && maxRaiseTo(seat) > currentBet && _othersCanAct(seat);
  }

  void act(PlayerAction action) {
    final seat = toAct!;
    final s = seats[seat];
    final potBefore = pot;
    switch (action.move) {
      case Move.fold:
        s.folded = true;
        events.add(HandEvent(seat, street, EventKind.fold));
      case Move.call:
        final amount = toCall(seat);
        _commit(s, amount);
        s.actedAt = currentBet;
        events.add(HandEvent(
            seat, street, amount == 0 ? EventKind.check : EventKind.call,
            added: amount,
            to: s.streetBet,
            potBefore: potBefore,
            allIn: s.allIn));
      case Move.raise:
        if (!canRaise(seat) ||
            action.to < minRaiseTo(seat) ||
            action.to > maxRaiseTo(seat)) {
          throw ArgumentError('Illegal raise to ${action.to}');
        }
        final kind = currentBet == 0 ? EventKind.bet : EventKind.raise;
        final added = action.to - s.streetBet;
        _commit(s, added);
        minRaise = max(minRaise, action.to - currentBet);
        currentBet = action.to;
        s.actedAt = currentBet;
        events.add(HandEvent(seat, street, kind,
            added: added,
            to: action.to,
            potBefore: potBefore,
            allIn: s.allIn));
    }
    if (liveSeats.length == 1) {
      _finish();
    } else {
      _findNext(seat);
    }
  }

  /// Deals the next street, or settles the hand after the river.
  void advance() {
    assert(toAct == null && !finished);
    if (street == Street.river) {
      showdown = true;
      _finish();
      return;
    }
    street = Street.values[street.index + 1];
    final cards = street == Street.flop ? 3 : 1;
    for (var i = 0; i < cards; i++) {
      board.add(_deck[_dealt++]);
    }
    for (final s in seats) {
      s.streetBet = 0;
      s.actedAt = null;
    }
    currentBet = 0;
    minRaise = bigBlind;
    _findNext(button);
  }

  /// Main pot first, then side pots.
  List<Pot> pots() {
    final levels = {for (final i in liveSeats) seats[i].totalBet}.toList()
      ..sort();
    final result = <Pot>[];
    var previous = 0;
    for (final level in levels) {
      var amount = 0;
      for (final s in seats) {
        // Folded chips above the last level still belong in the last pot.
        final cap = level == levels.last ? s.totalBet : min(s.totalBet, level);
        amount += max(0, cap - previous);
      }
      result.add(Pot(amount,
          [for (final i in liveSeats) if (seats[i].totalBet >= level) i]));
      previous = level;
    }
    return result;
  }

  int scoreOf(int seat) => evaluate([...seats[seat].hole, ...board]);

  void _post(int seat, int blind) {
    final s = seats[seat];
    final amount = min(blind, s.stack);
    _commit(s, amount);
    events.add(HandEvent(seat, street, EventKind.blind,
        added: amount, to: amount, allIn: s.allIn));
  }

  void _commit(SeatState s, int amount) {
    s.stack -= amount;
    s.streetBet += amount;
    s.totalBet += amount;
  }

  bool _othersCanAct(int seat) =>
      liveSeats.any((i) => i != seat && seats[i].stack > 0);

  /// Whether the turn still comes to this seat, even if nobody else bets.
  bool needsAction(int seat) {
    final s = seats[seat];
    if (s.folded || s.stack == 0) return false;
    return s.streetBet < currentBet ||
        (s.actedAt == null && _othersCanAct(seat));
  }

  void _findNext(int from) {
    toAct = null;
    for (var i = 1; i <= count; i++) {
      final seat = (from + i) % count;
      if (needsAction(seat)) {
        toAct = seat;
        return;
      }
    }
  }

  void _finish() {
    toAct = null;
    _returnUncalled();
    for (final pot in pots()) {
      final winners = _winnersOf(pot);
      final share = pot.amount ~/ winners.length;
      var odd = pot.amount % winners.length;
      for (final seat in winners) {
        final chips = share + (odd-- > 0 ? 1 : 0);
        seats[seat].stack += chips;
        seats[seat].won += chips;
      }
    }
    finished = true;
  }

  void _returnUncalled() {
    final bySize = [...seats]..sort((a, b) => b.totalBet - a.totalBet);
    final excess = bySize[0].totalBet - bySize[1].totalBet;
    bySize[0]
      ..totalBet -= excess
      ..stack += excess;
  }

  /// Winning seats, starting left of the button so odd chips go there first.
  List<int> _winnersOf(Pot pot) {
    if (pot.eligible.length == 1) return pot.eligible;
    final scores = {for (final i in pot.eligible) i: scoreOf(i)};
    final best = scores.values.reduce(max);
    return pot.eligible.where((i) => scores[i] == best).toList()
      ..sort((a, b) =>
          (a - button - 1 + count) % count - (b - button - 1 + count) % count);
  }
}

/// Who made the last raise before the flop.
int? preflopRaiser(List<HandEvent> events) => events
    .where((e) => e.street == Street.preflop && e.isAggressive)
    .lastOrNull
    ?.seat;

String positionName(int position) =>
    const ['BTN', 'SB', 'BB', 'UTG', 'HJ', 'CO'][position];

/// [you] picks "You check" over "Finn checks".
String eventText(HandEvent e, String name, {bool you = false}) {
  final s = you ? '' : 's';
  final text = switch (e.kind) {
    EventKind.blind => '$name post$s ${e.added}',
    EventKind.fold => '$name fold$s',
    EventKind.check => '$name check$s',
    EventKind.call => '$name call$s ${e.added}',
    EventKind.bet => '$name bet$s ${e.to}',
    EventKind.raise => '$name raise$s to ${e.to}',
  };
  return e.allIn ? '$text, all in' : text;
}
