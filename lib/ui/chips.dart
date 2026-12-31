import 'dart:math';

import 'package:flutter/material.dart';

import 'theme.dart';

const _chipColors = {
  500: Color(0xFF8A4BD0),
  100: Color(0xFF1C1C1F),
  25: Color(0xFF2B9A57),
  5: Color(0xFFD63B34),
  1: Color(0xFF8D989D),
};

/// The fewest chips that make up [amount], biggest first.
List<int> chipsFor(int amount) => [
      for (final value in _chipColors.keys)
        ...List.filled(
            (value == 500 ? amount : amount % _above(value)) ~/ value, value)
    ];

int _above(int value) => switch (value) { 1 => 5, 5 => 25, 25 => 100, _ => 500 };

class PokerChip extends StatelessWidget {
  const PokerChip(this.value, {super.key, this.size = 20});

  final int value;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.square(size), painter: _ChipPainter(_chipColors[value]!));
}

/// One pile per chip colour, with the amount next to them.
class ChipPiles extends StatelessWidget {
  const ChipPiles(this.amount, {super.key, this.label, this.single = false});

  final int amount;
  final String? label;

  /// Only the biggest chip, where there is no room for piles.
  final bool single;

  static const _size = 20.0;
  static const _rise = 4.0;
  static const _tallest = 8;

  @override
  Widget build(BuildContext context) {
    final chips = chipsFor(amount).take(single ? 1 : amount).toList();
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final value in _chipColors.keys)
          if (chips.contains(value))
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: _pile(value,
                  min(_tallest, chips.where((c) => c == value).length)),
            ),
        const SizedBox(width: 5),
        Text(label ?? short(amount),
            style: const TextStyle(
                fontSize: 18, height: 1.1, fontWeight: FontWeight.w700)),
      ],
    );
  }

  Widget _pile(int value, int count) => SizedBox(
        width: _size,
        height: _size + (count - 1) * _rise,
        child: Stack(
          children: [
            for (var i = 0; i < count; i++)
              Positioned(
                  bottom: i * _rise, child: PokerChip(value, size: _size)),
          ],
        ),
      );
}

class _ChipPainter extends CustomPainter {
  const _ChipPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    canvas.drawCircle(center, radius, Paint()..color = background);
    canvas.drawCircle(center, radius - 1, Paint()..color = foam);
    canvas.drawCircle(center, radius - 2, Paint()..color = color);
    final marks = Paint()
      ..color = foam
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * .28;
    final edge = Rect.fromCircle(center: center, radius: radius - 2.5);
    for (var i = 0; i < 6; i++) {
      canvas.drawArc(edge, i * pi / 3, pi / 9, false, marks);
    }
  }

  @override
  bool shouldRepaint(_ChipPainter old) => old.color != color;
}
