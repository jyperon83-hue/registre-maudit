// Campagne partagée en réseau local (lot D, SPEC §6.4).
//
// L'organisateur garde la référence de la campagne. Il envoie aux joueurs un
// paquet de synchronisation : la campagne, ses parties, ses instantanés et
// toutes ses bandes, chacune avec son propriétaire. Chaque téléphone en garde
// une copie complète ; un joueur ne modifie que ses propres bandes, les
// autres sont en lecture seule.

import 'package:freezed_annotation/freezed_annotation.dart';

import '../warband/warband_state.dart';
import 'campaign.dart';

part 'shared_campaign.freezed.dart';
part 'shared_campaign.g.dart';

/// Une bande d'une campagne partagée, avec son propriétaire.
@freezed
abstract class SharedWarband with _$SharedWarband {
  const factory SharedWarband({
    required String id,

    /// Nom du joueur propriétaire, affiché aux autres.
    required String owner,

    /// Appareil propriétaire : seul lui peut modifier la bande.
    required String ownerDevice,
    required DateTime createdAt,
    required WarbandState state,
  }) = _SharedWarband;

  factory SharedWarband.fromJson(Map<String, Object?> json) => _$SharedWarbandFromJson(json);
}

/// Paquet de synchronisation d'une campagne partagée, envoyé par
/// l'organisateur.
@freezed
abstract class SyncBundle with _$SyncBundle {
  const factory SyncBundle({
    /// Version de la campagne chez l'organisateur, incrémentée à chaque
    /// changement : un joueur qui l'a déjà n'a rien à recevoir.
    required int version,

    /// Campagne, sans son code ni le rôle de l'organisateur.
    required Campaign campaign,
    required List<CampaignGame> games,
    required List<WarbandSnapshot> snapshots,
    required List<SharedWarband> warbands,
  }) = _SyncBundle;

  factory SyncBundle.fromJson(Map<String, Object?> json) => _$SyncBundleFromJson(json);
}
