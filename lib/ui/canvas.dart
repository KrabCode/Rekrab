import 'package:flutter/material.dart';

/// Lays its child out at 1280x720 and scales it to fit the window.
class ScaledCanvas extends StatelessWidget {
  const ScaledCanvas({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
        child: FittedBox(
          child: SizedBox(width: 1280, height: 720, child: child),
        ),
      );
}
