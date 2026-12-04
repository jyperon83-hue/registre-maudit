import 'package:flutter/material.dart';

import '../../l10n/strings.dart';

/// Écran « À propos » : la mention non officielle y est obligatoire (SPEC §7).
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text(Strings.about)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(Strings.appTitle, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 16),
          Text(Strings.disclaimer, style: theme.textTheme.titleMedium),
          const SizedBox(height: 16),
          const Text(
            'Cette application aide à tenir la feuille de bande d\'un jeu d\'escarmouche. '
            'Elle fonctionne entièrement hors ligne et ne lance jamais de dés : '
            'vous saisissez les résultats de vos propres dés.',
          ),
          const SizedBox(height: 16),
          // Licences des logiciels utilisés, dont la police du PDF (Roboto).
          OutlinedButton.icon(
            icon: const Icon(Icons.description_outlined),
            label: const Text(Strings.licenses),
            onPressed: () => showLicensePage(context: context, applicationName: Strings.appTitle),
          ),
        ],
      ),
    );
  }
}
