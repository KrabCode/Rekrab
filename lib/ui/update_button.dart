import 'package:flutter/material.dart';

import '../game/updater.dart';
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
          if (updater.progress case final progress?) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Updating to $version'),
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
                      ? 'Update failed, retry'
                      : 'Update to $version',
                  updater.install
                )
              : switch (updater.status) {
                  CheckStatus.none => ('Check for updates', updater.check),
                  CheckStatus.checking => ('Checking', null),
                  CheckStatus.current => ('Up to date', updater.check),
                  CheckStatus.failed => ('Check failed, retry', updater.check),
                };
          return OutlinedButton(onPressed: action, child: Text(label));
        },
      );
}
