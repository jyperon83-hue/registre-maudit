import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/rules/rules_providers.dart';
import '../l10n/strings.dart';
import 'screens/warband_list_screen.dart';
import 'widgets/disclaimer_banner.dart';
import 'widgets/rules_error_view.dart';

class MordheimApp extends StatelessWidget {
  const MordheimApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: Strings.appTitle,
      debugShowCheckedModeBanner: false,
      // Interface en français uniquement (SPEC §4).
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF6B4E2E), useMaterial3: true),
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
          data: (_) => const WarbandListScreen(),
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
