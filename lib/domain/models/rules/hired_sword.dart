// Francs-tireurs (assets/rules/common/hired_swords.json, schéma
// hired_swords.schema.json, documenté dans docs/SCHEMA.md).
//
// Source des règles générales : Livre de règles, « Hired Swords » ; chaque
// franc-tireur cite sa propre source (Town Cryer, Fanatic…).

import 'package:freezed_annotation/freezed_annotation.dart';

import 'profile.dart';
import 'skills.dart';
import 'warband_def.dart';

part 'hired_sword.freezed.dart';
part 'hired_sword.g.dart';

/// Contenu de common/hired_swords.json.
@freezed
abstract class HiredSwordRules with _$HiredSwordRules {
  const factory HiredSwordRules({
    required String source,

    /// Règles générales (source et résumé en français).
    required HiredSwordGeneralRules rules,

    /// Étiquettes des bandes (id → libellé).
    required Map<String, String> tags,
    required List<HiredSwordDef> hiredSwords,
  }) = _HiredSwordRules;

  factory HiredSwordRules.fromJson(Map<String, Object?> json) => _$HiredSwordRulesFromJson(json);
}

@freezed
abstract class HiredSwordGeneralRules with _$HiredSwordGeneralRules {
  const factory HiredSwordGeneralRules({required String source, required List<String> text}) = _HiredSwordGeneralRules;

  factory HiredSwordGeneralRules.fromJson(Map<String, Object?> json) => _$HiredSwordGeneralRulesFromJson(json);
}

/// Un franc-tireur.
@freezed
abstract class HiredSwordDef with _$HiredSwordDef {
  const factory HiredSwordDef({
    required String id,
    required String name,
    required String nameEn,
    required Grade grade,
    required String source,

    /// Prix d'engagement en co ; `null` s'il ne se paie pas en or ([hireNote]).
    int? hireCost,
    String? hireNote,

    /// Entretien en co après chaque bataille ; `null` s'il n'y en a pas ou
    /// s'il ne se paie pas en or ([upkeepNote]).
    int? upkeep,
    String? upkeepNote,

    /// Points de valeur de bande, plus 1 par point d'expérience ; `null` :
    /// comme un Héros.
    int? rating,

    /// Race pour les maximums raciaux, `null` si la source n'en donne pas.
    String? race,
    @JsonKey(fromJson: profileFromJson, toJson: profileToJson) required Profile profile,
    required HiredBy hiredBy,
    @Default([]) List<CostVariant> costVariants,

    /// Francs-tireurs qui ne rejoignent jamais une bande qui a celui-ci.
    @Default([]) List<String> excludes,

    /// Équipement fourni (ids du catalogue) ; le reste est dans
    /// [equipmentNote].
    required List<String> equipment,
    String? equipmentNote,
    required List<String> skillLists,
    String? skillNote,

    /// Compétences propres à ce franc-tireur.
    @Default([]) List<Skill> specialSkills,
    String? spellList,
    int? startingSpells,
    required List<SpecialRule> specialRules,
    @Default([]) List<Companion> companions,
    required bool gainsXp,
    @Default(0) int startingXp,
    @Default(false) bool largeCreature,

    /// Remplace un Héros de la bande : compte parmi les Héros et dans
    /// l'effectif (Prêtre de Morr, Prêtre-loup d'Ulric).
    @Default(false) bool countsAsHero,

    /// Engagé pour une seule bataille (Ninja, Mage elfe).
    @Default(false) bool leavesAfterBattle,

    /// Effectif maximum de la bande augmenté tant qu'il est présent.
    @Default(0) int warbandSizeBonus,
    String? notes,
    String? todo,
  }) = _HiredSwordDef;

  const HiredSwordDef._();

  factory HiredSwordDef.fromJson(Map<String, Object?> json) => _$HiredSwordDefFromJson(json);

  /// Id de la liste de ses compétences propres (dans [WarriorDef.skillLists]).
  String get specialSkillListId => 'franc_tireur_$id';

  /// Liste de ses compétences propres, `null` s'il n'en a pas.
  SkillList? get specialSkillList => specialSkills.isEmpty
      ? null
      : SkillList(id: specialSkillListId, name: 'Compétences propres', skills: specialSkills);

  /// Type de guerrier équivalent, lu par les moteurs comme les autres types.
  WarriorDef get asWarrior => WarriorDef(
    id: id,
    name: name,
    nameEn: nameEn,
    kind: WarriorKind.hiredSword,
    min: 0,
    max: 1,
    cost: hireCost ?? 0,
    startingXp: startingXp,
    race: race ?? '',
    profile: profile,
    skillLists: [...skillLists, if (specialSkills.isNotEmpty) specialSkillListId],
    spellList: spellList,
    startingSpells: startingSpells,
    specialRules: specialRules,
    gainsXp: gainsXp,
    largeCreature: largeCreature,
    notes: notes,
  );
}

/// Bandes qui peuvent engager le franc-tireur : toutes ([any]) ou celles qui
/// ont une des étiquettes [tags] ou font partie de [warbands], sauf celles
/// qui ont une étiquette de [exceptTags] ou font partie de [exceptWarbands].
@freezed
abstract class HiredBy with _$HiredBy {
  const factory HiredBy({
    required bool any,
    required List<String> tags,
    required List<String> warbands,
    required List<String> exceptTags,
    required List<String> exceptWarbands,

    /// Texte de la source, en français.
    required String text,
  }) = _HiredBy;

  const HiredBy._();

  factory HiredBy.fromJson(Map<String, Object?> json) => _$HiredByFromJson(json);

  bool allows(WarbandDef warband) {
    final included = any || warbands.contains(warband.id) || warband.tags.any(tags.contains);
    final excluded = exceptWarbands.contains(warband.id) || warband.tags.any(exceptTags.contains);
    return included && !excluded;
  }
}

/// Prix ou entretien différent selon la bande : une race présente dans la
/// bande ([ifRace]), une étiquette ([ifTags]) ou une bande ([ifWarbands]).
@freezed
abstract class CostVariant with _$CostVariant {
  const factory CostVariant({
    required String text,
    int? hireCost,
    int? upkeep,
    String? ifRace,
    List<String>? ifTags,
    List<String>? ifWarbands,
  }) = _CostVariant;

  factory CostVariant.fromJson(Map<String, Object?> json) => _$CostVariantFromJson(json);
}

/// Monture, animal ou garde qui accompagne le franc-tireur (profil affiché).
@freezed
abstract class Companion with _$Companion {
  const factory Companion({
    required String name,
    @JsonKey(fromJson: profileFromJson, toJson: profileToJson) required Profile profile,
    required String note,
  }) = _Companion;

  factory Companion.fromJson(Map<String, Object?> json) => _$CompanionFromJson(json);
}
