import 'dart:math';

import '../engine/cards.dart';
import 'solved.dart';

/// What to do before the flop. Most spots are solved with GTOpen, see
/// tool/solve_preflop.dart. Limped pots and raises from a nit have charts by
/// hand instead. Hands are named like AKs, AKo and AA.

const _ranks = '23456789TJQKA';

String handName(List<int> hole) {
  final a = rankOf(hole[0]), b = rankOf(hole[1]);
  final high = max(a, b), low = min(a, b);
  return '${_ranks[high]}${_ranks[low]}'
      '${high == low ? '' : suitOf(hole[0]) == suitOf(hole[1]) ? 's' : 'o'}';
}

final _classNames = [
  for (var i = 0; i < 169; i++)
    '${_ranks[max(i ~/ 13, i % 13)]}${_ranks[min(i ~/ 13, i % 13)]}'
        '${i ~/ 13 == i % 13 ? '' : i ~/ 13 > i % 13 ? 's' : 'o'}'
];

/// The name of one of the 169 kinds of hands, see [classOf] in ranges.dart.
String nameOfClass(int hand) => _classNames[hand];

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

enum ChartKind { open, limped, vsRaise, vsReraise, cold, vsFourBet }

/// Points at one spot. Positions are indexes into [positionName].
class ChartSpot {
  const ChartSpot(this.kind, this.position,
      {this.raiser, this.opener, this.big = false});
  const ChartSpot.vsRaise(this.position, int this.raiser, {this.big = false})
      : kind = ChartKind.vsRaise,
        opener = null;

  /// After opening from [position].
  const ChartSpot.vsReraise(this.position, int this.raiser, {this.big = false})
      : kind = ChartKind.vsReraise,
        opener = null;

  final ChartKind kind;
  final int position;

  /// Who raised last. Can be [tightRaiser] for [ChartKind.vsReraise].
  final int? raiser;

  /// Who raised first for [ChartKind.cold].
  final int? opener;

  /// The first raise was to 3 big blinds instead of 2.5.
  final bool big;

  String get key => [
        big ? '3' : '2.5',
        kind.name,
        position,
        if (raiser != null) raiser,
        if (opener != null) opener,
      ].join(' ');

  bool get exists => chart != null || solvedSpots.containsKey(key);

  SolvedSpot? get solved => switch (solvedSpots[key]) {
        null => null,
        final text => _decoded[key] ??= SolvedSpot(text),
      };

  /// The ones made by hand.
  PreflopChart? get chart => switch (kind) {
        ChartKind.limped => _limped[position],
        ChartKind.vsReraise when raiser == tightRaiser => _vsTightReraise,
        _ => null,
      };
}

final _decoded = <String, SolvedSpot>{};

/// Stands in for a value that was not solved.
const noValue = -1000.0;

/// How a balanced player plays each hand in one spot, by hand class. Shares
/// are how often it calls or raises. Values are big blinds won against folding.
///
/// Saved with six characters per hand: both shares, then both values.
class SolvedSpot {
  SolvedSpot(String text) {
    var at = 0;
    int next() {
      final c = text.codeUnitAt(at++);
      return c - (c > 39 ? 34 : 33);
    }

    for (var i = 0; i < 169; i++) {
      callShare.add(next() / 50);
      raiseShare.add(next() / 50);
      for (final values in [callValue, raiseValue]) {
        final v = next() * 93 + next();
        values.add(v == 0 ? noValue : v / 100 - 25);
      }
    }
  }

  final callShare = <double>[], raiseShare = <double>[];
  final callValue = <double>[], raiseValue = <double>[];
}

String encodeSpot(List<double> callShare, List<double> raiseShare,
    List<double> callValue, List<double> raiseValue) {
  final text = StringBuffer();
  // Every printable character but the quote that ends the text.
  void put(int n) => text.writeCharCode(n + (n > 5 ? 34 : 33));
  for (var i = 0; i < 169; i++) {
    put((callShare[i] * 50).round());
    put((raiseShare[i] * 50).round());
    for (final value in [callValue[i], raiseValue[i]]) {
      final v =
          value == noValue ? 0 : ((value + 25) * 100).round().clamp(1, 8648);
      put(v ~/ 93);
      put(v % 93);
    }
  }
  return '$text';
}

class PreflopChart {
  PreflopChart(String raise, [String call = ''])
      : raise = expandHands(raise),
        call = expandHands(call).difference(expandHands(raise));

  final Set<String> raise;
  final Set<String> call;
}

const _utg = '22+ A2s+ K9s+ QTs+ J9s+ T8s+ 76s++ AJo+ KQo';
const _hijack = '22+ A2s+ K8s+ Q9s+ J9s+ T8s+ 97s+ 65s++ ATo+ KJo+ QJo';
const _cutoff = '22+ A2s+ K7s+ Q8s+ J8s+ 43s++ 53s++ A9o+ KTo+ QTo+ JTo';
const _button = '22+ A2s+ K2s+ Q3s+ J6s+ T7s+ 43s++ 53s++ 96s++ '
    'A2o+ K8o+ Q9o+ J9o+ T9o 98o';

/// One player left to beat, but out of position for the whole hand.
const _smallBlind = '22+ A2s+ K4s+ Q6s+ J7s+ T7s+ 96s+ 85s+ 75s+ 64s+ 54s '
    'A7o+ A5o K9o+ Q9o+ J9o+ T9o 98o';
const _blindsOverLimpers = '77+ A8s+ KTs+ QTs+ ATo+ KJo+';

final _limped = [
  PreflopChart(_button),
  PreflopChart(_blindsOverLimpers, _smallBlind),
  PreflopChart(_blindsOverLimpers),
  PreflopChart(_utg),
  PreflopChart(_hijack),
  PreflopChart(_cutoff),
];

/// Stands in for the raiser when a tight player raises again.
const tightRaiser = -1;

final _vsTightReraise = PreflopChart('KK+', '22+ AKs AKo');

/// How early a position acts before the flop, from 0 for UTG.
int turnOf(int position) => (position + 3) % 6;

/// Who can have raised before [position], in the order they act.
List<int> raisersBefore(int position) =>
    [for (var t = 0; t < turnOf(position); t++) (t + 3) % 6];

/// Who can raise again after an open from [position].
List<int> reraisersAfter(int position) =>
    [for (var t = turnOf(position) + 1; t < 6; t++) (t + 3) % 6];

/// The share of all starting hands in [hands].
double shareOf(Set<String> hands) =>
    hands.fold(
        0.0,
        (sum, h) => sum + (h.length == 2 ? 6 : h.endsWith('s') ? 4 : 12)) /
    1326;
