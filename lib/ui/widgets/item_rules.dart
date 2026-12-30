// Règles spéciales de l'équipement avec un petit « ? » : un appui affiche la
// description sourcée de la règle (common/equipment.json > specialRules,
// retours de test du 30/12/2026).

import 'package:flutter/material.dart';

import '../../domain/models/rules/equipment.dart';
import '../../domain/models/rules/rules_catalog.dart';
import 'skill_hint.dart';

/// Description d'une règle d'objet : « Nom : texte » du glossaire, `null` si
/// le glossaire ne la décrit pas (la règle se suffit alors à elle-même).
String? ruleDescription(RulesCatalog catalog, String rule) {
  final r = catalog.itemRuleFor(rule);
  return r == null ? null : '${r.name} : ${r.text}';
}

/// Les règles d'un objet, une par ligne, avec un « ? » pour celles que le
/// glossaire décrit.
class ItemRules extends StatelessWidget {
  const ItemRules({super.key, required this.catalog, required this.item});

  final RulesCatalog catalog;
  final EquipmentItem item;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 12,
    children: [
      for (final rule in item.rules)
        if (ruleDescription(catalog, rule) case final text?)
          SkillHint(name: rule, effect: text)
        else
          Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(rule)),
    ],
  );
}

/// Nom d'un objet avec un « ? » qui rappelle toutes ses règles et leur
/// description (feuille de bande) ; le nom seul si l'objet n'a pas de règle.
class ItemHint extends StatelessWidget {
  const ItemHint({super.key, required this.catalog, required this.label, required this.item});

  final RulesCatalog catalog;
  final String label;
  final EquipmentItem? item;

  @override
  Widget build(BuildContext context) {
    final rules = item?.rules ?? const <String>[];
    if (rules.isEmpty) return Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(label));
    return SkillHint(
      name: label,
      effect: [
        for (final rule in rules) [rule, ?ruleDescription(catalog, rule)].join('\n   '),
      ].join('\n'),
    );
  }
}
