import 'package:flutter/material.dart';

import '../engine/cards.dart';
import 'theme.dart';

const _suitColors = [
  Color(0xFF16242B),
  Color(0xFFC92A2A),
  Color(0xFF1B62C4),
  Color(0xFF1E7D3C),
];

/// The same four suits, light enough for text on the dark background.
const suitColorsOnDark = [
  foam,
  Color(0xFFFF7B72),
  Color(0xFF5AA2FF),
  Color(0xFF5FCB86),
];

/// A four-colour card face, or a card back when [card] is null.
class PlayingCard extends StatelessWidget {
  const PlayingCard(this.card, {super.key, this.width = 44, this.dim = false});

  final int? card;
  final double width;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    final height = width * 1.4;
    final face = card;
    return AnimatedOpacity(
      opacity: dim ? .4 : 1,
      duration: Duration(
          milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 300),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: face == null ? raised : foam,
          borderRadius: BorderRadius.circular(width * .11),
          border: Border.all(
              color: face == null ? const Color(0xFF4A5960) : background,
              width: face == null ? 2 : 1),
        ),
        child: face == null
            ? null
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    rankOf(face) == 8 ? '10' : rankChars[rankOf(face)],
                    style: TextStyle(
                      fontSize: width * .56,
                      height: 1,
                      fontWeight: FontWeight.w700,
                      color: _suitColors[suitOf(face)],
                    ),
                  ),
                  SizedBox(height: height * .05),
                  SuitIcon(suitOf(face),
                      size: width * .4, color: _suitColors[suitOf(face)]),
                ],
              ),
      ),
    );
  }
}

class CardRow extends StatelessWidget {
  const CardRow(this.cards, {super.key, this.width = 30, this.bright});

  final List<int> cards;
  final double width;

  /// The others are dimmed.
  final Set<int>? bright;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final c in cards)
            Padding(
              padding: EdgeInsets.only(right: width * .1),
              child: PlayingCard(c,
                  width: width, dim: !(bright?.contains(c) ?? true)),
            ),
        ],
      );
}

class SuitIcon extends StatelessWidget {
  const SuitIcon(this.suit, {super.key, required this.size, required this.color});

  final int suit;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.square(size), painter: _SuitPainter(suit, color));
}

class _SuitPainter extends CustomPainter {
  const _SuitPainter(this.suit, this.color);
  final int suit;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    canvas.scale(size.width);
    switch (suit) {
      case 0:
        canvas.save();
        canvas.translate(1, .86);
        canvas.rotate(3.14159265);
        canvas.drawPath(_heart, paint);
        canvas.restore();
        canvas.drawPath(_stem, paint);
      case 1:
        canvas.drawPath(_heart, paint);
      case 2:
        canvas.drawPath(
            Path()
              ..moveTo(.5, 0)
              ..lineTo(.88, .5)
              ..lineTo(.5, 1)
              ..lineTo(.12, .5)
              ..close(),
            paint);
      default:
        for (final c in const [
          Offset(.5, .25),
          Offset(.25, .57),
          Offset(.75, .57)
        ]) {
          canvas.drawCircle(c, .235, paint);
        }
        canvas.drawPath(_stem, paint);
    }
  }

  static final _heart = Path()
    ..moveTo(.5, .95)
    ..cubicTo(-.35, .35, .15, -.2, .5, .22)
    ..cubicTo(.85, -.2, 1.35, .35, .5, .95);

  static final _stem = Path()
    ..moveTo(.45, .4)
    ..lineTo(.55, .4)
    ..lineTo(.68, 1)
    ..lineTo(.32, 1)
    ..close();

  @override
  bool shouldRepaint(_SuitPainter old) =>
      old.suit != suit || old.color != color;
}
