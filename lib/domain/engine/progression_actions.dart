import '../models/rules/stat.dart';

/// Saisie du joueur après une partie (F08 à F11).
///
/// Aucune de ces actions ne fait intervenir de dé : le joueur saisit le
/// résultat de ses propres jets (SPEC §2.3, décision du 2 décembre 2026).
/// [date] et [gameId] (partie de campagne, lot L4) datent l'entrée du journal.
sealed class ProgressionAction {
  const ProgressionAction({required this.date, this.gameId});
  final DateTime date;
  final String? gameId;
}

/// XP gagnés après une partie, par guerrier ou groupe (F08). Les valeurs
/// nulles sont ignorées.
final class RecordExperience extends ProgressionAction {
  const RecordExperience({required this.gains, required super.date, super.gameId});

  /// XP gagnés par id de guerrier (pour un groupe : par membre).
  final Map<String, int> gains;
}

/// Gain de caractéristique saisi par le joueur (F09), ex. +1 A.
final class AddStatGain extends ProgressionAction {
  const AddStatGain({required this.warriorId, required this.stat, this.value = 1, required super.date, super.gameId});
  final String warriorId;
  final Stat stat;
  final int value;
}

/// Nouvelle compétence choisie par le joueur (F11).
final class AddSkill extends ProgressionAction {
  const AddSkill({
    required this.warriorId,
    required this.listId,
    required this.skillId,
    required super.date,
    super.gameId,
  });
  final String warriorId;
  final String listId;
  final String skillId;
}

/// Nouveau sort ou nouvelle prière (F11) : le joueur a lancé son dé sur la
/// table et saisit le sort obtenu.
final class AddSpell extends ProgressionAction {
  const AddSpell({required this.warriorId, required this.spellId, required super.date, super.gameId});
  final String warriorId;
  final String spellId;
}

/// « Le gars a du talent » (F10) : un membre du groupe [groupId] devient un
/// Héros, d'id [newId], avec les listes de compétences choisies.
final class PromoteHenchman extends ProgressionAction {
  const PromoteHenchman({
    required this.groupId,
    required this.newId,
    this.name = '',
    required this.skillLists,
    required super.date,
    super.gameId,
  });
  final String groupId;
  final String newId;
  final String name;
  final List<String> skillLists;
}
