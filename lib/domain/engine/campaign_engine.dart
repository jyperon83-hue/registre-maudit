// Règles de gestion des campagnes (lot L4, F14 à F17), en Dart pur.
//
// Ce ne sont pas des règles de jeu Mordheim mais l'organisation de
// l'historique décrite par la spécification (SPEC §4 F14 à F17, §5.4) :
// - une partie est enregistrée avec ses bandes engagées, puis clôturée ;
// - une seule partie en cours à la fois dans une campagne, pour que les
//   instantanés se suivent dans l'ordre des parties ;
// - instantané « création » (partie 0) d'une bande quand elle joue sa
//   première partie de la campagne, puis un instantané par partie clôturée.

import '../models/campaign/campaign.dart';
import 'rule_violation.dart';

/// Un point du graphique de valeur de bande (F17).
typedef RatingPoint = ({int gameNumber, int rating});

class CampaignEngine {
  const CampaignEngine();

  /// Numéro de la prochaine partie.
  int nextGameNumber(List<CampaignGame> games) => games.fold(0, (m, g) => g.number > m ? g.number : m) + 1;

  /// Partie en cours (non clôturée) de la campagne, s'il y en a une.
  CampaignGame? openGame(List<CampaignGame> games) => games.where((g) => !g.isClosed).firstOrNull;

  /// Contrôle l'enregistrement d'une nouvelle partie (F15).
  List<RuleViolation> checkNewGame({
    required Campaign campaign,
    required List<CampaignGame> games,
    required Set<String> enrolled,
    required List<String> engaged,
    String? winnerId,
  }) => [
    if (campaign.status == CampaignStatus.finished)
      const RuleViolation(ViolationCode.campaignFinished, 'La campagne est terminée.'),
    if (openGame(games) case final open?)
      RuleViolation(
        ViolationCode.gameInProgress,
        'La partie ${open.number} est en cours : clôturez-la avant d\'en enregistrer une autre.',
      ),
    if (engaged.isEmpty) const RuleViolation(ViolationCode.noWarbandEngaged, 'Choisissez au moins une bande engagée.'),
    for (final id in engaged.where((id) => !enrolled.contains(id)))
      RuleViolation(ViolationCode.warbandNotEnrolled, 'Cette bande n\'est pas inscrite à la campagne.', subject: id),
    if (winnerId != null && !engaged.contains(winnerId))
      const RuleViolation(ViolationCode.winnerNotEngaged, 'Le vainqueur doit être une des bandes engagées.'),
  ];

  /// Contrôle le changement de vainqueur d'une partie.
  List<RuleViolation> checkWinner(CampaignGame game, String? winnerId) => [
    if (winnerId != null && !game.warbandIds.contains(winnerId))
      const RuleViolation(ViolationCode.winnerNotEngaged, 'Le vainqueur doit être une des bandes engagées.'),
  ];

  /// Contrôle la clôture d'une partie.
  List<RuleViolation> checkClose(CampaignGame game) => [
    if (game.isClosed)
      RuleViolation(ViolationCode.gameAlreadyClosed, 'La partie ${game.number} est déjà clôturée.', subject: game.id),
  ];

  /// Contrôle l'inscription d'une bande en cours de campagne (F14).
  List<RuleViolation> checkEnroll(Campaign campaign, String? currentCampaignId) => [
    if (campaign.status == CampaignStatus.finished)
      const RuleViolation(ViolationCode.campaignFinished, 'La campagne est terminée.'),
    if (currentCampaignId != null)
      const RuleViolation(ViolationCode.alreadyEnrolled, 'Cette bande est déjà inscrite à une campagne.'),
  ];

  /// Contrôle le retrait d'une bande de la campagne (F14) : pas pendant une
  /// partie en cours où elle est engagée.
  List<RuleViolation> checkWithdraw(String warbandId, List<CampaignGame> games) => [
    if (openGame(games) case final open? when open.warbandIds.contains(warbandId))
      RuleViolation(
        ViolationCode.warbandInOpenGame,
        'Cette bande est engagée dans la partie ${open.number}, en cours : clôturez-la d\'abord.',
        subject: warbandId,
      ),
  ];

  /// Bandes engagées qui n'ont pas encore d'instantané « création » dans la
  /// campagne : il est pris à l'enregistrement de leur première partie.
  List<String> needCreationSnapshot(List<String> engaged, List<WarbandSnapshot> snapshots) => [
    for (final id in engaged)
      if (!snapshots.any((s) => s.warbandId == id && s.isCreation)) id,
  ];

  /// Partie en cours dans laquelle la bande est engagée : les saisies d'XP et
  /// de progression y sont rattachées (F08, F13).
  CampaignGame? openGameFor(String warbandId, List<CampaignGame> games) =>
      games.where((g) => !g.isClosed && g.warbandIds.contains(warbandId)).firstOrNull;

  /// Évolution de la valeur de chaque bande (F17) : un point par instantané,
  /// création comprise, dans l'ordre des parties.
  Map<String, List<RatingPoint>> ratingSeries(List<WarbandSnapshot> snapshots) {
    final out = <String, List<RatingPoint>>{};
    for (final s in [...snapshots]..sort((a, b) => a.gameNumber.compareTo(b.gameNumber))) {
      out.putIfAbsent(s.warbandId, () => []).add((gameNumber: s.gameNumber, rating: s.rating));
    }
    return out;
  }

  /// Nombre de parties jouées (clôturées) par chaque bande.
  int gamesPlayed(String warbandId, List<CampaignGame> games) =>
      games.where((g) => g.isClosed && g.warbandIds.contains(warbandId)).length;

  /// Campagne partagée (lot D, SPEC §6.4) : bandes engagées dont l'après-partie
  /// n'est pas encore reçue.
  List<String> awaitingReport(CampaignGame game) => [
    for (final id in game.warbandIds)
      if (!game.reported.contains(id)) id,
  ];

  /// Campagne partagée : l'organisateur clôture la partie d'office quand toutes
  /// les bandes engagées ont rendu leur après-partie.
  bool readyToClose(CampaignGame game) => !game.isClosed && awaitingReport(game).isEmpty;
}
