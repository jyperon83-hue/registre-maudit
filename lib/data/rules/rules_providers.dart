import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/rules/rules_catalog.dart';
import 'asset_rules_source.dart';
import 'rules_loader.dart';

/// Source des fichiers de règles. Surchargée dans les tests.
final rulesSourceProvider = Provider<RulesSource>((ref) => AssetRulesSource());

/// Données de règles validées, chargées une fois au démarrage.
/// En erreur, porte une [RulesLoadException] listant chaque problème.
/// Pas de nouvel essai automatique : une erreur de données ne se corrige pas
/// toute seule.
final rulesCatalogProvider = FutureProvider<RulesCatalog>(
  (ref) => RulesLoader(ref.watch(rulesSourceProvider)).load(),
  retry: (_, _) => null,
);
