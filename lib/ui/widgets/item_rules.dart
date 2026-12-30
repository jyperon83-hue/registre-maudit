// Règles spéciales de l'équipement avec un petit « ? » : un appui affiche la
// description sourcée de la règle (common/equipment.json > specialRules,
// retours de test du 30/12/2026).

import 'package:flutter/material.dart';

import '../../domain/models/rules/equipment.dart';
import '../../domain/models/rules/rules_catalog.dart';
import '../../domain/models/warband/warband_state.dart';
import '../../l10n/strings.dart';
import 'skill_hint.dart';

/// Description d'une règle d'objet : « Nom : texte » du glossaire, `null` si
/// le glossaire ne la décrit pas (la règle se suffit alors à elle-même).
String? ruleDescription(RulesCatalog catalog, String rule) {
  final r = catalog.itemRuleFor(rule);
  return r == null ? null : '${r.name} : ${r.text}';
}

/// Nom affiché d'un objet possédé : nom saisi d'un objet libre, sinon nom du
/// catalogue, avec « (paire) » ou son arme de base (gromril).
String itemLabel(RulesCatalog catalog, OwnedItem owned) {
  if (owned.isCustom) return owned.name ?? Strings.customItem;
  final name = catalog.equipment[owned.item]?.name ?? owned.item;
  if (owned.pair) return '$name (${Strings.pair})';
  if (owned.baseItem case final base?) return '$name : ${catalog.equipment[base]?.name ?? base}';
  return name;
}

/// Objet possédé avec son « ? » : règles d'un objet du catalogue, ou
/// description d'un objet libre.
Widget ownedItemHint(RulesCatalog catalog, OwnedItem owned) {
  if (owned.isCustom) {
    final label = itemLabel(catalog, owned);
    return owned.note == null
        ? Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(label))
        : SkillHint(name: label, effect: owned.note!);
  }
  return ItemHint(catalog: catalog, label: itemLabel(catalog, owned), item: catalog.equipment[owned.item]);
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
