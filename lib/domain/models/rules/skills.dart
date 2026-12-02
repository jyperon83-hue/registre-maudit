// Compétences (assets/rules/common/skills.json et listes spéciales des bandes)
// et sorts (assets/rules/common/spells.json).

import 'package:freezed_annotation/freezed_annotation.dart';

part 'skills.freezed.dart';
part 'skills.g.dart';

@freezed
abstract class SkillList with _$SkillList {
  const factory SkillList({
    /// Présent seulement pour la liste spéciale d'une bande (`specialSkills`).
    String? id,
    required String name,
    required List<Skill> skills,
  }) = _SkillList;

  factory SkillList.fromJson(Map<String, Object?> json) => _$SkillListFromJson(json);
}

@freezed
abstract class Skill with _$Skill {
  const factory Skill({required String id, required String name, required String effect, String? restriction}) = _Skill;

  factory Skill.fromJson(Map<String, Object?> json) => _$SkillFromJson(json);
}

/// Table D6 de sorts ou de prières : le joueur lance son dé et saisit le
/// résultat (l'application ne lance jamais de dés).
@freezed
abstract class SpellList with _$SpellList {
  const factory SpellList({required String name, required bool isPrayer, required List<Spell> spells}) = _SpellList;

  const SpellList._();

  factory SpellList.fromJson(Map<String, Object?> json) => _$SpellListFromJson(json);

  /// Sort correspondant au résultat du D6 saisi.
  Spell? forRoll(int d6) => spells.where((s) => s.d6 == d6).firstOrNull;
}

@freezed
abstract class Spell with _$Spell {
  const factory Spell({
    required int d6,
    required String id,
    required String name,

    /// Difficulté de lancement, `null` = automatique.
    int? difficulty,
  }) = _Spell;

  factory Spell.fromJson(Map<String, Object?> json) => _$SpellFromJson(json);
}
