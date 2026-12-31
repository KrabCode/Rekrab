import '../bots/coach.dart';
import '../bots/reads.dart';
import '../engine/evaluator.dart';
import '../engine/holdem.dart';
import '../l10n.dart';
import 'game.dart' show seatOf;
import 'hand_record.dart';

/// Bankrolls to reach.
const bankrollTargets = [
  2000, 5000, 10000, 25000, 50000, 100000, 250000, 500000, 1000000, //
];

String targetText(int target) =>
    target < 1000000 ? '${target ~/ 1000}k' : '${target ~/ 1000000}m';

String targetTitle(int target) => t('Reached {} chips', [targetText(target)]);

/// The targets that going from one best to the other reaches.
List<int> reached(int before, int after) => [
      for (final target in bankrollTargets)
        if (before < target && after >= target) target
    ];

/// Things to have done once, wise or not. Saved by name.
enum Feat {
  bluffedStation('Bluffed a Station'),
  caughtLag('Caught a LAG bluffing'),
  paidNit('Paid off a Nit'),
  wonBlunder('Won 500 chips with a blunder'),
  allWrong('Won with only mistakes'),
  manyBlunders('Made three blunders in one hand'),
  goodIdea('Lost 1000 chips on a good idea'),
  greatIdea('Lost 5000 chips on a good idea'),
  sevenTwo('Won with 72'),
  threeTwo('Won with 32'),
  crackedAces('Cracked aces'),
  lostAces('Lost with aces'),
  foldedAces('Folded aces before the flop'),
  lonelyAces('Raised aces and everyone folded'),
  lostFullHouse('Lost with a full house'),
  quadsMade('Won with four of a kind'),
  straightFlushMade('Won with a straight flush'),
  broke('Lost everything');

  const Feat(this.title);
  final String title;
}

const _ace = 12, _seven = 5, _three = 1, _two = 0;

/// What the hero did in a hand, once it is graded.
Set<Feat> featsOf(HandRecord hand) {
  final log = hand.log;
  if (log.last.endsWith('left the table')) return const {};
  final shown = hand.shown;
  final winners = {
    for (final line in log)
      if (line.contains(' wins ')) line.split(' ').first
  };
  // Sharing a pot, or only taking one on the side, is not winning.
  final won = winners.length == 1 && winners.single == 'Hero' && hand.net > 0;
  final lost = !winners.contains('Hero') && hand.net < 0;
  final ranks = [for (final card in hand.hole) card >> 2];
  bool pairOf(List<int> hole, int rank) => hole.every((c) => c >> 2 == rank);
  final aces = pairOf(hand.hole, _ace);
  final flop = log.indexWhere((line) => line.startsWith('Flop'));
  final early = flop < 0 ? log : log.take(flop);
  final raises = [
    for (final line in log)
      if (line.contains(' raises to ')) line.split(' ').first
  ];
  final showed = shown.containsKey('Hero');
  final made =
      showed ? categoryOf(evaluate(hand.hole, hand.board)) : highCard;
  int blunders() =>
      hand.decisions.where((d) => d.grade == Grade.blunder).length;

  final sound = lost && hand.decisions.isNotEmpty && !hand.hasMistake;

  /// The only one the hero called on the river, and showed down against.
  PlayerType? called() {
    final last = log.lastIndexWhere((line) => line.startsWith('Hero calls'));
    final river = log.indexWhere((line) => line.startsWith('River'));
    if (river < 0 || last < river || shown.length != 2) return null;
    if (!showed) return null;
    return _typeOf(hand, shown.keys.firstWhere((name) => name != 'Hero'));
  }

  final villains = [
    for (final e in shown.entries)
      if (e.key != 'Hero') e.value
  ];
  return {
    if (won && shown.isEmpty && _bluffed(hand)) Feat.bluffedStation,
    if (won &&
        called() == PlayerType.lag &&
        _nothing(villains.single, hand.board))
      Feat.caughtLag,
    if (lost && called() == PlayerType.nit) Feat.paidNit,
    if (won && hand.net >= 500 && blunders() > 0) Feat.wonBlunder,
    if (won &&
        hand.decisions.any((d) => d.street == Street.river) &&
        hand.decisions.every((d) => d.grade.index >= Grade.mistake.index))
      Feat.allWrong,
    if (blunders() >= 3) Feat.manyBlunders,
    if (sound && hand.net <= -1000) Feat.goodIdea,
    if (sound && hand.net <= -5000) Feat.greatIdea,
    if (won && ranks.contains(_seven) && ranks.contains(_two)) Feat.sevenTwo,
    if (won && ranks.contains(_three) && ranks.contains(_two)) Feat.threeTwo,
    if (won && showed && villains.any((hole) => pairOf(hole, _ace)))
      Feat.crackedAces,
    if (lost && aces) Feat.lostAces,
    if (aces && early.any((line) => line == 'Hero folds')) Feat.foldedAces,
    if (won && aces && flop < 0 && raises.length == 1 && raises.single == 'Hero')
      Feat.lonelyAces,
    if (lost && made == fullHouse) Feat.lostFullHouse,
    if (won && made == quads) Feat.quadsMade,
    if (won && made == straightFlush) Feat.straightFlushMade,
  };
}

PlayerType? _typeOf(HandRecord hand, String name) {
  final seat = seatOf(name);
  return seat < 0 ? null : hand.types.elementAtOrNull(seat);
}

/// Whether a bet after the flop with nothing made a station fold last.
bool _bluffed(HandRecord hand) {
  final log = hand.log;
  final bet = log.lastIndexWhere((line) =>
      line.startsWith('Hero bets') || line.startsWith('Hero raises'));
  if (bet < 0 || !log.take(bet).any((line) => line.startsWith('Flop'))) {
    return false;
  }
  final folds = [
    for (final line in log.skip(bet))
      if (line.endsWith(' folds')) line.split(' ').first
  ];
  if (folds.isEmpty || _typeOf(hand, folds.last) != PlayerType.station) {
    return false;
  }
  // Only what was on the table when the bet went in.
  final streets = log
      .take(bet)
      .where((line) => line.startsWith(RegExp('Flop|Turn|River')))
      .length;
  final board = hand.board.take(streets + 2).toList();
  return _nothing(hand.hole, board);
}

/// Whether the hole cards add no more than a kicker to the board.
bool _nothing(List<int> hole, List<int> board) {
  final mine = evaluate(hole, board);
  final category = categoryOf(mine);
  final kickers = switch (category) {
    highCard => 20,
    twoPair || fullHouse => 12,
    flush => 0,
    _ => 16,
  };
  return mine >> kickers == evaluate(board) >> kickers;
}
