import 'package:flutter/material.dart';

import '../../l10n/strings.dart';

/// Mention « non officielle », visible sur l'écran d'accueil (SPEC §7).
class DisclaimerBanner extends StatelessWidget {
  const DisclaimerBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      color: theme.colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(Strings.disclaimer, style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
    );
  }
}
