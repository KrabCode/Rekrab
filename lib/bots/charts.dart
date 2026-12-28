import 'dart:math';

import '../engine/cards.dart';
import 'ranges.dart';

/// Preflop charts that start from "The Course" by Ed Miller, adjusted to
/// published six-max ranges. tool/hand_values.dart plays hands out against the
/// bots to check the calls. Hands are named like AKs, AKo and AA.

const _ranks = '23456789TJQKA';

String handName(List<int> hole) {
  final a = rankOf(hole[0]), b = rankOf(hole[1]);
  return nameOfRanks(max(a, b), min(a, b),
      suited: suitOf(hole[0]) == suitOf(hole[1]));
}

/// Ranks count from 0 for a deuce to 12 for an ace.
String nameOfRanks(int high, int low, {required bool suited}) =>
    '${_ranks[high]}${_ranks[low]}'
    '${high == low ? '' : suited ? 's' : 'o'}';

/// How a hand ranks among all starting hands. See [percentileOf].
double percentileOfName(String name) {
  final high = _ranks.indexOf(name[0]), low = _ranks.indexOf(name[1]);
  return percentileOf([high * 4, low * 4 + (name.endsWith('s') ? 0 : 1)]);
}

String rankText(double percentile) => percentile <= .5
    ? 'Top ${max(1, (percentile * 100).round())}%'
    : 'Bottom ${max(1, ((1 - percentile) * 100).round())}%';

/// Expands notation. 77+ is every pair from sevens, KTs+ raises the kicker,
/// and 76s++ moves both cards up together.
Set<String> expandHands(String notation) => {
      for (final part in notation.split(' '))
        if (part.isNotEmpty) ..._expand(part),
    };

Iterable<String> _expand(String part) sync* {
  final hand = part.replaceAll('+', '');
  final high = _ranks.indexOf(hand[0]), low = _ranks.indexOf(hand[1]);
  final suit = hand.substring(2);
  if (part == hand) {
    yield hand;
  } else if (high == low) {
    for (var r = low; r < 13; r++) {
      yield _ranks[r] * 2;
    }
  } else if (part.endsWith('++')) {
    for (var up = 0; high + up < 13; up++) {
      yield '${_ranks[high + up]}${_ranks[low + up]}$suit';
    }
  } else {
    for (var r = low; r < high; r++) {
      yield '${_ranks[high]}${_ranks[r]}$suit';
    }
  }
}

enum ChartKind { open, limped, vsRaise, vsReraise, cold }

/// Points at one chart. Positions are indexes into [positionName].
class ChartSpot {
  const ChartSpot(this.kind, this.position) : raiser = null;
  const ChartSpot.vsRaise(this.position, int this.raiser)
      : kind = ChartKind.vsRaise;

  /// After opening from [position].
  const ChartSpot.vsReraise(this.position, int this.raiser)
      : kind = ChartKind.vsReraise;

  final ChartKind kind;
  final int position;

  /// Who raised first for [ChartKind.vsRaise], or raised again for
  /// [ChartKind.vsReraise], where it can be [tightRaiser].
  final int? raiser;

  PreflopChart get chart => switch (kind) {
        ChartKind.open => _open[position],
        ChartKind.limped => _limped[position],
        ChartKind.vsRaise => _vsRaise[position]![raiser]!,
        ChartKind.vsReraise => _vsReraise[position]![raiser]!,
        ChartKind.cold => _coldChart,
      };
}

class PreflopChart {
  PreflopChart(String raise, [String call = ''])
      : raise = expandHands(raise),
        call = expandHands(call).difference(expandHands(raise));

  final Set<String> raise;
  final Set<String> call;
}

// First in, sized like published 100 big blind six-max ranges.
const _utg = '22+ A2s+ K9s+ QTs+ J9s+ T8s+ 76s++ AJo+ KQo';
const _hijack = '22+ A2s+ K8s+ Q9s+ J9s+ T8s+ 97s+ 65s++ ATo+ KJo+ QJo';
const _cutoff = '22+ A2s+ K7s+ Q8s+ J8s+ 43s++ 53s++ A9o+ KTo+ QTo+ JTo';
const _button = '22+ A2s+ K2s+ Q3s+ J6s+ T7s+ 43s++ 53s++ 96s++ '
    'A2o+ K8o+ Q9o+ J9o+ T9o 98o';

/// One player left to beat, but out of position for the whole hand.
const _smallBlind = '22+ A2s+ K4s+ Q6s+ J7s+ T7s+ 96s+ 85s+ 75s+ 64s+ 54s '
    'A7o+ A5o K9o+ Q9o+ J9o+ T9o 98o';
const _blindsOverLimpers = '77+ A8s+ KTs+ QTs+ ATo+ KJo+';

final _open = [
  PreflopChart(_button),
  PreflopChart(_smallBlind),
  PreflopChart(''),
  PreflopChart(_utg),
  PreflopChart(_hijack),
  PreflopChart(_cutoff),
];

final _limped = [
  _open[0],
  PreflopChart(_blindsOverLimpers, _smallBlind),
  PreflopChart(_blindsOverLimpers),
  ..._open.skip(3),
];

const _vsUtgCall = '22+ ATs+ KTs+ QTs+ 65s++ AQo+';

