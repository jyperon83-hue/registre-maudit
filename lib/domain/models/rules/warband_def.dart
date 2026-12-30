// Définition d'une bande, lue depuis assets/rules/warbands/<id>.json.
//
// Ces classes sont le reflet typé du schéma assets/rules/schema/warband.schema.json
// (documenté dans docs/SCHEMA.md). Elles sont immuables et ne contiennent aucune
// logique de règle : le moteur (lib/domain/engine) les interprète.

import 'package:freezed_annotation/freezed_annotation.dart';

import 'equipment.dart';
import 'profile.dart';
import 'skills.dart';

part 'warband_def.freezed.dart';
part 'warband_def.g.dart';

/// Grade de fiabilité Broheim (SPEC §3).
enum Grade {
  @JsonValue('core')
  core('Core'),
  @JsonValue('1a')
  g1a('1a'),
  @JsonValue('1b')
  g1b('1b'),
  @JsonValue('1c')
  g1c('1c'),
  @JsonValue('2a')
  g2a('2a'),

  /// Supplémentaire (Broheim), ex. les Fimirs (retours de test).
  @JsonValue('2b')
  g2b('2b');

  const Grade(this.label);
  final String label;
}

enum WarriorKind {
  @JsonValue('hero')
  hero,
  @JsonValue('henchman')
  henchman,

  /// Franc-tireur (common/hired_swords.json), jamais lu dans un fichier de
  /// bande : type construit par [RulesCatalog] (`HiredSwordDef.asWarrior`).
  @JsonValue('hiredSword')
  hiredSword,
}

@freezed
abstract class WarbandDef with _$WarbandDef {
  const factory WarbandDef({
    required String id,
    required String name,
    String? nameEn,

    /// Regroupe les variantes d'une même bande (ex. `mercenaires`).
    String? family,
    required Grade grade,

    /// Étiquettes de la bande (humain, bien, chaos…) : bandes qui peuvent
    /// engager chaque franc-tireur (common/hired_swords.json > hiredBy).
    @Default([]) List<String> tags,
    required String source,

    /// Livre de règles : 500 co par défaut, surchargé par la bande.
    required int startingGold,
    required int minWarriors,
    required int maxWarriors,
    @Default([]) List<MaxWarriorsModifier> maxWarriorsModifiers,
    @Default([]) List<String> notes,
    required List<SpecialRule> specialRules,

    /// Liste de compétences propre à la bande (son `id` est utilisable dans
    /// `skillLists`).
    SkillList? specialSkills,
    @Default({}) Map<String, SkillList> extraSkillLists,
    required List<String> spellLists,
    required List<WarriorDef> heroes,
    required List<WarriorDef> henchmen,
    required Map<String, EquipmentList> equipmentLists,
    @Default({}) Map<String, OptionList> purchasableOptions,

    /// Types de tous les francs-tireurs, ajoutés par [RulesCatalog] (pas dans
    /// le fichier) pour que [warrior] les trouve. Engager un franc-tireur
    /// reste contrôlé par le moteur (bandes autorisées).
    @JsonKey(includeFromJson: false, includeToJson: false) @Default([]) List<WarriorDef> hiredSwordTypes,
  }) = _WarbandDef;

  const WarbandDef._();

  factory WarbandDef.fromJson(Map<String, Object?> json) => _$WarbandDefFromJson(json);

  /// Tous les types de guerriers de la bande, Héros d'abord (sans les
  /// francs-tireurs).
  List<WarriorDef> get allWarriors => [...heroes, ...henchmen];

  /// Type d'un guerrier de la bande ou d'un franc-tireur.
  WarriorDef? warrior(String id) =>
      allWarriors.where((w) => w.id == id).firstOrNull ?? hiredSwordTypes.where((w) => w.id == id).firstOrNull;
}

/// Type de guerrier (Héros ou homme de main).
@freezed
abstract class WarriorDef with _$WarriorDef {
  const factory WarriorDef({
    required String id,
    required String name,
    String? nameEn,
    @JsonKey(name: 'type') required WarriorKind kind,

    /// Nombre minimum et maximum de ce type dans la bande (`null` = illimité).
    required int min,
    int? max,
    @Default(false) bool isLeader,
    required int cost,
    required int startingXp,

    /// Clé de `progression.json > racialMaximums`.
    required String race,
    @JsonKey(fromJson: profileFromJson, toJson: profileToJson) required Profile profile,
    String? equipmentList,
    EquipmentRestriction? equipmentRestriction,
    @Default([]) List<String> skillLists,
    String? spellList,

    /// Sorts ou prières de départ du lanceur de sorts, tirés par le joueur
    /// avant sa première partie (SPEC §6.3, V2-1). `null` : non renseigné
    /// dans les données (TODO, voir docs/REMARQUES.md).
    int? startingSpells,
    required List<SpecialRule> specialRules,
    required bool gainsXp,

    /// Il faut `xpMultiplier` fois plus d'XP pour progresser (ex. Ogre).
    @Default(1) int xpMultiplier,

    /// Compte pour 20 points de valeur de bande au lieu de 5.
    @Default(false) bool largeCreature,
    @Default(false) bool canBecomeHero,

    /// Taille d'un groupe d'hommes de main (`groupMax` null = pas de limite).
    /// Sans objet pour un Héros.
    @Default(1) int groupMin,
    int? groupMax,
    LadsGotTalentSkillLists? ladsGotTalentSkillLists,
    @Default([]) List<WarriorConstraint> constraints,
    WarriorOptions? options,
    String? notes,
  }) = _WarriorDef;

