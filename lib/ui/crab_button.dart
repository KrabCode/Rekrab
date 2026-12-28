import 'package:flutter/material.dart';

import 'theme.dart';

/// The Rekrab button: a crab that raises its claws when it can refill you.
class CrabButton extends StatefulWidget {
  const CrabButton(
      {super.key,
      required this.caption,
      required this.onPressed,
      this.urgent = false});

  final String caption;
  final VoidCallback onPressed;

  /// Keeps the claws up, for when the hero is broke.
  final bool urgent;

  @override
  State<CrabButton> createState() => _CrabButtonState();
}

class _CrabButtonState extends State<CrabButton> {
  bool _active = false;

  @override
  Widget build(BuildContext context) {
    final up = _active || widget.urgent;
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      label: 'Rekrab, ${widget.caption}',
      excludeSemantics: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _active = v),
        onShowFocusHighlight: (v) => setState(() => _active = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) => widget.onPressed()),
        },
        child: GestureDetector(
          onTap: widget.onPressed,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(end: up ? 1 : 0),
                duration: Duration(milliseconds: still ? 0 : 180),
                curve: Curves.easeOutBack,
                builder: (_, lift, child) => CustomPaint(
                  painter: _CrabPainter(lift),
                  child: child,
                ),
                child: SizedBox(
                  width: 190,
                  height: 104,
                  child: Align(
                    alignment: const Alignment(0, .42),
                    child: const Text('Rekrab',
                        style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: Colors.white)),
                  ),
                ),
              ),
              Text(widget.caption,
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

class _CrabPainter extends CustomPainter {
  const _CrabPainter(this.lift);
  final double lift;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = crabRed;
    final limb = Paint()
      ..color = crabRed
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const middle = 95.0;

    for (final side in const [-1.0, 1.0]) {
      Offset at(double x, double y) => Offset(middle + side * x, y);
      for (var i = 0; i < 3; i++) {
        final y = 72.0 + i * 9;
        canvas.drawPath(
            Path()
              ..moveTo(at(48, y).dx, y)
              ..lineTo(at(70 - i * 5, y - 2).dx, y - 2)
              ..lineTo(at(78 - i * 7, y + 11).dx, y + 11),
            limb);
      }
      final claw = at(76, 40 - lift * 16);
      canvas.drawPath(
          Path()
            ..moveTo(at(48, 62).dx, 62)
            ..lineTo(at(70, 60).dx, 60)
            ..lineTo(claw.dx, claw.dy),
          limb);
      canvas.save();
      canvas.translate(claw.dx, claw.dy - 6);
      canvas.scale(side, 1);
      canvas.rotate(-.35 - lift * .25);
      // A round pincer with a wedge cut out of the top.
      canvas.drawPath(
          Path.combine(
              PathOperation.difference,
              Path()
                ..addOval(
                    Rect.fromCenter(center: Offset.zero, width: 27, height: 34)),
              Path()
                ..moveTo(0, 2)
                ..lineTo(-5 - lift * 3, -20)
                ..lineTo(5 + lift * 3, -20)
                ..close()),
          fill);
      canvas.restore();
      canvas.drawLine(at(15, 44), at(17, 28), limb..strokeWidth = 4);
      limb.strokeWidth = 7;
      canvas.drawCircle(at(17, 25), 7, Paint()..color = foam);
      canvas.drawCircle(at(16, 25), 3, Paint()..color = ink);
    }
    canvas.drawPath(
        Path()
          ..moveTo(35, 66)
          ..cubicTo(35, 28, 155, 28, 155, 66)
          ..cubicTo(150, 104, 40, 104, 35, 66),
        fill);
  }

  @override
  bool shouldRepaint(_CrabPainter old) => old.lift != lift;
}
