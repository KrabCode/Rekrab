import 'package:flutter/material.dart';

import '../bots/charts.dart';
import '../engine/holdem.dart';
import '../l10n.dart';
import 'canvas.dart';
import 'theme.dart';

const _callColor = Color(0xFF5B7480);

String _kindName(ChartKind kind) => switch (kind) {
      ChartKind.open => t('First in'),
      ChartKind.limped => t('Over limpers'),
      ChartKind.vsRaise => t('Facing a raise'),
      ChartKind.vsReraise => t('Facing a re-raise'),
      ChartKind.cold => t('Facing two raises'),
    };

String _rankText(double percentile) {
  final text = rankText(percentile);
  final bottom = RegExp(r'^Bottom (\d+)%$').firstMatch(text)?[1];
  return bottom == null ? text : t('Bottom {}%', [bottom]);
}

/// Table order, as indexes into [positionName].
const _positions = [3, 4, 5, 0, 1, 2];

/// The big blind is never first in, nobody raises before UTG, and two raises
/// need two players.
bool _exists(ChartKind kind, int position) => switch (kind) {
      ChartKind.open || ChartKind.vsReraise => position != 2,
      ChartKind.cold => position != 3 && position != 4,
      _ => position != 3,
    };

List<int> _raisers(ChartKind kind, int position) => switch (kind) {
      ChartKind.vsRaise => raisersBefore(position),
      ChartKind.vsReraise => reraisersAfter(position),
      _ => const [],
    };

void openChart(BuildContext context, {ChartSpot? spot, List<int>? hole}) =>
    Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => ChartScreen(
                spot: spot ?? const ChartSpot(ChartKind.open, 0),
                hand: hole == null ? null : handName(hole))));

class ChartScreen extends StatefulWidget {
  const ChartScreen({super.key, required this.spot, this.hand});

  final ChartSpot spot;

  /// The hand to outline, like AKs.
  final String? hand;

  @override
  State<ChartScreen> createState() => _ChartScreenState();
}

class _ChartScreenState extends State<ChartScreen> {
  late ChartKind _kind = widget.spot.kind;
  late int _position = widget.spot.position;
  late int _raiser = widget.spot.raiser ?? 3;
  String? _hovered;

  void _show(ChartKind kind, int position, [int? raiser]) => setState(() {
        _kind = kind;
        _position = _exists(kind, position) ? position : 0;
        if (raiser != null) _raiser = raiser;
        final raisers = _raisers(kind, _position);
        if (raisers.isNotEmpty && !raisers.contains(_raiser)) {
          _raiser = raisers.lastWhere((p) => p != tightRaiser);
        }
      });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final raisers = _raisers(_kind, _position);
    final chart = switch (_kind) {
      ChartKind.vsRaise => ChartSpot.vsRaise(_position, _raiser),
      ChartKind.vsReraise => ChartSpot.vsReraise(_position, _raiser),
      _ => ChartSpot(_kind, _position),
    }
        .chart;
    final raise = shareOf(chart.raise), call = shareOf(chart.call);
    final free = _kind == ChartKind.limped && _position == 2;
    final fold = free ? 'Check' : 'Fold';
    final shown = _hovered ?? widget.hand;
    return Scaffold(
      body: ScaledCanvas(
        child: Column(
          children: [
            Container(
              color: panel,
              height: 72,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(t('Back'))),
                  const SizedBox(width: 24),
                  Text('Preflop charts', style: text.titleMedium),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(56, 28, 56, 24),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 330,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final kind in ChartKind.values)
                            _choice(_kindName(kind), kind == _kind,
                                () => _show(kind, _position)),
                          const SizedBox(height: 12),
                          Wrap(
                            children: [
                              for (final p in _positions)
                                if (_exists(_kind, p))
                                  _choice(positionName(p), p == _position,
                                      () => _show(_kind, p)),
                            ],
                          ),
                          if (raisers.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            const Text('Raiser', style: TextStyle(color: mist)),
                            Wrap(
                              children: [
                                for (final p in raisers)
                                  _choice(
                                      p == tightRaiser
                                          ? 'Tight'
                                          : positionName(p),
                                      p == _raiser,
                                      () => _show(_kind, _position, p)),
                              ],
                            ),
                          ],
                          const SizedBox(height: 14),
                          _legend('Raise', foam, raise),
                          if (chart.call.isNotEmpty)
                            _legend('Call', _callColor, call),
                          _legend(fold, raised, 1 - raise - call),
                          const Spacer(),
                          if (shown != null) ...[
                            Text(shown,
                                style: const TextStyle(
                                    fontSize: 44,
                                    height: 1.1,
                                    fontWeight: FontWeight.w700)),
                            Text(
                              chart.raise.contains(shown)
                                  ? 'Raise'
                                  : chart.call.contains(shown)
                                      ? 'Call'
                                      : fold,
                              style: text.titleMedium,
                            ),
                            Text(_rankText(percentileOfName(shown)),
                                style: const TextStyle(color: mist)),
                          ],
                        ],
                      ),
                    ),
                    const Spacer(),
                    MouseRegion(
                      onExit: (_) => setState(() => _hovered = null),
                      child: Column(
                        children: [
                          for (var row = 12; row >= 0; row--)
                            Row(
                              children: [
                                for (var column = 12; column >= 0; column--)
                                  _cell(chart, row, column),
                              ],
                            ),
                        ],
                      ),
                    ),
                    const Spacer(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _choice(String label, bool selected, VoidCallback onPressed) =>
      TextButton(
        style: TextButton.styleFrom(
          backgroundColor: selected ? foam : null,
          foregroundColor: selected ? ink : foam,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        onPressed: onPressed,
        child: Text(label),
      );

  Widget _legend(String label, Color color, double share) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                  color: color, borderRadius: BorderRadius.circular(3)),
            ),
            const SizedBox(width: 12),
            SizedBox(width: 70, child: Text(label)),
            Text('${(share * 100).round()}%',
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      );

  /// Pairs run down the diagonal, suited hands sit above it.
  Widget _cell(PreflopChart chart, int row, int column) {
    final name = row >= column
        ? nameOfRanks(row, column, suited: row > column)
        : nameOfRanks(column, row, suited: false);
    final (color, ink_) = chart.raise.contains(name)
        ? (foam, ink)
        : chart.call.contains(name)
            ? (_callColor, foam)
            : (raised, mist);
    final mine = name == widget.hand;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = name),
      child: Container(
        width: 52,
        height: 43,
        padding: const EdgeInsets.all(1),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
            border: mine
                ? Border.all(color: crabRed, width: 3)
                : name == _hovered
                    ? Border.all(color: mist, width: 2)
                    : null,
          ),
          child: Text(name,
              style: TextStyle(
                  fontSize: 13.5,
                  height: 1,
                  color: ink_,
                  fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }
}