/// By position, then by the position of the raiser.
final _vsRaise = {
  4: {3: PreflopChart('KK+ A5s', '22+ ATs+ KJs+ QTs+ JTs T9s 98s AQo+')},
  5: {
    3: PreflopChart('KK+ A5s', _vsUtgCall),
    4: PreflopChart('QQ+ AKs A5s A4s AKo',
        '22+ ATs+ KTs+ QTs+ 65s++ AJo+ KQo'),
  },
  0: {
    3: PreflopChart('KK+ A5s', _vsUtgCall),
    4: PreflopChart('QQ+ AKs A5s A4s AKo',
        '22+ A9s+ KTs+ QTs+ J9s+ 65s++ AJo+ KQo'),
    5: PreflopChart('TT+ AKs A5s A4s A3s A2s K8s 76s 65s 54s AQo+',
        '22+ A6s+ K9s+ Q9s+ J9s+ T8s+ 97s+ 87s ATo+ KJo+ QJo'),
  },
  1: {
    3: PreflopChart('KK+ A5s', '22+ AJs+ KQs JTs T9s AQo+'),
    4: PreflopChart('QQ+ AKs A5s AKo', '22+ AJs+ KJs+ QJs JTs T9s AQo+'),
    5: PreflopChart('TT+ AKs ATs A5s A4s A3s A2s KTs 76s AQo+',
        '22+ AJs+ KJs+ QTs+ JTs T9s 98s 87s AJo+ KQo'),
    0: PreflopChart(
        'TT+ AKs A9s A5s A4s A3s A2s K9s Q9s J9s T8s 97s 65s AQo+',
        '22+ A8s+ KTs+ QTs+ JTs T9s 98s 87s 76s ATo+ KJo+ QJo'),
  },
  2: {
    3: PreflopChart(
        'KK+ AKs A5s A4s',
        '22+ A2s+ K6s+ Q8s+ J8s+ T8s+ 97s+ 86s+ 75s+ 64s+ 43s++ '
            'ATo+ KJo+ QJo'),
    4: PreflopChart(
        'QQ+ AKs A5s A4s AKo',
        '22+ A2s+ K4s+ Q7s+ J8s+ T7s+ 96s+ 85s+ 75s+ 64s+ 53s+ 43s++ '
            'ATo+ KTo+ QTo+ JTo'),
    5: PreflopChart(
        'TT+ AKs A5s A4s K7s K6s Q8s J8s T7s 86s 76s 65s AQo+',
        '22+ A2s+ K2s+ Q4s+ J7s+ T6s+ 96s+ 85s+ 74s+ 63s+ 53s+ 43s++ '
            'A8o+ A5o K9o+ QTo+ JTo T9o'),
    0: PreflopChart(
        'TT+ AJs+ A5s A4s A3s A2s KQs K6s K5s T8s 97s 86s 75s AQo+',
        '22+ A2s+ K2s+ Q2s+ J4s+ T6s+ 95s+ 84s+ 74s+ 63s+ 53s+ 43s++ '
            'A2o+ K7o+ Q8o+ J8o+ T8o+ 97o+ 87o'),
    1: PreflopChart(
        'TT+ AJs+ A5s A4s A3s A2s KQs K5s K4s Q5s J7s T7s 86s 75s AQo+',
        '22+ A2s+ K2s+ Q2s+ J2s+ T4s+ 95s+ 84s+ 74s+ 63s+ 53s+ 43s++ '
            'A2o+ K6o+ Q7o+ J8o+ T8o+ 97o+ 87o 76o'),
  },
};

/// Stands in for the raiser when a tight player raises again.
const tightRaiser = -1;

/// By the position that opened, then by who raised again. Starts from
/// PokerStrategy, whose ranges against a 3-bet are listed the same way.
final _vsReraise = {
  3: {
    for (final p in [4, 5, 0])
      p: PreflopChart('KK+ AKs AKo', '22+ AJs+ A5s KJs+'),
    1: PreflopChart('KK+ AKs AKo', '22+ ATs+ A5s KJs+ AQo'),
    2: PreflopChart('KK+ AKs AKo', '22+ ATs+ A5s KTs+ QJs JTs AQo'),
    tightRaiser: _vsTightReraise,
  },
  4: {
    for (final p in [5, 0])
      p: PreflopChart('QQ+ AKs A5s AKo', '22+ ATs+ KJs+ QJs'),
    for (final p in [1, 2])
      p: PreflopChart('QQ+ AKs A5s AKo', '22+ ATs+ KTs+ QJs JTs AQo'),
    tightRaiser: _vsTightReraise,
  },
  5: {
    0: PreflopChart('QQ+ AKs A5s A4s AKo', '22+ ATs+ KTs+ QJs JTs AQo'),
    for (final p in [1, 2])
      p: PreflopChart('QQ+ AKs A5s A4s AKo',
          '22+ ATs+ K9s+ QTs+ JTs T9s 98s 87s AJo+'),
    tightRaiser: _vsTightReraise,
  },
  0: {
    for (final p in [1, 2])
      p: PreflopChart('JJ+ AKs A5s A4s AKo',
          '22+ ATs+ A3s A2s K9s+ QTs+ J9s+ T8s+ 97s+ 87s 76s 65s AJo+'),
    tightRaiser: _vsTightReraise,
  },
  1: {
    2: PreflopChart('JJ+ AKs A5s A4s AKo',
        '22+ AJs+ KJs+ QJs JTs T9s 98s AQo'),
    tightRaiser: _vsTightReraise,
  },
};
final _vsTightReraise = PreflopChart('KK+', '22+ AKs AKo');

/// Facing a raise and a re-raise with nothing in the pot but a blind.
final _coldChart = PreflopChart('QQ+ AKs A5s AKo', '22+ AQs');

/// The raisers there is a chart for, from the tightest to the loosest.
List<int> raisersBefore(int position) => [...?_vsRaise[position]?.keys];

/// The same for those who can raise again after an open from [position].
List<int> reraisersAfter(int position) => [...?_vsReraise[position]?.keys];

/// The share of all starting hands in [hands].
double shareOf(Set<String> hands) =>
    hands.fold(
        0.0,
        (sum, h) => sum + (h.length == 2 ? 6 : h.endsWith('s') ? 4 : 12)) /
    1326;
