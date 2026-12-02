import 'package:flutter/material.dart';

import '../../data/rules/rules_loader.dart';
import '../../l10n/strings.dart';

/// Affiche la liste lisible des erreurs de données de règles.
class RulesErrorView extends StatelessWidget {
  const RulesErrorView({super.key, required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lines = switch (error) {
      RulesLoadException(:final errors) => errors.map((e) => e.toString()).toList(),
      _ => [error.toString()],
    };
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(Strings.rulesErrorTitle, style: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.error)),
        const SizedBox(height: 8),
        const Text(Strings.rulesErrorIntro),
        const SizedBox(height: 16),
        for (final line in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SelectableText('• $line', style: theme.textTheme.bodyMedium),
          ),
      ],
    );
  }
}
