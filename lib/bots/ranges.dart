import 'dart:math';

import '../engine/cards.dart';

/// How good a starting hand is, as the share of all hands that beat it:
/// aces are close to 0 and seven-deuce close to 1.
double percentileOf(List<int> hole) => _percentiles[_key(hole[0], hole[1])];

final List<double> _percentiles = _buildPercentiles();

int _key(int a, int b) {
  final ra = rankOf(a), rb = rankOf(b);
  final hi = max(ra, rb), lo = min(ra, rb);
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

/// Opening ranges are indexed by position: BTN, SB, BB, UTG, HJ, CO.
class PreflopRanges {
  const PreflopRanges({
    required this.open,
    required this.threeBet,
    required this.callOpen,
    required this.defendBigBlind,
    required this.fourBet,
    required this.callThreeBet,
  });

  final List<double> open;
  final double threeBet;
  final double callOpen;
  final double defendBigBlind;
  final double fourBet;
  final double callThreeBet;

  double continueVsOpen(int position) =>
      position == 2 ? defendBigBlind : callOpen;
}

const solidRanges = PreflopRanges(
  open: [.46, .40, .25, .17, .20, .28],
  threeBet: .05,
  callOpen: .17,
  defendBigBlind: .36,
  fourBet: .025,
  callThreeBet: .085,
);

const looseRanges = PreflopRanges(
  open: [.58, .48, .34, .23, .27, .37],
  threeBet: .08,
  callOpen: .21,
  defendBigBlind: .43,
  fourBet: .035,
  callThreeBet: .11,
);

const tightRanges = PreflopRanges(
  open: [.30, .24, .12, .13, .16, .21],
  threeBet: .03,
  callOpen: .14,
  defendBigBlind: .24,
  fourBet: .012,
  callThreeBet: .05,
);
