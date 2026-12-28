import 'dart:math';

import 'package:flutter/material.dart';

import '../l10n.dart';
import 'theme.dart';

/// Splits the running total into runs that each start again from 0 at a
/// Rekrab. A run holds its first hand number and the total after each hand.
List<(int, List<int>)> winningRuns(List<int> nets, List<int> rekrabs) {
  final runs = [
    (0, [0])
  ];
  for (var i = 0; i <= nets.length; i++) {
    if (i > 0) runs.last.$2.add(runs.last.$2.last + nets[i - 1]);
    if (i > 0 && rekrabs.contains(i)) runs.add((i, [0]));
  }
  return runs;
}

/// Running total of every hand played, back to 0 at each Rekrab. Hover to read
/// a single hand.
class WinningsChart extends StatefulWidget {
  const WinningsChart(this.nets, {super.key, required this.rekrabs});

  /// Chips won or lost per hand, oldest first.
  final List<int> nets;

  /// Hands played at each Rekrab, marked in red.
  final List<int> rekrabs;

  @override
  State<WinningsChart> createState() => _WinningsChartState();
}

class _WinningsChartState extends State<WinningsChart> {
  int? _hovered;

  @override
  Widget build(BuildContext context) {
    final runs = winningRuns(widget.nets, widget.rekrabs);
    final last = widget.nets.length;
    final hovered = _hovered == null ? null : min(_hovered!, last);
    // On a Rekrab, hovering reads the total just before it.
    final (start, totals) = hovered == null
        ? runs.last
        : runs.firstWhere((r) => hovered < r.$1 + r.$2.length);
    final at = hovered ?? last;
    final total = totals[at - start];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(child: Text(t('Winnings'))),
            if (hovered != null && widget.rekrabs.contains(at))
              const Padding(
                padding: EdgeInsets.only(right: 12),
                child: Text('Rekrab',
                    style: TextStyle(fontSize: 13, color: crabRed)),
              ),
            Text(hovered == null ? handCount(at - start) : t('Hand {}', [at]),
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(width: 12),
            Text(signed(total),
                style: Theme.of(context).textTheme.titleMedium),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (_, box) => MouseRegion(
            onHover: (e) => setState(() => _hovered =
                (e.localPosition.dx / box.maxWidth * last)
                    .round()
                    .clamp(0, last)),
            onExit: (_) => setState(() => _hovered = null),
            child: CustomPaint(
              size: Size(box.maxWidth, 110),
              painter: _WinningsPainter(runs, last, (at, total), hovered != null),
            ),
          ),
        ),
      ],
    );
  }
}

class _WinningsPainter extends CustomPainter {
  const _WinningsPainter(this.runs, this.last, this.marked, this.hovering);

  final List<(int, List<int>)> runs;
  final int last;
  final (int, int) marked;
  final bool hovering;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 6.0;
    final all = runs.expand((r) => r.$2);
    final low = all.reduce(min), high = all.reduce(max);
    final range = max(1, high - low);
    Offset point(int hand, int total) => Offset(
        hand / max(1, last) * (size.width - inset),
        inset + (high - total) / range * (size.height - inset * 2));

    final path = Path();
    final area = Path();
    for (final (start, totals) in runs) {
      final points = [
        for (var i = 0; i < totals.length; i++) point(start + i, totals[i])
      ];
      path.addPolygon(points, false);
      area.addPolygon([...points, point(start + totals.length - 1, 0)], true);
    }

    final hairline = Paint()
      ..color = line
      ..strokeWidth = 1;
    canvas.drawPath(area, Paint()..color = foam.withValues(alpha: .08));
    canvas.drawLine(
        point(0, 0), Offset(size.width, point(0, 0).dy), hairline);
    final mark = point(marked.$1, marked.$2);
    if (hovering) {
      canvas.drawLine(
          Offset(mark.dx, 0), Offset(mark.dx, size.height), hairline);
    }
    final refills = [
      for (final (start, totals) in runs.take(runs.length - 1))
        point(start + totals.length - 1, totals.last)
    ];
    for (final p in refills) {
      canvas.drawLine(
          Offset(p.dx, 0),
          Offset(p.dx, size.height),
          Paint()
            ..color = crabRed.withValues(alpha: .55)
            ..strokeWidth = 1.5);
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = foam
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round);
    for (final p in refills) {
      canvas.drawCircle(p, 6, Paint()..color = panel);
      canvas.drawCircle(p, 4, Paint()..color = crabRed);
    }
    canvas.drawCircle(mark, 6, Paint()..color = panel);
    canvas.drawCircle(mark, 4, Paint()..color = foam);
  }

  @override
  bool shouldRepaint(_WinningsPainter old) =>
      old.marked != marked ||
      old.hovering != hovering ||
      old.last != last ||
      old.runs.length != runs.length;
}
