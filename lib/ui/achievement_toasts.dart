import 'dart:math';

import 'package:flutter/material.dart';

import '../game/game.dart';
import 'canvas.dart';
import 'portrait.dart';
import 'theme.dart';

const _gold = [Color(0xFFFFD66B), Color(0xFFF9C23C), Color(0xFFD3883E), foam];

/// Drops in over the top bar of any screen, one after another. Clicks go
/// through it.
class AchievementToasts extends StatefulWidget {
  const AchievementToasts({super.key, required this.game, required this.child});

  final Game game;
  final Widget child;

  @override
  State<AchievementToasts> createState() => _AchievementToastsState();
}

class _AchievementToastsState extends State<AchievementToasts>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shown;
  final _waiting = <String>[];
  String? _title;

  @override
  void initState() {
    super.initState();
    _shown = AnimationController(
        vsync: this,
        duration: const Duration(seconds: 5),
        // Without animations it still has to stay long enough to read.
        animationBehavior: AnimationBehavior.preserve)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _next();
      });
    widget.game.onReached = (titles) {
      _waiting.addAll(titles);
      if (_title == null) _next();
    };
  }

  void _next() {
    setState(() => _title = _waiting.isEmpty ? null : _waiting.removeAt(0));
    if (_title != null) _shown.forward(from: 0);
  }

  @override
  void dispose() {
    widget.game.onReached = null;
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (_title case final title?)
            IgnorePointer(child: _toast(context, title)),
        ],
      );

  Widget _toast(BuildContext context, String title) {
    final screen = MediaQuery.sizeOf(context);
    final fit = isTall(context)
        ? min(screen.width / tallWidth, screen.height / tallHeight)
        : min(screen.width / 1280, screen.height / 720);
    return SafeArea(
      child: Transform.scale(
        scale: fit,
        alignment: Alignment.topCenter,
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minWidth: 0,
          minHeight: 0,
          maxWidth: screen.width / fit,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: MediaQuery.disableAnimationsOf(context)
                  ? _pill(title, 0)
                  : AnimatedBuilder(
                      animation: _shown,
                      builder: (_, __) => _moving(title, _shown.value * 5)),
            ),
          ),
        ),
      ),
    );
  }

  /// Pops in, throws its sparks and shrinks away, by the seconds passed.
  Widget _moving(String title, double time) {
    final grown = Curves.elasticOut.transform((time / .9).clamp(0, 1));
    final gone = Curves.easeInBack.transform(((time - 4.6) / .4).clamp(0, 1));
    return Opacity(
      opacity: ((time / .1).clamp(0, 1) * (1 - gone)).clamp(0, 1).toDouble(),
      child: Transform.scale(
        scale: max(0, (.4 + .6 * grown) * (1 - gone)),
        child: CustomPaint(
          painter: _Sparks(time),
          child: _pill(title, time),
        ),
      ),
    );
  }

  Widget _pill(String title, double time) {
    final wobble = sin(time * 14) * .35 * exp(-time * 1.6);
    final shine = (time - .7) / .8;
    return Material(
      color: raised,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(23),
          side: BorderSide(color: _gold[1], width: 1.5)),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 7, 20, 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.rotate(
                    angle: wobble,
                    alignment: Alignment.bottomCenter,
                    child: const Trophy(size: 30)),
                const SizedBox(width: 10),
                Text(title,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          if (shine > 0 && shine < 1)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment(shine * 4 - 3, -1),
                    end: Alignment(shine * 4 - 2, 1),
                    colors: [
                      foam.withValues(alpha: 0),
                      foam.withValues(alpha: .35),
                      foam.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Bits of gold that burst out from behind the toast and fall.
class _Sparks extends CustomPainter {
  _Sparks(this.time);

  final double time;

  static const _count = 46;
  static const _life = 1.7;

  @override
  void paint(Canvas canvas, Size size) {
    if (time >= _life) return;
    // The same burst in every frame.
    final random = Random(7);
    final paint = Paint();
    for (var i = 0; i < _count; i++) {
      final angle = random.nextDouble() * 2 * pi;
      final speed = 90 + random.nextDouble() * 210;
      final radius = 2 + random.nextDouble() * 3;
      final spin = random.nextDouble() * 12 - 6;
      final color = _gold[i % _gold.length];
      final out = (1 - exp(-3 * time)) / 3 * speed * 1.6;
      final at = Offset(
        size.width / 2 + cos(angle) * (size.width * .4 + out),
        size.height / 2 + sin(angle) * (size.height * .3 + out) +
            90 * time * time,
      );
      paint.color = color.withValues(alpha: 1 - pow(time / _life, 2).toDouble());
      if (i.isEven) {
        canvas.drawCircle(at, radius, paint);
      } else {
        canvas
          ..save()
          ..translate(at.dx, at.dy)
          ..rotate(spin * time)
          ..drawRect(
              Rect.fromCenter(
                  center: Offset.zero, width: radius * 3, height: radius * 1.4),
              paint)
          ..restore();
      }
    }
  }

  @override
  bool shouldRepaint(_Sparks old) => old.time != time;
}
