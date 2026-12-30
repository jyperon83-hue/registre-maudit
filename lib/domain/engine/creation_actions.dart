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

/// Engager un franc-tireur (lot B, common/hired_swords.json). Le prix est
/// celui de sa fiche (selon la bande) ; [price] le remplace quand il varie
/// (ex. Ninja : 70 + 3D6 co) ou ne se paie pas en or (0).
final class HireSword extends CreationAction {
  const HireSword({required this.id, required this.typeId, this.name = '', this.price});
  final String id;
  final String typeId;
  final String name;
  final int? price;
}

/// Ajouter ou retirer des membres d'un groupe d'hommes de main (F04).
final class SetGroupSize extends CreationAction {
  const SetGroupSize({required this.warriorId, required this.size, this.recruitRoll});
  final String warriorId;
  final int size;

  /// Bande commencée, groupe avec de l'expérience : résultat du 2D6 des
  /// recrues disponibles (Livre de règles, « New recruits and existing
  /// Henchmen groups »).
  final int? recruitRoll;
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
  const AddEquipment({required this.warriorId, required this.item, this.rarity, this.price});
  final String warriorId;
  final OwnedItem item;

  /// Bande commencée, objet rare : jet de rareté saisi.
  final RarityRoll? rarity;

  /// Prix payé par figurine, s'il diffère du prix de la liste (objet rare à
  /// prix variable).
  final int? price;
}

/// Retirer l'objet à la position [index] de l'équipement. Bande commencée :
/// il est vendu à moitié prix, ou mis en réserve si [toStash].
final class RemoveEquipment extends CreationAction {
  const RemoveEquipment({required this.warriorId, required this.index, this.toStash = false});
  final String warriorId;
  final int index;
  final bool toStash;
}

/// Jet de rareté d'un objet rare (Livre de règles, « Availability ») :
/// [roll] est le 2D6 lancé par le joueur, [heroId] le Héros qui cherche
/// (ses compétences peuvent modifier le jet). [exempt] : l'objet est commun
/// pour cette bande (exception écrite dans ses règles).
final class RarityRoll {
  const RarityRoll({required int this.roll, this.heroId}) : exempt = false;
  const RarityRoll.exempt() : roll = null, heroId = null, exempt = true;
  final int? roll;
  final String? heroId;
  final bool exempt;
}

/// Début de la campagne de la bande (sa première partie) : le trésor restant
/// ouvre le journal d'or.
final class StartWarband extends CreationAction {
  const StartWarband();
}

/// Revenu ou ajustement saisi par le joueur ([amount] négatif : dépense).
final class AddGold extends CreationAction {
  const AddGold({required this.kind, required this.amount, this.label = ''});
  final GoldKind kind;
  final int amount;
  final String label;
}

/// Achat d'un objet du comptoir pour la réserve ([count] exemplaires).
final class BuyToStash extends CreationAction {
  const BuyToStash({required this.item, this.count = 1, this.rarity, this.price});
  final OwnedItem item;
  final int count;
  final RarityRoll? rarity;

  /// Prix payé par exemplaire, s'il diffère du prix du comptoir.
  final int? price;
}

/// Vend un objet de la réserve à moitié de son prix de base.
final class SellFromStash extends CreationAction {
  const SellFromStash(this.index);
  final int index;
}

/// Donne un objet de la réserve à un guerrier : un exemplaire par figurine
/// active du groupe.
final class EquipFromStash extends CreationAction {
  const EquipFromStash({required this.warriorId, required this.index});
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

/// Ajoute un objet libre (artefact, objet de quête) saisi par le joueur :
/// gratuit, sans jet de rareté ni liste d'équipement (retours de test du
/// 30/12/2026). Donné au guerrier [warriorId], ou mis en réserve s'il est
/// `null` (bande commencée).
final class AddCustomItem extends CreationAction {
  const AddCustomItem({this.warriorId, required this.name, this.note = ''});
  final String? warriorId;
  final String name;
  final String note;
}

/// Retire un objet libre de la réserve (perdu, donné, échangé) : il n'a pas
/// de prix, donc rien n'est inscrit au journal d'or.
final class DiscardFromStash extends CreationAction {
  const DiscardFromStash(this.index);
  final int index;
}
