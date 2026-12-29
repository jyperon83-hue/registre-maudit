// Ensemble des données de règles chargées au démarrage.

import 'equipment.dart';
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
  }) : warbands = List.unmodifiable(warbands);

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

  WarbandDef? warband(String id) => warbands.where((w) => w.id == id).firstOrNull;

  /// Résout un id de liste de compétences pour une bande : liste standard,
  /// liste spéciale de la bande ou liste supplémentaire de la bande.
  SkillList? skillList(WarbandDef warband, String listId) {
    if (warband.specialSkills?.id == listId) return warband.specialSkills;
    return warband.extraSkillLists[listId] ?? skillLists[listId];
  }
}
