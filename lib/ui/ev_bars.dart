import 'dart:math';

import 'package:flutter/material.dart';

import '../bots/coach.dart';
import '../l10n.dart';
import 'theme.dart';

/// What every option was worth, under each other to compare them.
class EvBars extends StatelessWidget {
  const EvBars(this.decision, {super.key, this.small = false});

  final Decision decision;

  /// Without the title, for a phone.
  final bool small;

  static String _chips(double value) => value.abs() < 10
      ? '${value > 0 ? '+' : ''}${value.toStringAsFixed(1)}'
      : signed(value);

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!small) ...[
            Text(t('EV in chips'),
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
          ],
          for (final o in decision.options) _option(o),
        ],
      );

  Widget _option(OptionValue o) {
    final biggest =
        decision.options.map((x) => x.value.abs()).reduce(max).clamp(1, 1e9);
    final chosen = o.label == decision.chosen;
    final size = small ? const TextStyle(fontSize: 12.5, height: 1.2) : null;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: small ? 1 : 2),
      child: Row(
        children: [
          SizedBox(
            width: small ? 76 : 124,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(actionText(o.label),
                  style: TextStyle(
                          fontWeight:
                              chosen ? FontWeight.w700 : FontWeight.w400)
                      .merge(size)),
            ),
          ),
          const SizedBox(width: 4),
          SizedBox(
              width: small ? 34 : 46,
              child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(_chips(o.value), style: size))),
          SizedBox(width: small ? 8 : 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: (o.value.abs() / biggest).clamp(.004, 1),
                child: Container(
                  height: small ? 8 : 10,
                  decoration: BoxDecoration(
                    color: chosen ? foam : (o.value < 0 ? line : mist),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
