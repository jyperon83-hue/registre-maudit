/// Textes de l'interface. L'application est en français uniquement (SPEC §4).
abstract final class Strings {
  /// Nom provisoire : le nom public est un point ouvert (SPEC §7).
  static const appTitle = 'Le Registre maudit';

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
  static String deleteWarbandConfirm(String name, {String? campaign}) =>
      'Supprimer définitivement « $name » ? Cette action ne peut pas être annulée.'
      '${campaign == null ? '' : '\n\nElle est inscrite à la campagne « $campaign » : son historique dans '
                'cette campagne (instantanés, parties jouées) sera aussi effacé.'}';

  // Création (F02)
  static const warbandType = 'Type de bande';
  static const allowedGrades = 'Grades proposés';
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
  static const dismiss = 'Annuler le recrutement';

  // Statut d'un guerrier (F07, SPEC §2.5)
  static const retire = 'Retirer de la bande';
  static const reinstate = 'Réintégrer';
  static const retired = 'Retiré';
  static const retiredSection = 'Retirés de la bande';
  static const retireReason = 'Motif';
  static const retireCount = 'Figurines retirées';
  static const retireExplain =
      'Le guerrier ne compte plus dans l\'effectif, les limites ni la valeur de bande. '
      'L\'or dépensé pour lui n\'est pas rendu, et son équipement est perdu.';
  static const reinstateExplain = 'Pour corriger une erreur : la dernière figurine retirée revient dans la bande.';
  static String retiredMembers(int n) => '$n retiré${n > 1 ? 's' : ''}';
  static String activeMembers(int n) => '$n actif${n > 1 ? 's' : ''}';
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
  static const startingSpell = 'Sort de départ';

  // Parties libres (V2-1)
  static const freeGames = 'Parties libres';
  static const freeGamesIntro =
      'Parties jouées hors campagne : elles sont seulement notées et ne modifient pas la bande.';
  static const noFreeGame = 'Aucune partie libre.';
  static const addFreeGame = 'Noter une partie';
  static const opponent = 'Adversaire';
  static const result = 'Résultat';
  static const deleteFreeGame = 'Supprimer cette partie ?';
  static const delete = 'Supprimer';
  static String freeGamesCount(int n) => n == 0 ? freeGames : '$freeGames ($n)';
  static const chooseStartingSpell = 'Choisir un sort de départ';
  static const startingSpellsPending = 'Sorts de départ à tirer : ouvrez la feuille de bande';
  static String startingSpellsToChoose(String name, int n) =>
      '$name : ${n > 1 ? '$n sorts de départ' : 'sort de départ'} à tirer (lancez votre D6 et choisissez le sort).';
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
  static String gameNumber(int n) => 'Partie $n';
  static String experienceForGame(int n) => 'Expérience : partie $n';
  static String linkedToGame(int n) => 'Saisies rattachées à la partie $n, en cours.';

  // Campagnes (F14 à F17)
  static const campaigns = 'Campagnes';
  static const warbandsTab = 'Bandes';
  static const homeTab = 'Accueil';
  static const homeTagline = 'Bandes, campagnes et parties, hors ligne.';
  static const resume = 'Reprendre';
  static String resumeGame(String campaign, int number) => 'Partie $number en cours · $campaign';
  static const chooseWarband = 'Choisir une bande';
  static const theme = 'Thème';
  static const themeDark = 'Sombre';
  static const themeLight = 'Clair';
  static const newCampaign = 'Nouvelle campagne';
  static const noCampaigns = 'Aucune campagne pour l\'instant.\nCréez une campagne et inscrivez-y vos bandes.';
  static const campaignName = 'Nom de la campagne';
  static const startDate = 'Date de début';
  static const campaignNotes = 'Notes';
  static const startingWarbands = 'Bandes de départ';
  static const noFreeWarband = 'Toutes vos bandes sont déjà dans une campagne.';
  static const campaign = 'Campagne';
  static const enrolledWarbands = 'Bandes inscrites';
  static const noEnrolled = 'Aucune bande inscrite.';
  static const enroll = 'Inscrire une bande';
  static const withdraw = 'Retirer de la campagne';
  static String withdrawConfirm(String name) =>
      'Retirer « $name » de la campagne ? La bande est conservée, ainsi que ses instantanés.';
  static const games = 'Parties';
  static const noGames = 'Aucune partie jouée.';
  static const newGame = 'Nouvelle partie';
  static const engagedWarbands = 'Bandes engagées';
  static const winner = 'Vainqueur';
  static const noWinner = 'Aucun (facultatif)';
  static const inProgress = 'en cours';
  static const closed = 'clôturée';
  static const closeGame = 'Clôturer la partie';
  static String closeGameConfirm(int n) =>
      'Clôturer la partie $n ? L\'état de chaque bande engagée est enregistré tel quel et ne pourra plus être '
      'modifié ; les saisies faites jusqu\'ici ne pourront plus être annulées.';
  static String gameClosed(int n) => 'Partie $n clôturée : instantanés enregistrés.';
  static String gameRecorded(int n) => 'Partie $n enregistrée.';
  static const ratingChart = 'Évolution de la valeur de bande';
  static const chartEmpty = 'Le graphique apparaît après la première partie.';
  static const gamesPlayed = 'Parties';
  static const totalXp = 'XP';
  static const finishCampaign = 'Terminer la campagne';
  static const reopenCampaign = 'Reprendre la campagne';
  static const deleteCampaign = 'Supprimer la campagne';
  static String deleteCampaignConfirm(String name) =>
      'Supprimer « $name », ses parties et ses instantanés ? Les bandes sont conservées, hors campagne. '
      'Cette action ne peut pas être annulée.';
  static const editCampaign = 'Modifier';
  static const warbandHistory = 'Historique de la bande';
  static const noSnapshot = 'Aucun instantané : ils sont enregistrés quand la bande joue une partie de campagne.';
  static const currentState = 'État actuel';
  static const readOnly = 'lecture seule';
  static const viewSnapshot = 'Voir';
  static String snapshotTitle(int gameNumber) => gameNumber == 0 ? 'Création' : 'Après la partie $gameNumber';
  static const recordGameXp = 'Saisir l\'expérience';
  static const xpEntered = 'XP saisis';
  static const xpAlreadyEntered = 'XP déjà saisis pour cette partie : une nouvelle saisie s\'ajoute à la première.';
  static const xpNotEntered = 'XP à saisir';
  static const optionalCampaign = 'Campagne (facultatif)';
  static const winnerMark = 'vainqueur';
  static String campaignSummary(int warbands, int games) =>
      '$warbands bande${warbands > 1 ? 's' : ''} · $games partie${games > 1 ? 's' : ''}';

  // Export et sauvegarde (F18, F19)
  static const exportPdf = 'Feuille de bande (PDF)';
  static const exportWarband = 'Fichier de bande (à importer)';
  static const share = 'Partager';
  static const shareTitle = 'Partager la bande';
  static const exportPdfHint = 'À lire ou imprimer';
  static const exportWarbandHint = 'Un autre joueur l\'importe dans l\'application, ou vous la gardez en sauvegarde';
  static const exportCampaign = 'Sauvegarder la campagne (fichier)';
  static const importFile = 'Importer une sauvegarde';
  static const importAction = 'Importer';
  static const importFailed = 'Import impossible';
  static const exportFailed = 'Export impossible';
  static const copySuffix = ' (copie)';
  static const licenses = 'Licences des logiciels';
  static String importTitle(String kind) => 'Importer : ${kind.toLowerCase()}';
  static String importSummary({
    required String title,
    required int warbands,
    required int games,
    required int snapshots,
    required bool campaign,
    required bool asCopy,
  }) => [
    campaign
        ? '« $title » : ${campaignSummary(warbands, games)}, $snapshots instantané${snapshots > 1 ? 's' : ''}.'
        : '« $title ».',
    if (asCopy) 'Elle existe déjà sur ce téléphone : elle sera importée comme copie, avec « (copie) » ajouté aux noms.',
  ].join('\n\n');
  static String imported(String title) => '« $title » importée.';

  // Dialogues
  static const cancel = 'Annuler';
  static const confirm = 'Confirmer';
  static const ok = 'OK';
  static const recruit = 'Recruter';
  static const buy = 'Acheter';
  static const name = 'Nom';
  static const optionalName = 'Nom (facultatif)';
  static const total = 'Total';

  static const injury = 'Blessure grave';

  // Après la partie (V2-4)
  static const postBattle = 'Après la partie';
  static const postBattleIntro =
      'Lancez vos dés et saisissez les résultats : l\'application applique les tables. Chaque étape s\'annule '
      'comme toute saisie.';
  static const closingIntro =
      'Clôture de la partie : passez les 6 étapes avec « Suivant », puis « Terminer ». Revenir en arrière annule la clôture.';
  static const previous = 'Précédent';
  static const next = 'Suivant';
  static const finish = 'Terminer';
  static String stepOf(int n, int total, String title) => 'Étape $n/$total · ${title.substring(3)}';
  static const stepInjuries = '1. Blessures graves';
  static const stepExperience = '2. Expérience';
  static const stepExploration = '3. Exploration';
  static const stepSale = '4. Vente de la malepierre';
  static const stepPurchases = '5. Entretien, achats et recrutement';
  static const stepSuccession = '6. Succession du chef';
  static const outOfAction = 'Hors de combat';
  static const noInjuryYet = 'Aucune blessure saisie pour cette partie.';
  static String injuryRoll(String name) => 'Blessure de $name : D66';
  // Retours de test (point 8) : un D66 se saisit dé par dé, chacun de 1 à 6.
  static const d66Tens = '1er dé (dizaines)';
  static const d66Units = '2e dé (unités)';
  static const d66DieRange = 'De 1 à 6';
  static String d66Result(int roll, String? name) => 'Résultat : $roll${name == null ? '' : ' ($name)'}';
  static String rollFor(String roll, String source) => '$roll pour « $source »';
  static String rollRange(int min, int max) => 'Résultat de $min à $max';
  static const rerollResult = 'Ce résultat se relance (blessures multiples) : saisissez un nouveau jet.';
  static String multipleCount(String roll) => 'Nombre de blessures supplémentaires ($roll)';
  static const applyResults = 'Appliquer';
  static const resultsTitle = 'Résultat';
  static String henchmenOutOfAction(String name) => '$name : membres hors de combat';
  static const henchmenRollsHint = 'Un D6 par membre hors de combat, ex. 1 4 6.';
  static String henchmenDead(int n) => n == 0 ? 'Aucun mort : tous reviennent.' : '$n retiré(s) définitivement (1-2).';
  static const explorationDiceHint = 'Vos dés d\'exploration, ex. 3 3 5.';
  static String explorationDiceCount(int n) => 'Dés à lancer : $n (Héros debout, +1 si vainqueur ; 6 au plus).';
  static String explorationTotal(int total, int shards) => 'Total $total : $shards fragment(s) de malepierre.';
  static const noLocation = 'Aucun multiple : pas de lieu particulier.';
  static const recordExploration = 'Enregistrer l\'exploration';
  static const manualEffectsTitle = 'À reporter vous-même';
  static String wyrdstoneStock(int n) => 'Malepierre gardée : $n fragment(s).';
  static String sellWyrdstone(int n, int gold) => 'Vendre $n fragment(s) : +$gold co';
  static const noWyrdstone = 'Aucun fragment à vendre.';
  static const openTreasury = 'Trésor, réserve et comptoir';
  static const openWarband = 'Feuille de bande (recruter, équiper)';
  static const leaderPresentText = 'La bande a son chef.';
  static const successionHint = 'Meilleur Commandement, puis le plus d\'XP ; égalité : départagez au D6.';
  static const successionTie = 'Égalité entre les premiers : lancez un D6 pour les départager.';
  static const designateLeader = 'Désigner chef';
  static const customItem = 'Artefact / objet de quête';
  static const addCustomItem = 'Ajouter un artefact / objet de quête';
  static const customItemName = 'Nom de l\'objet';
  static const customItemNote = 'Description (facultatif)';
  static const customItemHint = 'Objet libre : gratuit, sans jet de rareté ni liste d\'équipement.';
  static const discard = 'Retirer';
  static const explorationDone = 'L\'exploration de cette partie est enregistrée : une seule par partie.';
  static const warbandCollapsed = 'Sans successeur possible, la bande s\'effondre.';
  static const notSuccessor = 'Ne peut pas prendre la tête (règle de succession).';
  static String successorSpells(String leader) =>
      'Le nouveau chef garde ses propres listes : il ne lance pas les sorts du chef d\'origine ($leader).';
  static String successorMayLearnMagic(String leader) =>
      'Il pourra choisir un sort de la liste du chef d\'origine ($leader) à sa première progression, '
      'depuis sa fiche.';
  static String newLeader(String name) => 'Nouveau chef : $name';
  static String ldXp(int ld, int xp) => 'Cd $ld · $xp XP';
  static const openPostBattle = 'Après la partie (blessures, exploration…)';

  // Trésor, réserve et comptoir (V2-3)
  static const treasuryAndStash = 'Trésor et réserve';
  static const goldJournal = 'Journal d\'or';
  static const noGoldEntry = 'Aucune ligne pour l\'instant.';
  static const startCampaign = 'Commencer la campagne';
  static const startCampaignHint =
      'La bande commence sa campagne à sa première partie (automatique pour une partie de campagne). Ensuite, '
      'les achats et recrutements sont payés au journal d\'or, l\'équipement retiré est vendu à moitié prix ou '
      'mis en réserve, et les objets rares demandent un jet de rareté.';
  static const startCampaignConfirm =
      'Les dépenses ne seront plus remboursées : l\'équipement retiré sera vendu à moitié prix ou mis en réserve.';
  static const notStartedYet = 'Bande en création : le trésor est le budget de départ moins les dépenses.';
  static const addIncome = 'Ajouter un revenu';
  static const addAdjustment = 'Corriger le trésor';
  static const amount = 'Montant (co)';
  static const adjustmentHint = 'Négatif pour retirer de l\'or.';
  static const reason = 'Motif';
  static const stash = 'Réserve';
  static const wyrdstone = 'Malepierre';
  static String shards(int n) => '$n fragment${n > 1 ? 's' : ''}';
  static String stashCount(int n) => '$n objet${n > 1 ? 's' : ''}';
  static const emptyStash = 'La réserve est vide.';
  static const buyAtTradingPost = 'Acheter au comptoir';
  static const tradingPost = 'Comptoir';
  static const sell = 'Vendre';
  static const giveTo = 'Donner à…';
  static const toStash = 'Mettre en réserve';
  static const removeItemTitle = 'Retirer cet objet ?';
  static String sellFor(int gold) => 'Vendre (+$gold co)';
  static const stashKeep = 'L\'objet est gardé pour plus tard, sans or rendu.';
  static const rareItem = 'Objet rare';
  static String rareLevel(int n) => 'Rare $n';
  static String rarityRollIntro(String item, int n) =>
      '« $item » est Rare $n : lancez 2D6. Il est disponible si le '
      'résultat est au moins $n.';
  static const rarityRoll = 'Résultat des 2D6';
  static const searchingHero = 'Héros qui cherche';
  static const noSearchingHero = 'Aucun';
  static String rarityTotal(int total, int n) =>
      total >= n ? 'Jet de $total : disponible.' : 'Jet de $total : pas disponible.';
  static const exemptRarity = 'Commun pour ma bande (règle de la bande, sans jet)';
  static const pricePaid = 'Prix payé par objet (co)';
  static const pricePaidHint = 'Le prix des objets rares varie : saisissez le prix demandé.';
  static const quantity = 'Quantité';
  static String recruitRollIntro(int xp) =>
      'Le groupe a $xp XP : lancez 2D6 (expérience totale des recrues '
      'disponibles). Chaque recrue apporte $xp XP et coûte 2 co de plus par XP.';
  static const recruitRoll = 'Résultat des 2D6';
  static const cannotRefund = 'Campagne commencée : l\'or n\'est plus rendu.';
  static String treasuryNow(int gold) => 'Trésor : $gold co';

  // Francs-tireurs (lot B).
  static const hiredSwords = 'Francs-tireurs';
  static const noHiredSword = 'Aucun franc-tireur.';
  static const hireSword = 'Engager un franc-tireur';
  static const hire = 'Engager';
  static const hiredSword = 'Franc-tireur';
  static const hiredSwordRules = 'Règles des francs-tireurs';
  static const showAllHiredSwords = 'Afficher aussi ceux que la bande ne peut pas engager';
  static const noHiredSwordShown = 'Aucun franc-tireur pour ces grades.';
  static const hirePriceLabel = 'Prix payé (co)';
  static const providedEquipment = 'Équipement fourni';
  static const companions = 'Montures et compagnons';
  static const hiredBy = 'Qui peut l\'engager';
  static const source = 'Source';
  static const missingData = 'Donnée manquante';
  static const upkeepTitle = 'Entretien des francs-tireurs';
  static const upkeepExplain =
      'Livre de règles : l\'entretien est payé après chaque bataille, la première comprise. S\'il n\'est pas payé, '
      'le franc-tireur part et son expérience est perdue.';
  static const payUpkeep = 'Payer';
  static const releaseHiredSword = 'Le laisser partir';
  static const upkeepPaid = 'Entretien payé';
  static const leavesAfterBattle = 'Engagé pour une seule bataille : il quitte la bande.';
  static const noUpkeepDue = 'Aucun entretien à payer.';
  static String upkeepLabel(int? gold, String? note) => gold == null ? (note ?? 'aucun') : '$gold co';
  static String hireLine(String hire, String upkeep) => 'Engagement $hire · entretien $upkeep';

  static String co(int gold) => '$gold co';
  static String xp(int xp) => '$xp XP';

  /// Date au format français, ex. « 04/12/2026 ».
  static String date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  static String grade(String label) => 'Grade $label';

  // Campagne partagée en réseau local (lot D)
  static const shareCampaign = 'Ouvrir au partage';
  static const stopSharing = 'Arrêter le partage';
  static const leaveSharedCampaign = 'Quitter la campagne partagée';
  static const joinCampaign = 'Rejoindre une campagne';
  static const playerName = 'Votre nom de joueur';
  static const playerNameHint = 'Montré aux autres joueurs de la campagne.';
  static const shareCode = 'Code de la campagne';
  static const shareCodeHint = '6 chiffres, donnés par l\'organisateur.';
  static const hostAddress = 'Adresse de l\'organisateur';
  static const hostAddressHint = 'Ex. 192.168.1.20:47474';
  static const foundCampaigns = 'Campagnes trouvées sur le réseau';
  static const searchingCampaigns = 'Recherche sur le réseau local…';
  static const noCampaignFound =
      'Aucune campagne trouvée. Sur un partage de connexion, saisissez l\'adresse affichée par l\'organisateur.';
  static const chooseYourWarband = 'Votre bande';
  static const join = 'Rejoindre';
  static const joined = 'Campagne rejointe.';
  static const refresh = 'Actualiser';
  static const sendWarband = 'Envoyer ma bande';
  static const warbandSent = 'Bande envoyée à l\'organisateur.';
  static const shareHosting = 'Campagne partagée : vous êtes l\'organisateur';
  static const shareMember = 'Campagne partagée';
  static const reportDone = 'Après-partie rendue';
  static const reportAwaited = 'Après-partie attendue';
  static const hostCloses =
      'L\'organisateur clôture la partie quand toutes les bandes engagées ont rendu leur après-partie.';
  static const notConnected = 'Pas de réponse de l\'organisateur';
  static const sharedLocalNote =
      'Gardez l\'application ouverte pendant la soirée : les autres joueurs s\'y connectent.';
  static const leaveSharedConfirm =
      'La copie de la campagne et les bandes des autres joueurs sont supprimées de ce téléphone. Vos bandes restent.';
  static const stopSharingConfirm =
      'Les autres joueurs ne pourront plus se connecter. La campagne et ses bandes restent sur ce téléphone.';
  static const warbandOwnedElsewhere = 'Cette bande appartient à un autre joueur.';
  static const warbandNotEngaged = 'Cette bande n\'est pas engagée dans cette partie.';
  static const campaignFinishedShare = 'La campagne est terminée.';
  static const warbandInOtherCampaign = 'Cette bande est déjà inscrite à une autre campagne.';
  static String shareDetails(String code, String addresses) => 'Code $code · $addresses';
  static String ownedBy(String owner) => 'Bande de $owner · lecture seule';
  static String lastSync(DateTime t) =>
      'Mise à jour à ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  static String forceClose(List<String> names) =>
      'Après-partie pas encore rendue : ${names.join(', ')}. Clôturer avec la dernière version reçue de ces bandes ?';
  static String autoClosed(int n) => 'Partie $n clôturée : toutes les après-parties sont rendues.';
}
