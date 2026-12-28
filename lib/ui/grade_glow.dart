import 'dart:math';

import 'package:flutter/material.dart';

import '../bots/coach.dart';
import 'theme.dart';

/// Lights up the table while a decision is graded. A neutral light runs around
/// the rim from the hero's seat, takes the grade's colour once it is known and
/// fades, while the panel below keeps a faint tint.
class GradeGlow extends StatefulWidget {
  const GradeGlow(this.decision,
      {super.key,
      required this.grading,
      required this.held,
      required this.table,
      required this.panel});

  /// A new one gives the light its colour.
  final Decision? decision;

  /// Starts the light, which then waits for the grade.
  final bool grading;

  /// Whether the panel stays tinted.
  final bool held;
  final Rect table;
  final Rect panel;

  @override
  State<GradeGlow> createState() => _GradeGlowState();
}

/// Null is still being graded.
(Color, double) _toneOf(Grade? grade) => (
      grade == null ? mist : gradeColor(grade),
      switch (grade) {
        null || Grade.good || Grade.close => .6,
        Grade.mistake => .8,
        Grade.blunder => 1.0,
      }
    );

class _GradeGlowState extends State<GradeGlow> with TickerProviderStateMixin {
  late final _run = _controller(700)
    ..addStatusListener((_) => _fadeWhenDone());
  late final _fade = _controller(1500)..value = 1;
  late final _change = _controller(300);
  late final _hold = _controller(400);

  /// Lit up without a grade yet.
  bool _waiting = false;
  var _from = _toneOf(null);
  var _to = _toneOf(null);

  AnimationController _controller(int ms) => AnimationController(
      vsync: this, duration: Duration(milliseconds: ms));

  (Color, double) get _tone => (
        Color.lerp(_from.$1, _to.$1, _change.value)!,
        _from.$2 + (_to.$2 - _from.$2) * _change.value
      );

  void _light() {
    _fade.value = 0;
    _run.forward(from: 0);
  }

  void _turn(Grade? grade) {
    _from = _tone;
    _to = _toneOf(grade);
    _change.forward(from: 0);
  }

  void _fadeWhenDone() {
    if (!_waiting && _run.isCompleted && _fade.value == 0) _fade.forward();
  }

  @override
  void didUpdateWidget(GradeGlow old) {
    super.didUpdateWidget(old);
    final decision = widget.decision;
    final graded = decision != null && !identical(decision, old.decision);
    if (MediaQuery.disableAnimationsOf(context)) {
      if (graded) _from = _to = _toneOf(decision.grade);
      _hold.value = widget.held ? 1 : 0;
      return;
    }
    if (graded) {
      if (!_waiting) _light();
      _waiting = false;
      _turn(decision.grade);
    } else if (widget.grading && !old.grading) {
      _waiting = true;
      _light();
      _turn(null);
    } else if (!widget.grading) {
      _waiting = false;
    }
    _fadeWhenDone();
    if (widget.held != old.held) {
      widget.held ? _hold.forward() : _hold.reverse();
    }
  }

  @override
  void dispose() {
    for (final c in [_run, _fade, _change, _hold]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(painter: _GlowPainter(this)),
        ),
      );
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.glow)
      : super(
            repaint: Listenable.merge(
                [glow._run, glow._fade, glow._change, glow._hold]));

  final _GradeGlowState glow;

  @override
  void paint(Canvas canvas, Size size) {
    final panel = glow.widget.panel;
    final (color, strength) = glow._tone;
    final t = glow._run.value;
    final light = strength *
        const Interval(0, .3).transform(t) *
        (1 - Curves.easeInOut.transform(glow._fade.value));

    if (light > 0) {
      final run = _rim(Curves.easeInOutCubic.transform(t));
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

    final tint = .1 * glow._hold.value + .14 * light;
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
    final r = glow.widget.table.deflate(1);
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
  bool shouldRepaint(_GlowPainter old) => true;
}
