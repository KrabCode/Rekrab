import 'package:flutter/material.dart';

import '../bots/reads.dart';
import '../l10n.dart';
import 'theme.dart';

String typeText(PlayerType type) => switch (type) {
      PlayerType.station => t(
          'Calls too much and rarely raises. Bet your good hands and skip the bluffs.'),
      PlayerType.nit => t(
          'Waits for strong hands. Steal the blinds, but believe the raises.'),
      PlayerType.tag => t(
          'Tight and aggressive. Solid, but folds a lot to big river bets.'),
      PlayerType.lag => t(
          'Loose and aggressive. Plays and bluffs a lot, so call down lighter.'),
      PlayerType.reg => t(
          'Plays close to theory: balanced, hard to bluff and never adjusts to you.'),
    };

void openTypes(BuildContext context) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        content: SizedBox(
          width: 520,
          child: Column(
            children: [
              for (final type in PlayerType.values)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 90,
                        child: Text(typeName(type),
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: typeColor(type))),
                      ),
                      Expanded(child: Text(typeText(type))),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          FilledButton(
              onPressed: () => Navigator.pop(context), child: Text(t('Done'))),
        ],
      ),
    );
