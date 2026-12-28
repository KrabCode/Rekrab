import 'dart:math';

import 'package:flutter/material.dart';

import 'theme.dart';

/// Running total of every hand played. Hover to read a single hand.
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
    final totals = [0];
    for (final net in widget.nets) {
      totals.add(totals.last + net);
    }
    final at = min(_hovered ?? totals.length - 1, totals.length - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            const Expanded(child: Text('Winnings')),
            if (_hovered != null && widget.rekrabs.contains(at))
              const Padding(
                padding: EdgeInsets.only(right: 12),
                child: Text('Rekrab',
                    style: TextStyle(fontSize: 13, color: crabRed)),
              ),
            Text(_hovered == null ? handCount(at) : 'Hand $at',
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(width: 12),
            Text(signed(totals[at]),
                style: Theme.of(context).textTheme.titleMedium),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (_, box) => MouseRegion(
            onHover: (e) => setState(() => _hovered =
                (e.localPosition.dx / box.maxWidth * (totals.length - 1))
                    .round()
                    .clamp(0, totals.length - 1)),
            onExit: (_) => setState(() => _hovered = null),
            child: CustomPaint(
              size: Size(box.maxWidth, 110),
              painter: _WinningsPainter(
                  totals, List.of(widget.rekrabs), at, _hovered != null),
            ),
          ),
        ),
      ],
    );
  }
}

class _WinningsPainter extends CustomPainter {
  const _WinningsPainter(
      this.totals, this.rekrabs, this.marked, this.hovering);

  final List<int> totals;
  final List<int> rekrabs;
  final int marked;
  final bool hovering;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 6.0;
    final low = totals.reduce(min), high = totals.reduce(max);
    final range = max(1, high - low);
    double y(num total) =>
        inset + (high - total) / range * (size.height - inset * 2);
    Offset point(int i) =>
        Offset(i / max(1, totals.length - 1) * (size.width - inset), y(totals[i]));

    final path = Path()..moveTo(point(0).dx, point(0).dy);
    for (var i = 1; i < totals.length; i++) {
      path.lineTo(point(i).dx, point(i).dy);
    }
    final area = Path.from(path)
      ..lineTo(point(totals.length - 1).dx, y(0))
      ..lineTo(0, y(0))
      ..close();

    final hairline = Paint()
      ..color = line
      ..strokeWidth = 1;
    canvas.drawPath(area, Paint()..color = foam.withValues(alpha: .08));
    canvas.drawLine(Offset(0, y(0)), Offset(size.width, y(0)), hairline);
    final mark = point(marked);
    if (hovering) {
      canvas.drawLine(
          Offset(mark.dx, 0), Offset(mark.dx, size.height), hairline);
    }
    final refills = rekrabs.where((i) => i < totals.length).map(point);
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
      old.rekrabs.length != rekrabs.length ||
      old.totals.length != totals.length ||
      old.totals.last != totals.last;
}
