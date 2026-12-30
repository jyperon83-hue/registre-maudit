// Protocole de la campagne partagée en réseau local (lot D, SPEC §6.4).
//
// HTTP sur le réseau local, corps en JSON (UTF-8). Toutes les requêtes, sauf
// `GET /v1/info`, portent le code à 6 chiffres de la campagne dans l'en-tête
// [codeHeader] ; un code faux reçoit 403, et trop d'essais faux 429.
//
// - `GET  /v1/info`               : [HostInfo] (nom de la campagne, version).
// - `GET  /v1/campagne?depuis=N`  : [SyncBundle], ou 304 si la version de
//   l'organisateur n'est pas plus récente que N.
// - `POST /v1/bande`              : [WarbandUpload] → [HostReply].
// - `POST /v1/partie`             : [GameDeclaration] → [HostReply].

import 'package:freezed_annotation/freezed_annotation.dart';

import '../../domain/models/campaign/shared_campaign.dart';

part 'protocol.freezed.dart';
part 'protocol.g.dart';

/// Type de service annoncé sur le réseau local (mDNS / Bonjour).
const serviceType = '_registremaudit._tcp';

/// Port d'écoute préféré de l'organisateur ; un autre est pris s'il est occupé.
const preferredPort = 47474;

/// En-tête portant le code de la campagne.
const codeHeader = 'x-code-campagne';

/// Version du protocole, dans le chemin des requêtes.
const protocolPath = '/v1';

/// Taille maximale d'un corps de requête accepté (4 Mio).
const maxBodyBytes = 4 * 1024 * 1024;

/// Ce que l'organisateur dit de sa campagne sans code.
@freezed
abstract class HostInfo with _$HostInfo {
  const factory HostInfo({required String campaignId, required String name, required int version}) = _HostInfo;

  factory HostInfo.fromJson(Map<String, Object?> json) => _$HostInfoFromJson(json);
}

/// Envoi de sa bande par un joueur : pour rejoindre la campagne ([gameId]
/// `null`), ou à la fin de son après-partie de [gameId].
@freezed
abstract class WarbandUpload with _$WarbandUpload {
  const factory WarbandUpload({required SharedWarband warband, String? gameId}) = _WarbandUpload;

  factory WarbandUpload.fromJson(Map<String, Object?> json) => _$WarbandUploadFromJson(json);
}

/// Partie déclarée par n'importe quel joueur ; l'organisateur la contrôle.
@freezed
abstract class GameDeclaration with _$GameDeclaration {
  const factory GameDeclaration({
    required String deviceId,
    required DateTime date,
    required List<String> warbandIds,
    String? winnerId,
  }) = _GameDeclaration;

  factory GameDeclaration.fromJson(Map<String, Object?> json) => _$GameDeclarationFromJson(json);
}

/// Réponse de l'organisateur : refus ([errors], en français) ou paquet à jour.
@freezed
abstract class HostReply with _$HostReply {
  const factory HostReply({@Default(<String>[]) List<String> errors, SyncBundle? bundle}) = _HostReply;

  const HostReply._();

  factory HostReply.fromJson(Map<String, Object?> json) => _$HostReplyFromJson(json);

  bool get ok => errors.isEmpty;
}
