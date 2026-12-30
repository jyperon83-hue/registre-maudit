import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/rules/rules_providers.dart';
import '../l10n/strings.dart';
import 'screens/home_screen.dart';
import 'state/settings.dart';
import 'theme/app_theme.dart';
import 'widgets/disclaimer_banner.dart';
import 'widgets/rules_error_view.dart';

class MordheimApp extends ConsumerWidget {
  const MordheimApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: Strings.appTitle,
      debugShowCheckedModeBanner: false,
      // Interface en français uniquement (SPEC §4).
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // Sombre noir et vert par défaut, clair au choix (réglages).
      theme: lightTheme(),
      darkTheme: darkTheme(),
      themeMode: ref.watch(settingsProvider.select((s) => s.value?.themeMode)) ?? ThemeMode.dark,
      home: const _RulesGate(),
    );
  }
}

/// Attend le chargement des règles : rien d'autre n'est possible sans elles.
class _RulesGate extends ConsumerWidget {
  const _RulesGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(rulesCatalogProvider)
        .when(
          data: (_) => const HomeScreen(),
          loading: () => const Scaffold(body: Center(child: Text(Strings.loadingRules))),
          error: (error, _) => Scaffold(
            appBar: AppBar(title: const Text(Strings.appTitle)),
            body: Column(
              children: [
                Expanded(child: RulesErrorView(error: error)),
                const DisclaimerBanner(),
              ],
            ),
          ),
        );
  }
}
