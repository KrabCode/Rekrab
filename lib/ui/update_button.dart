import 'package:flutter/material.dart';

import '../game/updater.dart';
import '../l10n.dart';
import 'theme.dart';

/// Checks for an update, installs it, and turns into a progress bar meanwhile.
class UpdateButton extends StatelessWidget {
  const UpdateButton(this.updater, {super.key});

  final Updater updater;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: updater,
        builder: (context, _) {
          final version = updater.newVersion;
          if (updater.waiting) return Text(t('Leave the table to update'));
          if (updater.progress case final progress?) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(t('Updating to {}', [version!])),
                const SizedBox(width: 16),
                SizedBox(
                  width: 160,
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 8,
                    color: foam,
                    backgroundColor: line,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                SizedBox(
                  width: 52,
                  child: Text('${(progress * 100).round()}%',
                      textAlign: TextAlign.end),
                ),
              ],
            );
          }
          final (label, action) = version != null
              ? (
                  updater.failed
                      ? t('Update failed, retry')
                      : t('Update to {}', [version]),
                  updater.install
                )
              : switch (updater.status) {
                  CheckStatus.none => (t('Check for updates'), updater.check),
                  CheckStatus.checking => (t('Checking'), null),
                  CheckStatus.current => (t('Up to date'), updater.check),
                  CheckStatus.failed => (t('Check failed, retry'), updater.check),
                };
          return OutlinedButton(onPressed: action, child: Text(label));
        },
      );
}
