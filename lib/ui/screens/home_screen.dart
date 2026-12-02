import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/rules/rules_providers.dart';
import '../../domain/models/rules/warband_def.dart';
import '../../l10n/strings.dart';
import '../widgets/disclaimer_banner.dart';
import '../widgets/rules_error_view.dart';

/// Écran d'accueil du lot L0 : liste des bandes chargées depuis les données de
/// règles. Il sera remplacé par la liste « Mes bandes » (F01) au lot L2.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(rulesCatalogProvider);
    return Scaffold(
      appBar: AppBar(title: const Text(Strings.appTitle)),
      body: Column(
        children: [
          Expanded(
            child: catalog.when(
              loading: () => const Center(child: Text(Strings.loadingRules)),
              error: (error, _) => RulesErrorView(error: error),
              data: (catalog) => _WarbandList(warbands: catalog.warbands),
            ),
          ),
          const DisclaimerBanner(),
        ],
      ),
    );
  }
}

class _WarbandList extends StatelessWidget {
  const _WarbandList({required this.warbands});

  final List<WarbandDef> warbands;

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        const ListTile(
          title: Text(Strings.availableWarbands, style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        for (final w in warbands)
          ListTile(
            title: Text(w.name),
            subtitle: Text(
              '${w.startingGold} ${Strings.startingGold} · '
              '${w.minWarriors}-${w.maxWarriors} ${Strings.warriorsRange} · ${w.source}',
            ),
            trailing: Chip(label: Text(Strings.grade(w.grade.label))),
          ),
      ],
    );
  }
}
