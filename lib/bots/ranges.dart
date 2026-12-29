import 'dart:math';

import '../engine/cards.dart';

/// How good a starting hand is, as the share of all hands that beat it:
/// aces are close to 0 and seven-deuce close to 1.
double percentileOf(List<int> hole) => _percentiles[classOf(hole)];

double percentileOfClass(int hand) => _percentiles[hand];

/// One of the 169 kinds of starting hands.
int classOf(List<int> hole) => classOfCards(hole[0], hole[1]);

final List<double> _percentiles = _buildPercentiles();

/// Every way to hold each of the 169 kinds of hands.
final List<List<List<int>>> handsOfClass = () {
  final hands = [for (var i = 0; i < 169; i++) <List<int>>[]];
  for (var a = 0; a < 52; a++) {
    for (var b = 0; b < a; b++) {
      hands[classOfCards(a, b)].add(List.unmodifiable([a, b]));
    }
  }
  return hands;
}();

/// All 1326 hands, best first.
final List<List<int>> handsByStrength = [
  for (final hands in handsOfClass) ...hands
]..sort((x, y) => percentileOf(x).compareTo(percentileOf(y)));

int classOfCards(int a, int b) {
  final ra = rankOf(a), rb = rankOf(b);
  final hi = ra > rb ? ra : rb, lo = ra > rb ? rb : ra;
  return suitOf(a) == suitOf(b) ? hi * 13 + lo : lo * 13 + hi;
}

List<double> _buildPercentiles() {
  final hands = <(int key, double score, int combos)>[];
  for (var hi = 0; hi < 13; hi++) {
    for (var lo = 0; lo <= hi; lo++) {
      hands.add((lo * 13 + hi, _score(hi, lo, false), hi == lo ? 6 : 12));
      if (hi != lo) hands.add((hi * 13 + lo, _score(hi, lo, true), 4));
    }
  }
  hands.sort((a, b) => b.$2.compareTo(a.$2));
  final result = List.filled(169, 0.0);
  var seen = 0;
  for (final (key, _, combos) in hands) {
    seen += combos;
    result[key] = seen / 1326;
  }
  return result;
}

/// The Chen formula without rounding, ties broken by raw card strength.
double _score(int hi, int lo, bool suited) {
  double points(int rank) => switch (rank) {
        12 => 10,
        11 => 8,
        10 => 7,
        9 => 6,
        _ => (rank + 2) / 2,
      };
  final tieBreak = (hi * 13 + lo) / 1000;
  if (hi == lo) return max(5, points(hi) * 2) + tieBreak;
  final gap = hi - lo - 1;
  var score = points(hi) - const [0, 1, 2, 4, 5][min(gap, 4)];
  if (suited) score += 2;
  if (gap < 2 && hi < 10) score += 1;
  return score + tieBreak;
}

/// Lists are indexed by position: BTN, SB, BB, UTG, HJ, CO. For [callOpen] and
/// [defendBigBlind] that is the position of the raiser.
class PreflopRanges {
  const PreflopRanges({
    required this.open,
    required this.threeBet,
    required this.callOpen,
    required this.defendBigBlind,
    required this.fourBet,
    required this.callThreeBet,
    required this.keepOpen,
    required this.keepThreeBet,
  });

  final List<double> open;
  final double threeBet;
  final List<double> callOpen;
  final List<double> defendBigBlind;
  final double fourBet;

  /// Calling a re-raise without having raised first.
  final double callThreeBet;

  /// The share of the opening range that carries on against a re-raise.
  final double keepOpen;

  /// The hands that carry on against a 4-bet after re-raising.
  final double keepThreeBet;

  /// [size] is the raise in big blinds. Big ones get called less.
  double continueVsOpen(int position, int raiser, double size) =>
      (position == 2 ? defendBigBlind : callOpen)[raiser] * min(1, 3.5 / size);

  double continueVsThreeBet(int position, {required bool opened}) =>
      opened ? open[position] * keepOpen : callThreeBet;
}

const solidRanges = PreflopRanges(
  open: [.46, .40, .25, .17, .20, .28],
  threeBet: .05,
  callOpen: [.21, .21, .17, .17, .17, .20],
  defendBigBlind: [.56, .55, .36, .36, .40, .46],
  fourBet: .025,
  callThreeBet: .085,
  keepOpen: .5,
  keepThreeBet: .038,
);

const looseRanges = PreflopRanges(
  open: [.58, .48, .34, .23, .27, .37],
  threeBet: .08,
  callOpen: [.26, .26, .21, .21, .21, .24],
  defendBigBlind: [.64, .63, .43, .43, .47, .54],
  fourBet: .035,
  callThreeBet: .11,
  keepOpen: .5,
  keepThreeBet: .068,
);

const tightRanges = PreflopRanges(
  open: [.30, .24, .12, .13, .16, .21],
  threeBet: .03,
  callOpen: [.16, .16, .14, .14, .14, .15],
  defendBigBlind: [.40, .39, .24, .24, .27, .32],
  fourBet: .012,
  callThreeBet: .05,
  keepOpen: .4,
  keepThreeBet: .035,
);
