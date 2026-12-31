import 'package:flutter/material.dart';

import '../bots/reads.dart';
import 'theme.dart';

/// Marks the player who made the last raise before the flop.
class PfrChip extends StatelessWidget {
  const PfrChip({super.key, this.small = false});

  final bool small;

  @override
  Widget build(BuildContext context) =>
      _Chip('PFR', color: const Color(0xFFC62F3B), text: foam, small: small);
}

/// The type of a player, where there is no room for it next to the name.
class TypeChip extends StatelessWidget {
  const TypeChip(this.type, {super.key, this.small = false});

  final PlayerType type;
  final bool small;

  @override
  Widget build(BuildContext context) =>
      _Chip(typeName(type), color: typeColor(type), text: ink, small: small);
}

class _Chip extends StatelessWidget {
  const _Chip(this.label,
      {required this.color, required this.text, this.small = false});

  final String label;
  final Color color;
  final Color text;
  final bool small;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(
            horizontal: small ? 4 : 6, vertical: small ? 1 : 2),
        decoration: BoxDecoration(
          color: color,
          border: Border.all(color: ink, width: small ? .5 : 1),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: small ? 8.5 : 10.5,
                height: 1.1,
                color: text,
                fontWeight: FontWeight.w700)),
      );
}

class DealerButton extends StatelessWidget {
  const DealerButton({super.key, this.size = 16});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: foam,
            shape: BoxShape.circle,
            border: Border.all(color: ink)),
        child: Text('D',
            style: TextStyle(
                color: ink,
                fontSize: size * .65,
                fontWeight: FontWeight.w700,
                height: 1)),
      );
}
