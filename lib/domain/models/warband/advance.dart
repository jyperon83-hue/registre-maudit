// Journal de progression d'un guerrier (F08 à F13).
//
// Décision du 2 décembre 2026 (SPEC §2.3) : le joueur suit lui-même les
// seuils d'XP, lance ses dés et consulte les tables du livre de règles.
// L'application enregistre seulement ce qu'il saisit. Le profil courant, l'XP
// totale, les compétences et les sorts se déduisent de ce journal : rien
// n'est stocké en double.

import 'package:freezed_annotation/freezed_annotation.dart';

import '../rules/stat.dart';

part 'advance.freezed.dart';
part 'advance.g.dart';

/// Une entrée du journal, datée, éventuellement rattachée à une partie de
/// campagne ([gameId], lot L4).
@Freezed(unionKey: 'kind')
sealed class Advance with _$Advance {
  /// XP gagnés lors d'une partie (F08). Pour un groupe : XP de chaque membre.
  const factory Advance.experience({required DateTime date, String? gameId, required int xp}) = ExperienceGain;

  /// Gain de caractéristique saisi par le joueur, ex. +1 A (F09). Pour un
  /// groupe, il s'applique à tous les membres.
  const factory Advance.stat({required DateTime date, String? gameId, required Stat stat, required int value}) =
      StatGain;

  /// Nouvelle compétence, choisie dans [listId] (F11).
  const factory Advance.skill({
    required DateTime date,
    String? gameId,
    required String skillId,
    required String listId,
  }) = SkillGain;

  /// Nouveau sort ou nouvelle prière, de la liste du guerrier (F11).
  const factory Advance.spell({required DateTime date, String? gameId, required String spellId}) = SpellGain;

  /// « Le gars a du talent » (F10) : cet homme de main est devenu Héros et a
  /// choisi ces listes de compétences.
  const factory Advance.promotion({required DateTime date, String? gameId, required List<String> skillLists}) =
      Promotion;

  factory Advance.fromJson(Map<String, Object?> json) => _$AdvanceFromJson(json);
}
