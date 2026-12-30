// Campagne partagée en réseau local (lot D, SPEC §6.4) : paquet de
// synchronisation et sa fusion dans la base.
//
// Règles :
// - l'organisateur construit le paquet depuis sa base ([bundle]) ; chaque bande
//   y porte son propriétaire (lui-même pour ses propres bandes) ;
// - un joueur fusionne le paquet reçu ([apply]) : ses propres bandes ne sont
//   jamais écrasées, celles des autres sont créées ou remplacées (lecture
//   seule) ; parties et instantanés deviennent ceux de l'organisateur ;
// - l'organisateur reçoit la bande d'un joueur ([receiveWarband]) : une de ses
//   propres bandes n'est jamais remplacée ;
// - chaque écriture de l'organisateur incrémente la version de la campagne.

import 'package:drift/drift.dart';

import '../../domain/models/campaign/campaign.dart';
import '../../domain/models/campaign/shared_campaign.dart';
import 'app_database.dart';
import 'campaign_repository.dart';
import 'warband_repository.dart';

class SharedCampaignRepository {
  SharedCampaignRepository(this.db);
  final AppDatabase db;

  CampaignRepository get _campaigns => CampaignRepository(db);
  WarbandRepository get _warbands => WarbandRepository(db);

  /// Paquet de la campagne [campaignId] vu par l'organisateur ([deviceId],
  /// [playerName] : ses propres bandes). Les bandes retirées depuis mais
  /// présentes dans des parties ou instantanés y figurent aussi.
  Future<SyncBundle?> bundle(String campaignId, {required String deviceId, required String playerName}) async {
    final data = await _campaigns.load(campaignId);
    if (data == null) return null;
    final involved = <String>{
      ...data.enrolled,
      for (final g in data.games) ...g.warbandIds,
      for (final s in data.snapshots) s.warbandId,
    };
    return SyncBundle(
      version: data.campaign.syncVersion,
      campaign: data.campaign.copyWith(sharedRole: null, shareCode: null, hostAddress: null, syncVersion: 0),
      games: data.games,
      snapshots: data.snapshots,
      warbands: [
        for (final id in involved)
          if (await _warbands.load(id) case final w?)
            SharedWarband(
              id: w.id,
              owner: w.owner ?? playerName,
              ownerDevice: w.ownerDevice ?? deviceId,
              createdAt: w.createdAt,
              state: w.state,
            ),
      ],
    );
  }

  /// Fusionne le paquet de l'organisateur chez un joueur ([deviceId]). La
  /// campagne est créée au besoin (rôle `member`, [hostAddress], [shareCode]) ;
  /// si elle existe, son rôle, son code et son adresse restent ceux du joueur.
  /// Ne remplace jamais une bande du joueur, même si l'organisateur en a une
  /// version différente.
  Future<void> apply(SyncBundle bundle, {required String deviceId, String? hostAddress, String? shareCode}) =>
      db.transaction(() async {
        final c = bundle.campaign;
        final existing = await (db.select(db.campaigns)..where((r) => r.id.equals(c.id))).getSingleOrNull();
        if (existing == null) {
          await _campaigns.create(
            c.copyWith(
              sharedRole: SharedRole.member,
              shareCode: shareCode,
              hostAddress: hostAddress,
              syncVersion: bundle.version,
            ),
          );
        } else {
          await (db.update(db.campaigns)..where((r) => r.id.equals(c.id))).write(
            CampaignsCompanion(
              name: Value(c.name),
              startDate: Value(c.startDate),
              notes: Value(c.notes),
              status: Value(c.status.name),
              syncVersion: Value(bundle.version),
              hostAddress: hostAddress == null ? const Value.absent() : Value(hostAddress),
            ),
          );
        }

        // Bandes d'abord : parties et instantanés y renvoient.
        for (final w in bundle.warbands) {
          final local = await _warbands.load(w.id);
          if (w.ownerDevice == deviceId || (local != null && !local.isRemote)) {
            // Bande du joueur : seule son inscription à la campagne est reprise.
            if (local != null && local.campaignId != c.id) await _campaigns.setCampaign(w.id, c.id);
            continue;
          }
          if (local == null) {
            await _warbands.create(
              w.id,
              w.state,
              createdAt: w.createdAt,
              campaignId: c.id,
              owner: w.owner,
              ownerDevice: w.ownerDevice,
            );
          } else {
            await _warbands.save(w.id, w.state);
            await (db.update(db.warbands)..where((r) => r.id.equals(w.id))).write(
              WarbandsCompanion(campaignId: Value(c.id), owner: Value(w.owner), ownerDevice: Value(w.ownerDevice)),
            );
          }
        }

        // Parties : celles de l'organisateur remplacent les copies locales.
        final ids = bundle.games.map((g) => g.id).toSet();
        await (db.delete(db.campaignGames)..where((g) => g.campaignId.equals(c.id) & g.id.isNotIn(ids))).go();
        for (final g in bundle.games) {
          final known = await (db.select(db.campaignGames)..where((r) => r.id.equals(g.id))).getSingleOrNull();
          if (known == null) {
            await _campaigns.insertGame(g);
            continue;
          }
          // Mise à jour sur place : supprimer la partie effacerait ses
          // instantanés (suppression en cascade).
          await (db.update(db.campaignGames)..where((r) => r.id.equals(g.id))).write(
            CampaignGamesCompanion(
              number: Value(g.number),
              date: Value(g.date),
              winnerId: Value(g.winnerId),
              closedAt: Value(g.closedAt),
            ),
          );
          await (db.delete(db.campaignGameWarbands)..where((l) => l.gameId.equals(g.id))).go();
          for (final id in g.warbandIds) {
            await db
                .into(db.campaignGameWarbands)
                .insert(
                  CampaignGameWarbandsCompanion.insert(
                    gameId: g.id,
                    warbandId: id,
                    reportedAt: Value(g.reported.contains(id) ? g.closedAt ?? g.date : null),
                  ),
                );
          }
        }

        // Instantanés : jamais modifiés, seuls les nouveaux sont ajoutés.
        for (final s in bundle.snapshots) {
          final known =
              await (db.select(db.warbandSnapshots)..where(
                    (r) =>
                        r.warbandId.equals(s.warbandId) &
                        r.campaignId.equals(s.campaignId) &
                        r.gameNumber.equals(s.gameNumber),
                  ))
                  .getSingleOrNull();
          if (known == null) await _campaigns.insertSnapshots([s]);
        }
      });

