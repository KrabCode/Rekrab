import '../engine/holdem.dart';

/// Everything one player can legitimately see. Bots and the coach only ever
/// get this, so neither can peek at anyone's hole cards.
class TableView {
  TableView.of(HoldemHand hand, this.seat)
      : hole = List.of(hand.seats[seat].hole),
        board = List.of(hand.board),
        street = hand.street,
        pot = hand.pot,
        toCall = hand.toCall(seat),
        currentBet = hand.currentBet,
        minRaise = hand.minRaise,
        minRaiseTo = hand.minRaiseTo(seat),
        maxRaiseTo = hand.maxRaiseTo(seat),
        canRaise = hand.canRaise(seat),
        smallBlind = hand.smallBlind,
        bigBlind = hand.bigBlind,
        button = hand.button,
        events = List.of(hand.events),
        stacks = [for (final s in hand.seats) s.stack],
        bets = [for (final s in hand.seats) s.streetBet],
        opponents = [
          for (final i in hand.liveSeats)
            if (i != seat) i
        ];

  final int seat;
  final List<int> hole;
  final List<int> board;
  final Street street;
  final int pot;
  final int toCall;
  final int currentBet;
  final int minRaise;
  final int minRaiseTo;
  final int maxRaiseTo;
  final bool canRaise;
  final int smallBlind;
  final int bigBlind;
  final int button;
  final List<HandEvent> events;
  final List<int> stacks;
  final List<int> bets;
  final List<int> opponents;

  int get stack => stacks[seat];
  int get position => positionOf(seat);
  int positionOf(int s) => (s - button + stacks.length) % stacks.length;

  double get potOdds => toCall == 0 ? 0 : toCall / (pot + toCall);

  Iterable<HandEvent> get preflop =>
      events.where((e) => e.street == Street.preflop);
  int get preflopRaises => preflop.where((e) => e.isAggressive).length;
  bool get hasRaised => preflop.any((e) => e.seat == seat && e.isAggressive);
  int get limpers => preflop
      .where((e) => e.kind == EventKind.call && e.to <= bigBlind)
      .length;

  int? get lastAggressor {
    for (final e in events.reversed) {
      if (e.isAggressive) return e.seat;
    }
    return null;
  }

  /// Acts after [other] on every postflop street.
  bool inPositionTo(int other) =>
      (position + 5) % 6 > (positionOf(other) + 5) % 6;

  /// A preflop price high enough that hand odds matter more than range charts.
  bool get isBigPreflopCall =>
      preflopRaises > 0 &&
      (toCall >= stack * .25 || toCall >= bigBlind * 40);

  /// A playable copy of this spot, with [holes] standing in for the cards this
  /// player cannot see.
  HoldemHand imagine(Map<int, List<int>> holes, List<int> deck) {
    final seats = [for (final s in stacks) SeatState(s)];
    for (var i = 0; i < seats.length; i++) {
      seats[i]
        ..hole = i == seat ? hole : holes[i] ?? const []
        ..folded = i != seat && !opponents.contains(i)
        ..streetBet = bets[i];
    }
    for (final e in events) {
      seats[e.seat].totalBet += e.added;
      if (e.street == street && e.kind != EventKind.blind) {
        seats[e.seat].actedAt = e.to;
      }
    }
    return HoldemHand.midway(
      seats: seats,
      button: button,
      smallBlind: smallBlind,
      bigBlind: bigBlind,
      street: street,
      currentBet: currentBet,
      minRaise: minRaise,
      toAct: seat,
      board: board,
      events: events,
      deck: deck,
    );
  }

  /// Raises by [fraction] of the pot as it would be after calling.
  int potRaiseTo(double fraction) =>
      clampRaise(currentBet + ((pot + toCall) * fraction).round());

  int clampRaise(int to) => to.clamp(minRaiseTo, maxRaiseTo);
}
