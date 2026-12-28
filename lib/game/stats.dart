import '../bots/coach.dart';
import '../bots/reads.dart';
import '../engine/holdem.dart';
import 'hand_record.dart';

/// What went wrong in a mistake or a blunder.
enum Leak {
  preflopLoose('Too loose preflop'),
  preflopRaise('Bad raise preflop'),
  badCall('Bad call'),
  badBet('Bad bet'),
  wrongSize('Wrong size'),
  missedBet('Missed bet'),
  badFold('Bad fold'),
  preflopPassive('Missed raise preflop'),
  preflopTight('Too tight preflop');

  const Leak(this.label);
  final String label;
}

Move _moveOf(String label) => switch (label.split(' ').first) {
      'Fold' => Move.fold,
      'Check' || 'Call' => Move.call,
      _ => Move.raise,
    };

Leak? leakOf(Decision d) {
  if (d.grade.index < Grade.mistake.index) return null;
  final preflop = d.street == Street.preflop;
  return switch ((_moveOf(d.chosen), _moveOf(d.best))) {
    (Move.fold, _) => preflop ? Leak.preflopTight : Leak.badFold,
    (Move.raise, Move.raise) => Leak.wrongSize,
    (_, Move.fold) when preflop => Leak.preflopLoose,
    (Move.raise, _) => preflop ? Leak.preflopRaise : Leak.badBet,
    (_, Move.raise) => preflop ? Leak.preflopPassive : Leak.missedBet,
    _ => Leak.badCall,
  };
}

class PlayerStats {
  PlayerStats(List<HandRecord> history) {
    for (final hand in history) {
      final preflop =
          hand.decisions.where((d) => d.street == Street.preflop).toList();
      if (preflop.isNotEmpty) {
        hands++;
        if (preflop.any(_paid)) _played++;
        if (preflop.any(_raised)) _raisedFirst++;
      }
      for (final d in hand.decisions) {
        if (_raised(d)) {
          _raises++;
        } else if (_paid(d)) {
          _calls++;
        }
        if (leakOf(d) case final leak?) {
          leaks[leak]!.add(d);
        }
      }
    }
  }

  static bool _raised(Decision d) => _moveOf(d.chosen) == Move.raise;
  static bool _paid(Decision d) =>
      _raised(d) || d.chosen.startsWith('Call');

  /// Hands with a choice before the flop.
  int hands = 0;
  int _played = 0, _raisedFirst = 0, _raises = 0, _calls = 0;
  final leaks = {for (final l in Leak.values) l: <Decision>[]};

  double get vpip => hands == 0 ? 0 : _played / hands;
  double get pfr => hands == 0 ? 0 : _raisedFirst / hands;

  /// The share of raises among raises and calls.
  double get aggression =>
      _raises + _calls == 0 ? 0 : _raises / (_raises + _calls);

  /// From 0 for tight to 1 for loose, and from 0 for passive to 1 for
  /// aggressive. The middles put each of the bots in its own quadrant.
  double get looseness => _around(vpip, .30);
  double get aggressiveness => _around(aggression, .62);

  PlayerType get type => aggressiveness >= .5
      ? (looseness >= .5 ? PlayerType.lag : PlayerType.tag)
      : (looseness >= .5 ? PlayerType.station : PlayerType.nit);
}

double _around(double value, double middle) => value < middle
    ? value / middle / 2
    : .5 + (value - middle) / (1 - middle) / 2;