  /// Chez l'organisateur : reçoit la bande d'un joueur et l'inscrit à la
  /// campagne. Refuse (renvoie `false`) de remplacer une bande de
  /// l'organisateur ou celle d'un autre appareil.
  Future<bool> receiveWarband(String campaignId, SharedWarband w) => db.transaction(() async {
    final local = await _warbands.load(w.id);
    if (local != null && (!local.isRemote || local.ownerDevice != w.ownerDevice)) return false;
    if (local == null) {
      await _warbands.create(
        w.id,
        w.state,
        createdAt: w.createdAt,
        campaignId: campaignId,
        owner: w.owner,
        ownerDevice: w.ownerDevice,
      );
    } else {
      await _warbands.save(w.id, w.state);
      await (db.update(db.warbands)..where((r) => r.id.equals(w.id))).write(
        WarbandsCompanion(campaignId: Value(campaignId), owner: Value(w.owner)),
      );
    }
    await bumpVersion(campaignId);
    return true;
  });

  /// Chez l'organisateur : reçoit la bande d'un joueur à la fin de son
  /// après-partie de [gameId] et la note comme rendue. Renvoie `false` si la
  /// bande est refusée (voir [receiveWarband]) ou n'est pas engagée.
  Future<bool> report(String campaignId, String gameId, SharedWarband w, DateTime at) => db.transaction(() async {
    final link = await (db.select(
      db.campaignGameWarbands,
    )..where((l) => l.gameId.equals(gameId) & l.warbandId.equals(w.id))).getSingleOrNull();
    if (link == null) return false;
    if (!await receiveWarband(campaignId, w)) return false;
    await markReported(gameId, w.id, at);
    return true;
  });

  /// Note qu'une bande engagée a terminé son après-partie ([gameId]).
  Future<void> markReported(String gameId, String warbandId, DateTime at) async {
    await (db.update(db.campaignGameWarbands)..where((l) => l.gameId.equals(gameId) & l.warbandId.equals(warbandId)))
        .write(CampaignGameWarbandsCompanion(reportedAt: Value(at)));
  }

  /// Incrémente la version de la campagne (chez l'organisateur, après chaque
  /// changement) et renvoie la nouvelle.
  Future<int> bumpVersion(String campaignId) async {
    final row = await (db.select(db.campaigns)..where((c) => c.id.equals(campaignId))).getSingle();
    final next = row.syncVersion + 1;
    await (db.update(
      db.campaigns,
    )..where((c) => c.id.equals(campaignId))).write(CampaignsCompanion(syncVersion: Value(next)));
    return next;
  }

  /// Rend une campagne partagée ([role], [shareCode]) ou locale (`null`).
  Future<void> setShared(String campaignId, SharedRole? role, {String? shareCode, String? hostAddress}) =>
      (db.update(db.campaigns)..where((c) => c.id.equals(campaignId))).write(
        CampaignsCompanion(sharedRole: Value(role?.name), shareCode: Value(shareCode), hostAddress: Value(hostAddress)),
      );
}
