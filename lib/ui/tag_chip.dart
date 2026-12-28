import 'package:flutter/material.dart';

import 'theme.dart';

/// Marks the player who made the last raise before the flop.
class PfrChip extends StatelessWidget {
  const PfrChip({super.key, this.small = false});

  final bool small;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(
            horizontal: small ? 4 : 6, vertical: small ? 1 : 2),
        decoration: BoxDecoration(
          color: const Color(0xFFC62F3B),
          border: Border.all(color: ink, width: small ? .5 : 1),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text('PFR',
            style: TextStyle(
                fontSize: small ? 7.5 : 10.5,
                height: 1.1,
                color: foam,
                fontWeight: FontWeight.w700)),
      );
}
