/// Nature d'une erreur de règle, pour les tests et l'interface.
enum ViolationCode {
  // Structure des actions.
  unknownWarbandType,
  unknownWarriorType,
  wrongWarriorKind,
  unknownWarrior,
  duplicateWarriorId,
  invalidStartingGold,
  noSuchItem,

  // Composition de la bande (Livre de règles : création de bande).
  missingLeader,
  tooFewWarriors,
  tooManyWarriors,
  tooManyHeroes,
  typeMaximum,
  typeMinimum,
  groupSize,
  constraint,
  negativeTreasury,

  // Équipement (Livre de règles : équipement).
  noEquipmentAllowed,
  itemNotInList,
  itemRestricted,
  itemExcluded,
  pairNotAvailable,
  invalidBaseItem,
  tooManyMeleeWeapons,
  tooManyMissileWeapons,
  duplicateMissileWeapon,

  // Options payantes (mutations, bénédictions).
  optionsNotAllowed,
  unknownOption,
  duplicateOption,
  optionsBelowMinimum,

  // Progression (SPEC §2.3 : saisie manuelle par le joueur).
  invalidValue,
  nothingToRecord,
  noExperience,
  notAHero,
  skillNotAllowed,
  duplicateSkill,
  noSpells,
  spellNotInList,
  duplicateSpell,
  noStartingSpellLeft,
  // Trésor et achats entre les parties (V2-3).
  warbandStarted,
  warbandNotStarted,
  rarityRollMissing,
  rarityRollTooLow,
  recruitRollMissing,
  recruitRollTooLow,
  priceRequired,
  invalidGold,
  noSuchStashItem,
  notEnoughStashItems,
  // Après la partie (V2-4).
  unresolvedEffect,
  invalidRoll,
  tooManyRolls,
  notEnoughWyrdstone,
  leaderPresent,
  wrongSuccessor,
  newLeaderForbidden,
  invalidCustomItem,
  alreadyExplored,
  promotionNotAllowed,
  invalidSkillListChoice,

  // Francs-tireurs (lot B).
  hiredSwordNotAllowed,
  hiredSwordDuplicate,
  hiredSwordExcluded,
  hiredSwordEquipment,
  upkeepAlreadyPaid,
  notAHiredSword,

  // Statut des guerriers (F07, SPEC §2.5 : mort ou renvoyé).
  warriorRetired,
  invalidRetirement,
  notRetired,
  leaderRetired,

  // Campagnes (F14 à F16).
  campaignFinished,
  gameInProgress,
  noWarbandEngaged,
  warbandNotEnrolled,
  winnerNotEngaged,
  warbandInOpenGame,
  gameAlreadyClosed,
  alreadyEnrolled,

  // Avertissements non bloquants (l'action est acceptée).
  racialMaximum,
  henchmanStatLimit,
  skillRestriction,
}

/// Une règle non respectée, avec un message en français destiné au joueur.
class RuleViolation {
  const RuleViolation(this.code, this.message, {this.subject});

  final ViolationCode code;
  final String message;

  /// Id du guerrier ou du type de guerrier concerné, `null` pour la bande.
  final String? subject;

  /// Clé de comparaison : même règle, même sujet (le message peut changer
  /// avec les nombres).
  (ViolationCode, String?) get key => (code, subject);

  @override
  bool operator ==(Object other) =>
      other is RuleViolation && other.code == code && other.subject == subject && other.message == message;

  @override
  int get hashCode => Object.hash(code, subject, message);

  @override
  String toString() => message;
}
