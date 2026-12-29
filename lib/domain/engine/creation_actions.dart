import '../models/warband/warband_state.dart';

/// Action du joueur pendant la création d'une bande.
sealed class CreationAction {
  const CreationAction();
}

/// Recruter un Héros (F03).
final class RecruitHero extends CreationAction {
  const RecruitHero({required this.id, required this.typeId, this.name = ''});
  final String id;
  final String typeId;
  final String name;
}

/// Recruter un groupe d'hommes de main (F04).
final class RecruitHenchmen extends CreationAction {
  const RecruitHenchmen({required this.id, required this.typeId, required this.size, this.name = ''});
  final String id;
  final String typeId;
  final int size;
  final String name;
}

/// Ajouter ou retirer des membres d'un groupe d'hommes de main (F04).
final class SetGroupSize extends CreationAction {
  const SetGroupSize({required this.warriorId, required this.size});
  final String warriorId;
  final int size;
}

/// Annuler le recrutement d'un guerrier ou d'un groupe : son coût est rendu au
/// trésor. Refusé s'il a déjà des figurines retirées (mortes ou renvoyées) :
/// leur or est perdu.
final class RemoveWarrior extends CreationAction {
  const RemoveWarrior(this.warriorId);
  final String warriorId;
}

/// Acheter un objet pour un Héros ou pour chaque membre d'un groupe (F05).
final class AddEquipment extends CreationAction {
  const AddEquipment({required this.warriorId, required this.item});
  final String warriorId;
  final OwnedItem item;
}

/// Retirer l'objet à la position [index] de l'équipement.
final class RemoveEquipment extends CreationAction {
  const RemoveEquipment({required this.warriorId, required this.index});
  final String warriorId;
  final int index;
}

/// Acheter une option payante (mutation, bénédiction).
final class AddOption extends CreationAction {
  const AddOption({required this.warriorId, required this.optionId});
  final String warriorId;
  final String optionId;
}

final class RemoveOption extends CreationAction {
  const RemoveOption({required this.warriorId, required this.optionId});
  final String warriorId;
  final String optionId;
}

/// Réintégrer dans la bande la dernière figurine retirée (correction d'une
/// saisie, F07) : l'entrée de retrait la plus récente du journal est effacée.
/// Refusé si la bande dépasse alors une limite (ex. un autre Héros a pris sa
/// place).
final class ReinstateWarrior extends CreationAction {
  const ReinstateWarrior(this.warriorId);
  final String warriorId;
}
