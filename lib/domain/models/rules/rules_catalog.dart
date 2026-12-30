// Ensemble des données de règles chargées au démarrage.

import 'equipment.dart';
import 'hired_sword.dart';
import 'post_battle_rules.dart';
import 'progression_rules.dart';
import 'skills.dart';
import 'warband_def.dart';

/// Données de règles validées, en lecture seule.
///
/// Construit par `RulesLoader` (lib/data/rules) après validation complète :
/// toutes les références croisées (objets, listes de compétences, sorts,
/// races) sont garanties résolubles.
class RulesCatalog {
  RulesCatalog({
    required List<WarbandDef> warbands,
    required this.equipment,
    required this.skillLists,
    required this.spellLists,
    required this.progression,
    required this.injuries,
    required this.exploration,
    required this.trading,
    this.itemRules = const [],
    List<HiredSwordDef> hiredSwords = const [],
    this.hiredSwordRules = const HiredSwordGeneralRules(source: '', text: []),
    this.warbandTags = const {},
  }) : hiredSwords = {for (final h in hiredSwords) h.id: h},
       warbands = List.unmodifiable([
         for (final w in warbands) w.copyWith(hiredSwordTypes: [for (final h in hiredSwords) h.asWarrior]),
       ]);

  /// Bandes activées dans `index.json`, dans l'ordre de l'index.
  final List<WarbandDef> warbands;

  /// Catalogue d'équipement commun, par id.
  final Map<String, EquipmentItem> equipment;

  /// Listes de compétences standard, par id.
  final Map<String, SkillList> skillLists;

  /// Listes de sorts et prières, par id.
  final Map<String, SpellList> spellLists;

  final ProgressionRules progression;

  /// Après-partie (V2-2) : blessures graves, exploration et vente de
  /// malepierre, commerce entre les parties.
  final InjuryRules injuries;
  final ExplorationRules exploration;
  final TradingRules trading;

  /// Glossaire des règles spéciales nommées de l'équipement.
  final List<ItemRule> itemRules;

  /// Francs-tireurs (common/hired_swords.json), par id.
  final Map<String, HiredSwordDef> hiredSwords;

  /// Règles générales des francs-tireurs (source et résumé).
  final HiredSwordGeneralRules hiredSwordRules;

  /// Libellés des étiquettes de bandes (hired_swords.json > tags).
  final Map<String, String> warbandTags;

  /// Francs-tireurs que la bande peut engager (`hiredBy`).
  List<HiredSwordDef> hiredSwordsFor(WarbandDef warband) =>
      hiredSwords.values.where((h) => h.hiredBy.allows(warband)).toList();

  /// Description de la règle d'objet [rule] (ex. « Lourd : +2 F au premier
  /// tour seulement ») : l'entrée du glossaire dont un libellé commence la
  /// règle, le plus long l'emportant ; `null` si aucune.
  ItemRule? itemRuleFor(String rule) {
    final text = rule.toLowerCase();
    ItemRule? best;
    var bestLength = 0;
    for (final r in itemRules) {
      for (final m in r.match) {
        if (m.length > bestLength && text.startsWith(m.toLowerCase())) {
          best = r;
          bestLength = m.length;
        }
      }
    }
    return best;
  }

  WarbandDef? warband(String id) => warbands.where((w) => w.id == id).firstOrNull;

  /// Résout un id de liste de compétences pour une bande : liste standard,
  /// liste spéciale de la bande ou liste supplémentaire de la bande.
  SkillList? skillList(WarbandDef warband, String listId) {
    if (warband.specialSkills?.id == listId) return warband.specialSkills;
    return warband.extraSkillLists[listId] ?? skillLists[listId] ?? _hiredSwordSkillList(listId);
  }

  /// Compétences propres d'un franc-tireur (`HiredSwordDef.specialSkillListId`).
  SkillList? _hiredSwordSkillList(String listId) {
    for (final h in hiredSwords.values) {
      if (h.specialSkillListId == listId) return h.specialSkillList;
    }
    return null;
  }
}
