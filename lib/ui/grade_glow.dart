import 'dart:math';

import 'package:flutter/material.dart';

import '../bots/coach.dart';
import 'theme.dart';

/// Lights up the table in a grade's colour. The light runs around the rim from
/// the hero's seat and fades, while the panel below keeps a faint tint.
class GradeGlow extends StatefulWidget {
  const GradeGlow(this.decision,
      {super.key, required this.held, required this.table, required this.panel});

  /// A new one sets off the light.
  final Decision? decision;

  /// Whether the panel stays tinted.
  final bool held;
  final Rect table;
  final Rect panel;

  @override
  State<GradeGlow> createState() => _GradeGlowState();
}

class _GradeGlowState extends State<GradeGlow> with TickerProviderStateMixin {
  late final _pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2000), value: 1);
  late final _hold = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 400));

  /// Kept while the tint fades out.
  Grade _grade = Grade.good;

  @override
  void didUpdateWidget(GradeGlow old) {
    super.didUpdateWidget(old);
    final still = MediaQuery.disableAnimationsOf(context);
    final decision = widget.decision;
    if (decision != null && !identical(decision, old.decision)) {
      _grade = decision.grade;
      if (!still) _pulse.forward(from: 0);
    }
    if (still) {
      _hold.value = widget.held ? 1 : 0;
    } else if (widget.held != old.held) {
      widget.held ? _hold.forward() : _hold.reverse();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    _hold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
              painter: _GlowPainter(
                  _pulse, _hold, _grade, widget.table, widget.panel)),
        ),
      );
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.pulse, this.hold, this.grade, this.table, this.panel)
      : super(repaint: Listenable.merge([pulse, hold]));

  final Animation<double> pulse;
  final Animation<double> hold;
  final Grade grade;
  final Rect table;
  final Rect panel;

  @override
  void paint(Canvas canvas, Size size) {
    final color = gradeColor(grade);
    final strength = switch (grade) {
      Grade.good || Grade.close => .6,
      Grade.mistake => .8,
      Grade.blunder => 1.0,
    };
    final t = pulse.value;
    final light = strength *
        const Interval(0, .1).transform(t) *
        (1 - const Interval(.3, 1, curve: Curves.easeInOut).transform(t));

    if (light > 0) {
      final run = _rim(const Interval(0, .35, curve: Curves.easeInOutCubic)
          .transform(t));
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(0, 0, size.width, panel.top));
      canvas.drawPath(
          run,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 34
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24)
            ..color = color.withValues(alpha: .32 * light));
      canvas.drawPath(
          run,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = color.withValues(alpha: .8 * light));
      canvas.restore();
    }

    final tint = .1 * hold.value + .14 * light;
    if (tint > 0) {
      canvas.drawRect(
          panel,
          Paint()
            ..shader = RadialGradient(colors: [
              color.withValues(alpha: tint),
              color.withValues(alpha: 0),
            ]).createShader(Rect.fromCircle(
                center: panel.bottomLeft + const Offset(300, 0), radius: 560)));
      final edge = Rect.fromLTWH(panel.left, panel.top, 860, 2);
      canvas.drawRect(
          edge,
          Paint()
            ..shader = LinearGradient(colors: [
              color.withValues(alpha: min(1, tint * 4)),
              color.withValues(alpha: 0),
            ]).createShader(edge));
    }
  }

  /// The rim from the bottom middle, [share] of the way up both sides.
  Path _rim(double share) {
    final r = table.deflate(1);
    final radius = Radius.circular(r.height / 2);
    final run = Path();
    for (final side in [1, -1]) {
      final x = r.center.dx + side * (r.width - r.height) / 2;
      final half = Path()
        ..moveTo(r.center.dx, r.bottom)
        ..lineTo(x, r.bottom)
        ..arcToPoint(Offset(x, r.top), radius: radius, clockwise: side < 0)
        ..lineTo(r.center.dx, r.top);
      final metric = half.computeMetrics().single;
      run.addPath(metric.extractPath(0, metric.length * share), Offset.zero);
    }
    return run;
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.grade != grade;
}
