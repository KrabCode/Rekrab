import '../bots/coach.dart';
import '../bots/reads.dart';

class HandRecord {
  const HandRecord({
    required this.number,
    required this.date,
    required this.stakes,
    required this.position,
    required this.hole,
    required this.board,
    required this.net,
    required this.log,
    required this.decisions,
    this.types = const [],
  });

  final int number;
  final DateTime date;
  final String stakes;
  final String position;
  final List<int> hole;
  final List<int> board;
  final int net;
  final List<String> log;
  final List<Decision> decisions;

  /// Player types by seat, null for the hero.
  final List<PlayerType?> types;

  Grade? get worst => decisions.isEmpty
      ? null
      : decisions.map((d) => d.grade).reduce((a, b) => a.index > b.index ? a : b);

  int get _bigBlind => int.parse(stakes.split('/').last);

  /// Won or lost at least 20 big blinds.
  bool get isBig => net.abs() >= 20 * _bigBlind;

  /// One mistake gave up at least 5 big blinds, however the hand ended.
  bool get hasCostlyMistake => decisions.any((d) =>
      d.grade.index >= Grade.mistake.index && d.cost >= 5 * _bigBlind);

  bool get hasMistake => (worst?.index ?? 0) >= Grade.mistake.index;

  Map<String, dynamic> toJson() => {
        'number': number,
        'date': date.toIso8601String(),
        'stakes': stakes,
        'position': position,
        'hole': hole,
        'board': board,
        'net': net,
        'log': log,
        'types': [for (final t in types) t?.name],
        'decisions': [for (final d in decisions) d.toJson()],
      };

  static HandRecord fromJson(Map<String, dynamic> j) => HandRecord(
        number: j['number'] as int,
        date: DateTime.parse(j['date'] as String),
        stakes: j['stakes'] as String,
        position: j['position'] as String,
        hole: (j['hole'] as List).cast<int>().toList()
          ..sort((a, b) => b - a),
        board: (j['board'] as List).cast<int>(),
        net: j['net'] as int,
        log: (j['log'] as List).cast<String>(),
        types: [
          for (final t in j['types'] as List? ?? const [])
            t == null ? null : PlayerType.values.byName(t as String)
        ],
        decisions: [
          for (final d in j['decisions'] as List)
            Decision.fromJson(d as Map<String, dynamic>)
        ],
      );
}
