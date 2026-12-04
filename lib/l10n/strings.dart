/// Textes de l'interface. L'application est en français uniquement (SPEC §4).
abstract final class Strings {
  /// Nom provisoire : le nom public est un point ouvert (SPEC §7).
  static const appTitle = 'Feuille de bande';

  /// Mention obligatoire (SPEC §7, stratégie B).
  static const disclaimer = 'Application non officielle, non affiliée à Games Workshop.';

  static const loadingRules = 'Chargement des règles…';
  static const rulesErrorTitle = 'Données de règles invalides';
  static const rulesErrorIntro =
      "L'application ne peut pas démarrer : les fichiers de règles contiennent les erreurs suivantes.";

  // Accueil (F01)
  static const myWarbands = 'Mes bandes';
  static const newWarband = 'Nouvelle bande';
  static const noWarband = 'Aucune bande pour l\'instant.\nCréez votre première bande.';
  static const noCampaign = 'Hors campagne';
  static const rating = 'Valeur';
  static const treasury = 'Trésor';
  static const about = 'À propos';
  static const deleteWarband = 'Supprimer la bande';
  static String deleteWarbandConfirm(String name) =>
      'Supprimer définitivement « $name » ? Cette action ne peut pas être annulée.';

  // Création (F02)
  static const warbandType = 'Type de bande';
  static const warbandName = 'Nom de la bande';
  static const startingGold = 'Budget de départ (co)';
  static const create = 'Créer';
  static const nameRequired = 'Donnez un nom à la bande.';
  static const goldInvalid = 'Saisissez un nombre positif.';

  // Bande (F03 à F06)
  static const heroes = 'Héros';
  static const henchmen = 'Hommes de main';
  static const recruitHero = 'Recruter un Héros';
  static const recruitHenchmen = 'Recruter un groupe';
  static const models = 'Figurines';
  static const validWarband = 'Bande valide';
  static const undo = 'Annuler';
  static const rename = 'Renommer';
  static const noHero = 'Aucun Héros.';
  static const noHenchmen = 'Aucun groupe.';
  static String undone(String label) => 'Annulé : $label';

  // Guerrier (F04, F05, F07)
  static const profile = 'Profil';
  static const experience = 'Expérience';
  static const equipment = 'Équipement';
  static const buyEquipment = 'Acheter de l\'équipement';
  static const noEquipment = 'Aucun équipement.';
  static const noEquipmentAllowed = 'Ne peut porter aucun équipement.';
  static const skills = 'Compétences';
  static const spells = 'Sorts';
  static const noSkill = 'Aucune compétence.';
  static const noSpell = 'Aucun sort.';
  static const skillLists = 'Listes accessibles';
  static const specialRules = 'Règles spéciales';
  static const status = 'Statut';
  static const active = 'Actif';
  static const groupSize = 'Effectif du groupe';
  static const dismiss = 'Renvoyer';
  static const options = 'Options';
  static const addOption = 'Ajouter';
  static const notes = 'Remarques';
  static const free = 'gratuit';
  static const pair = 'la paire';
  static const chooseBase = 'Arme de base';

  // Expérience et progression (F08 à F13)
  static const recordExperience = 'Saisir l\'expérience';
  static const experienceIntro =
      'XP gagnés lors de la partie, par Héros et par groupe : +1 de survie proposé, ajoutez les XP du scénario. '
      'Les seuils de progression restent à suivre vous-même.';
  static const gameDate = 'Date de la partie';
  static const noExperienceGain = 'Ne gagne pas d\'expérience';
  static const save = 'Enregistrer';
  static const saveAnyway = 'Enregistrer quand même';
  static const progression = 'Progression';
  static const addXp = 'XP';
  static const statGain = 'Caractéristique';
  static const addSkill = 'Compétence';
  static const addSpell = 'Sort';
  static const ladsGotTalent = 'Le gars a du talent';
  static const promote = 'Promouvoir';
  static const history = 'Historique';
  static const noHistory = 'Aucune progression saisie.';
  static const racialMax = 'Max';
  static const promotedHero = 'Héros (promu)';
  static const chooseSkillLists = 'Listes de compétences';
  static const spellRollHint = 'Choisissez le sort obtenu avec votre dé (D6).';
  static const owned = 'déjà acquis';
  static const xpGained = 'XP gagnés';
  static const gain = 'Gain';
  static String chooseLists(int n) => 'Choisissez $n listes de compétences.';
  static String experienceSaved(String date) => 'Expérience : partie du $date';

  // Dialogues
  static const cancel = 'Annuler';
  static const confirm = 'Confirmer';
  static const recruit = 'Recruter';
  static const buy = 'Acheter';
  static const name = 'Nom';
  static const optionalName = 'Nom (facultatif)';
  static const total = 'Total';

  static String co(int gold) => '$gold co';
  static String xp(int xp) => '$xp XP';

  /// Date au format français, ex. « 04/12/2026 ».
  static String date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  static String grade(String label) => 'Grade $label';
}
