import 'package:flutter/material.dart';

import '../game/hand_record.dart';
import '../l10n.dart';
import 'theme.dart';

/// The result of the last few hands, newest on the right, coloured by the worst
/// decision. The hand being played has an empty one.
class HandBricks extends StatelessWidget {
  const HandBricks(this.history,
      {super.key, required this.playing, required this.onOpen});

  static const count = 5;

  /// Newest first.
  final List<HandRecord> history;
  final bool playing;
  final ValueChanged<HandRecord> onOpen;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final hand in history.take(count).toList().reversed)
            _hand(hand),
          if (playing) _brick(null, line),
        ],
      );

  Widget _hand(HandRecord hand) {
    final worst = hand.worst;
    return Semantics(
      key: ObjectKey(hand),
      label: worst != null
          ? gradeName(worst)
          : hand.acted
              ? null
              : t('No decision'),
      child: InkWell(
        onTap: () => onOpen(hand),
        borderRadius: BorderRadius.circular(9),
        child: _brick(
            Text(signed(hand.net),
                style: TextStyle(
                    fontSize: 13,
                    height: 1,
                    fontWeight: FontWeight.w700,
                    color: worst == null ? foam : ink)),
            worst == null
                ? raised
                : Color.lerp(background, gradeColor(worst), .8)!),
      ),
    );
  }

  Widget _brick(Widget? child, Color color) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          height: 24,
          constraints: const BoxConstraints(minWidth: 40),
          // The font sits high, since digits have nothing below the line.
          padding: const EdgeInsets.fromLTRB(7, 2, 7, 0),
          decoration: BoxDecoration(
              color: color, borderRadius: BorderRadius.circular(8)),
          child: child == null ? null : Center(widthFactor: 1, child: child),
        ),
      );
}
