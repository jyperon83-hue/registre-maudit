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
  /// [starting] : sort de départ, tiré par le joueur avant la première partie
  /// du lanceur (V2-1), sans progression.
  const factory Advance.spell({
    required DateTime date,
    String? gameId,
    required String spellId,
    @Default(false) bool starting,
  }) = SpellGain;

  /// « Le gars a du talent » (F10) : cet homme de main est devenu Héros et a
  /// choisi ces listes de compétences.
  const factory Advance.promotion({required DateTime date, String? gameId, required List<String> skillLists}) =
      Promotion;

  /// Retrait de la bande (F07, SPEC §2.5) : [count] figurines mortes ou
  /// renvoyées (1 pour un Héros). L'or dépensé pour elles n'est pas rendu.
  /// Les blessures graves restent hors périmètre : le joueur lance ses dés et
  /// ne saisit ici que le résultat « retiré ».
  const factory Advance.retirement({
    required DateTime date,
    String? gameId,
    @Default(1) int count,
    required RetirementReason reason,
  }) = Retirement;

  /// Blessure grave (V2-4, après la partie) : [name] est le résultat de la
  /// table (common/injuries.json), [stat] et [value] une caractéristique
  /// perdue (ex. M −1), [text] l'effet à retenir (parties manquées,
  /// capture…). Le profil courant en tient compte.
  const factory Advance.injury({
    required DateTime date,
    String? gameId,
    required String name,
    Stat? stat,
    @Default(0) int value,
    @Default('') String text,
  }) = Injury;

  factory Advance.fromJson(Map<String, Object?> json) => _$AdvanceFromJson(json);
}

/// Motif d'un retrait de la bande (SPEC §2.5).
enum RetirementReason {
  dead('Mort'),
  dismissed('Renvoyé');

  const RetirementReason(this.label);
  final String label;
}
