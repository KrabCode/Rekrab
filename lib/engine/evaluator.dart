const highCard = 0;
const pair = 1;
const twoPair = 2;
const trips = 3;
const straight = 4;
const flush = 5;
const fullHouse = 6;
const quads = 7;
const straightFlush = 8;

int categoryOf(int score) => score >> 20;

/// Scores the best five-card hand out of 2 to 7 cards, which can come in two
/// lists. Higher wins, equal ties.
/// Layout: category in the top bits, then up to five 4-bit ranks.
int evaluate(List<int> cards, [List<int> more = const []]) {
  var once = 0, twice = 0, thrice = 0, four = 0;
  var s0 = 0, s1 = 0, s2 = 0, s3 = 0;
  final first = cards.length, all = first + more.length;
  for (var i = 0; i < all; i++) {
    final card = i < first ? cards[i] : more[i - first];
    final bit = 1 << (card >> 2);
    four |= thrice & bit;
    thrice |= twice & bit;
    twice |= once & bit;
    once |= bit;
    switch (card & 3) {
      case 0:
        s0 |= bit;
      case 1:
        s1 |= bit;
      case 2:
        s2 |= bit;
      default:
        s3 |= bit;
    }
  }

  var flushMask = 0;
  if (_count(s0) >= 5) flushMask = s0;
  if (_count(s1) >= 5) flushMask = s1;
  if (_count(s2) >= 5) flushMask = s2;
  if (_count(s3) >= 5) flushMask = s3;

  if (flushMask != 0) {
    final high = _straightHigh(flushMask);
    if (high >= 0) return _score(straightFlush, high, 1, 0, 0);
  }
  if (four != 0) {
    final q = _top(four);
    return _score(quads, q, 1, once & ~(1 << q), 1);
  }
  if (thrice != 0) {
    final t = _top(thrice);
    final rest = twice & ~(1 << t);
    if (rest != 0) return _score(fullHouse, t << 4 | _top(rest), 2, 0, 0);
  }
  if (flushMask != 0) return _score(flush, 0, 0, flushMask, 5);
  final high = _straightHigh(once);
  if (high >= 0) return _score(straight, high, 1, 0, 0);
  if (thrice != 0) {
    final t = _top(thrice);
    return _score(trips, t, 1, once & ~(1 << t), 2);
  }
  if (twice != 0) {
    final p = _top(twice);
    final rest = twice & ~(1 << p);
    if (rest != 0) {
      final q = _top(rest);
      return _score(
          twoPair, p << 4 | q, 2, once & ~(1 << p) & ~(1 << q), 1);
    }
    return _score(pair, p, 1, once & ~(1 << p), 3);
  }
  return _score(highCard, 0, 0, once, 5);
}

int _score(int category, int lead, int leadCount, int kickers, int count) {
  var ranks = lead;
  var used = leadCount;
  for (var i = 0; i < count && kickers != 0; i++) {
    final k = _top(kickers);
    kickers &= ~(1 << k);
    ranks = ranks << 4 | k;
    used++;
  }
  return category << 20 | ranks << (4 * (5 - used));
}

int _top(int mask) => mask.bitLength - 1;

int _count(int mask) {
  var n = 0;
  while (mask != 0) {
    mask &= mask - 1;
    n++;
  }
  return n;
}

/// Rank of the top card of the best straight, or -1.
int _straightHigh(int mask) {
  final m = mask << 1 | mask >> 12 & 1;
  final runs = m & m >> 1 & m >> 2 & m >> 3 & m >> 4;
  return runs == 0 ? -1 : _top(runs) + 3;
}

const _names = [
  'deuce', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', //
  'jack', 'queen', 'king', 'ace',
];

String _plural(int rank) => rank == 4 ? 'sixes' : '${_names[rank]}s';

/// The five cards that make the best hand, with as few hole cards as possible.
List<int> bestFive(List<int> hole, List<int> board) {
  final cards = [...board, ...hole];
  final best = evaluate(cards);
  for (var i = cards.length - 1; i > 0; i--) {
    for (var j = i - 1; j >= 0; j--) {
      final five = [
        for (final (k, card) in cards.indexed)
          if (k != i && k != j) card
      ];
      if (evaluate(five) == best) return five;
    }
  }
  return cards;
}

String describe(int score) {
  final a = score >> 16 & 15;
  final b = score >> 12 & 15;
  return switch (categoryOf(score)) {
    straightFlush => a == 12 ? 'a royal flush' : 'a straight flush, ${_names[a]} high',
    quads => 'four ${_plural(a)}',
    fullHouse => 'a full house, ${_plural(a)} over ${_plural(b)}',
    flush => 'a flush, ${_names[a]} high',
    straight => 'a straight, ${_names[a]} high',
    trips => 'three ${_plural(a)}',
    twoPair => 'two pair, ${_plural(a)} and ${_plural(b)}',
    pair => 'a pair of ${_plural(a)}',
    _ => '${_names[a]} high',
  };
}
