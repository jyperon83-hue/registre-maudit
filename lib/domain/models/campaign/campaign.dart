// Campagnes, parties et instantanés de bande (lot L4, F14 à F17).
//
// SPEC §5.4 : une campagne regroupe plusieurs bandes ; chaque partie sert de
// repère temporel à la saisie d'XP ; un instantané est une copie figée de la
// bande, jamais modifiée après son enregistrement.

import 'package:freezed_annotation/freezed_annotation.dart';

import '../warband/warband_state.dart';

part 'campaign.freezed.dart';
part 'campaign.g.dart';

enum CampaignStatus {
  ongoing('En cours'),
  finished('Terminée');

  const CampaignStatus(this.label);
  final String label;
}

/// Rôle du téléphone dans une campagne partagée en réseau local (lot D).
enum SharedRole {
  /// Organisateur : garde la référence de la campagne et la sert.
  host,

  /// Joueur connecté à la campagne d'un organisateur.
  member,
}

/// Une campagne (F14).
@freezed
abstract class Campaign with _$Campaign {
  const factory Campaign({
    required String id,
    required String name,
    required DateTime startDate,
    @Default('') String notes,
    @Default(CampaignStatus.ongoing) CampaignStatus status,

    /// Lot D : rôle dans une campagne partagée ; `null` pour une campagne locale.
    SharedRole? sharedRole,

    /// Lot D : code à 6 chiffres demandé pour rejoindre la campagne partagée.
    String? shareCode,

    /// Lot D : adresse de l'organisateur (`hôte:port`), pour un joueur.
    String? hostAddress,

    /// Lot D : version de la campagne partagée (voir `SyncBundle.version`).
    @Default(0) int syncVersion,
  }) = _Campaign;

  const Campaign._();

  factory Campaign.fromJson(Map<String, Object?> json) => _$CampaignFromJson(json);

  bool get isShared => sharedRole != null;
}

/// Une partie de campagne (F15).
///
/// Une partie est « en cours » tant qu'elle n'est pas clôturée : les saisies
/// d'XP et de progression des bandes engagées lui sont rattachées. La
/// clôture enregistre l'instantané de chaque bande engagée (F16).
@freezed
abstract class CampaignGame with _$CampaignGame {
  const factory CampaignGame({
    required String id,
    required String campaignId,

    /// Numéro dans la campagne, à partir de 1.
    required int number,
    required DateTime date,

    /// Bandes engagées.
    required List<String> warbandIds,

    /// Vainqueur, facultatif (une des bandes engagées).
    String? winnerId,

    /// Date de clôture ; `null` tant que la partie est en cours.
    DateTime? closedAt,

    /// Lot D : bandes engagées qui ont terminé leur après-partie et l'ont
    /// envoyée. Une partie partagée se clôture quand toutes l'ont fait.
    @Default(<String>[]) List<String> reported,
  }) = _CampaignGame;

  const CampaignGame._();

  factory CampaignGame.fromJson(Map<String, Object?> json) => _$CampaignGameFromJson(json);

  bool get isClosed => closedAt != null;
}

/// État complet d'une bande à un moment de la campagne (F16) : à son entrée
/// dans la campagne ([gameNumber] 0, « création »), puis après chaque partie
/// jouée. Jamais modifié après son enregistrement.
@freezed
abstract class WarbandSnapshot with _$WarbandSnapshot {
  const factory WarbandSnapshot({
    required String warbandId,
    required String campaignId,

    /// Partie après laquelle l'instantané a été pris ; `null` pour la création.
    String? gameId,

    /// 0 = création, sinon numéro de la partie.
    required int gameNumber,
    required DateTime date,

    /// Valeur de bande calculée au moment de l'instantané (F12).
    required int rating,
    required WarbandState state,
  }) = _WarbandSnapshot;

  const WarbandSnapshot._();

  factory WarbandSnapshot.fromJson(Map<String, Object?> json) => _$WarbandSnapshotFromJson(json);

  bool get isCreation => gameNumber == 0;
}
