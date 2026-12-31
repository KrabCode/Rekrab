import 'package:flutter/material.dart';

import '../game/game.dart';
import '../l10n.dart';

/// Shows what changed since the last version that ran here, once.
Future<void> showPatchNotes(BuildContext context, Game game) async {
  final notes = game.newNotes;
  if (notes.isEmpty) return;
  game.sawNotes();
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      content: SizedBox(
        width: 520,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (version, lines) in notes) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Text(t('New in {}', [version]),
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w600)),
              ),
              for (final line in lines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(width: 18, child: Text('•')),
                      Expanded(child: Text(t(line))),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
      actions: [
        FilledButton(
            onPressed: () => Navigator.pop(context), child: Text(t('Done'))),
      ],
    ),
  );
}
