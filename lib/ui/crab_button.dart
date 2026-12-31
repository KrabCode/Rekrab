import 'package:flutter/material.dart';

import 'theme.dart';

/// A small round button next to a chip count.
class RefillButton extends StatelessWidget {
  const RefillButton(
      {super.key,
      required this.icon,
      required this.onPressed,
      this.queued = false});

  final Widget icon;
  final VoidCallback onPressed;

  /// Waiting for the hand to end.
  final bool queued;

  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: onPressed,
        color: queued ? foam : mist,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 36, height: 36),
        style: IconButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            side: BorderSide(color: queued ? foam : Colors.transparent)),
        icon: icon,
      );
}

/// Rekrab, which puts the hero back to 1000.
class CrabButton extends StatelessWidget {
  const CrabButton(
      {super.key,
      required this.caption,
      required this.onPressed,
      this.queued = false});

  /// Only read out loud.
  final String caption;
  final VoidCallback onPressed;
  final bool queued;

  @override
  Widget build(BuildContext context) => RefillButton(
        onPressed: onPressed,
        queued: queued,
        icon: Text('🦀',
            semanticsLabel: 'Rekrab, $caption',
            style: const TextStyle(
                fontSize: 20,
                height: 1,
                fontFamilyFallback: ['Segoe UI Emoji'])),
      );
}