  const WarriorDef._();

  factory WarriorDef.fromJson(Map<String, Object?> json) => _$WarriorDefFromJson(json);

  bool get isHero => kind == WarriorKind.hero;
}

@freezed
abstract class SpecialRule with _$SpecialRule {
  const factory SpecialRule({required String id, required String name, required String effect}) = _SpecialRule;

  factory SpecialRule.fromJson(Map<String, Object?> json) => _$SpecialRuleFromJson(json);
}

@freezed
abstract class MaxWarriorsModifier with _$MaxWarriorsModifier {
  const factory MaxWarriorsModifier({required String ifHas, required int add}) = _MaxWarriorsModifier;

  factory MaxWarriorsModifier.fromJson(Map<String, Object?> json) => _$MaxWarriorsModifierFromJson(json);
}

@freezed
abstract class EquipmentRestriction with _$EquipmentRestriction {
  const factory EquipmentRestriction({
    @Default([]) List<EquipmentCategory> excludeCategories,
    @Default([]) List<String> excludeItems,
  }) = _EquipmentRestriction;

  factory EquipmentRestriction.fromJson(Map<String, Object?> json) => _$EquipmentRestrictionFromJson(json);
}

/// Restreint les listes proposées par « Le gars a du talent ».
@freezed
abstract class LadsGotTalentSkillLists with _$LadsGotTalentSkillLists {
  const factory LadsGotTalentSkillLists({List<String>? only, List<String>? exclude}) = _LadsGotTalentSkillLists;

  factory LadsGotTalentSkillLists.fromJson(Map<String, Object?> json) => _$LadsGotTalentSkillListsFromJson(json);
}

enum ConstraintType {
  /// Nécessite la présence de `unit` dans la bande.
  @JsonValue('requires')
  requires,

  /// Au plus `ratio` de ce type par guerrier des `races` indiquées.
  @JsonValue('maxPerUnits')
  maxPerUnits,

  /// Jamais plus de ce type que de `unit` (ou que de `units` additionnés).
  @JsonValue('maxNotMoreThan')
  maxNotMoreThan,
}

@freezed
abstract class WarriorConstraint with _$WarriorConstraint {
  const factory WarriorConstraint({
    required ConstraintType type,
    String? unit,

    /// Pour `maxNotMoreThan` : plusieurs types dont les effectifs s'additionnent
    /// (V2-5, ex. « pas plus d'Écuyers que de Chevaliers », Bretonniens).
    List<String>? units,
    int? ratio,
    List<String>? races,

    /// Texte lisible affiché à l'utilisateur.
    required String text,
  }) = _WarriorConstraint;

  factory WarriorConstraint.fromJson(Map<String, Object?> json) => _$WarriorConstraintFromJson(json);
}

/// Options payantes à l'achat (mutations, bénédictions).
@freezed
abstract class WarriorOptions with _$WarriorOptions {
  const factory WarriorOptions({required String list, required int min}) = _WarriorOptions;

  factory WarriorOptions.fromJson(Map<String, Object?> json) => _$WarriorOptionsFromJson(json);
}

enum OptionPricing {
  /// La première au prix indiqué, chaque suivante au double.
  @JsonValue('first_normal_then_double')
  firstNormalThenDouble,

  /// Chaque option à son prix (améliorations des bandes du grade 1b, V2-5).
  @JsonValue('flat')
  flat,
}

@freezed
abstract class OptionList with _$OptionList {
  const factory OptionList({
    required String name,
    required OptionPricing pricing,
    String? pricingNote,
    required List<PurchasableOption> items,
  }) = _OptionList;

  factory OptionList.fromJson(Map<String, Object?> json) => _$OptionListFromJson(json);
}

@freezed
abstract class PurchasableOption with _$PurchasableOption {
  const factory PurchasableOption({
    required String id,
    required String name,
    required int cost,
    required String effect,
  }) = _PurchasableOption;

  factory PurchasableOption.fromJson(Map<String, Object?> json) => _$PurchasableOptionFromJson(json);
}
