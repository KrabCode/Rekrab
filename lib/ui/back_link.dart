import 'package:flutter/material.dart';

import '../l10n.dart';

class BackLink extends StatelessWidget {
  // Not const, so it follows a change of language.
  // ignore: prefer_const_constructors_in_immutables
  BackLink({super.key, this.onPressed});

  /// Leaves the page if there is nothing else to do.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.fromLTRB(8, 0, 18, 0)),
        onPressed: onPressed ?? () => Navigator.pop(context),
        icon: const Icon(Icons.chevron_left, size: 26),
        label: Text(t('Back')),
      );
}
