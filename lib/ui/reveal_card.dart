import 'dart:math';

import 'package:flutter/material.dart';

import 'playing_card.dart';

/// A card that fades in and turns over as it is dealt. The space it takes
/// never changes.
class RevealCard extends StatefulWidget {
  const RevealCard(this.card,
      {super.key,
      required this.width,
      this.order = 0,
      this.speed = 1,
      this.dim = false});

  final int card;
  final double width;

  /// Cards dealt together turn over one after another.
  final int order;
  final double speed;
  final bool dim;

  @override
  State<RevealCard> createState() => _RevealCardState();
}

class _RevealCardState extends State<RevealCard>
    with SingleTickerProviderStateMixin {
  static const _flip = 320, _stagger = 60;

  late final int _total = _flip + _stagger * widget.order;
  late final AnimationController _turn;

  @override
  void initState() {
    super.initState();
    _turn = AnimationController(
        vsync: this,
        duration: Duration(milliseconds: _total) * (1 / widget.speed))
      ..forward();
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return PlayingCard(widget.card, width: widget.width, dim: widget.dim);
    }
    return AnimatedBuilder(
      animation: _turn,
      builder: (_, __) {
        final linear = Interval(1 - _flip / _total, 1).transform(_turn.value);
        final t = Curves.easeInOutCubic.transform(linear);
        final face = t >= .5;
        return Opacity(
          opacity: min(1, linear * 4),
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, .0015)
              ..rotateY(pi * (face ? t - 1 : t))
              ..scale(1 + .06 * sin(pi * t)),
            child: PlayingCard(face ? widget.card : null,
                width: widget.width, dim: widget.dim),
          ),
        );
      },
    );
  }
}
