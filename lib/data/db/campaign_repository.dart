// Lecture et écriture des campagnes, parties et instantanés (lot L4).
//
// Chaque opération est une transaction. Les instantanés sont seulement
// insérés, jamais modifiés (SPEC §5.4).

import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/models/campaign/campaign.dart';
import '../../domain/models/warband/warband_state.dart';
import 'app_database.dart';
import 'warband_repository.dart';

/// Une campagne avec tout ce qu'il faut pour son tableau (F17).
class CampaignData {
  const CampaignData({
    required this.campaign,
    required this.warbands,
    required this.games,
    required this.snapshots,
    required this.names,
  });

  final Campaign campaign;

  /// Bandes inscrites, dans l'ordre d'inscription (création).
  final List<StoredWarband> warbands;

  /// Parties, dans l'ordre des numéros.
  final List<CampaignGame> games;

  /// Instantanés de la campagne, par numéro de partie.
  final List<WarbandSnapshot> snapshots;

  /// Nom de toute bande ayant joué dans la campagne, même retirée depuis.
  final Map<String, String> names;

  Set<String> get enrolled => {for (final w in warbands) w.id};

  WarbandSnapshot? snapshot(String warbandId, int gameNumber) =>
      snapshots.where((s) => s.warbandId == warbandId && s.gameNumber == gameNumber).firstOrNull;
}

/// Résumé d'une campagne pour la liste des campagnes.
typedef CampaignSummary = ({Campaign campaign, int warbands, int games});

class CampaignRepository {
  CampaignRepository(this.db);
  final AppDatabase db;

  /// Crée une campagne et y inscrit les bandes de départ (F14).
  Future<void> create(Campaign campaign, [List<String> warbandIds = const []]) => db.transaction(() async {
    await db.into(db.campaigns).insert(_toRow(campaign));
    await (db.update(
      db.warbands,
    )..where((w) => w.id.isIn(warbandIds))).write(WarbandsCompanion(campaignId: Value(campaign.id)));
  });

  /// Modifie nom, date de début, notes ou statut.
  Future<void> update(Campaign campaign) => db.update(db.campaigns).replace(_toRow(campaign));

  /// Supprime la campagne, ses parties et ses instantanés. Les bandes sont
  /// conservées, hors campagne.
  Future<void> delete(String id) => db.transaction(() async {
    // Lot D : les bandes reçues d'autres joueurs n'existent que par la
    // campagne partagée ; elles partent avec elle.
    await (db.delete(db.warbands)..where((w) => w.campaignId.equals(id) & w.ownerDevice.isNotNull())).go();
    await (db.delete(db.campaigns)..where((c) => c.id.equals(id))).go();
  });

  /// Inscrit une bande à une campagne, ou la retire (`campaignId` null). Ses
  /// instantanés et ses parties passées sont conservés.
  Future<void> setCampaign(String warbandId, String? campaignId) => (db.update(
    db.warbands,
  )..where((w) => w.id.equals(warbandId))).write(WarbandsCompanion(campaignId: Value(campaignId)));

  /// Enregistre une partie (F15), avec l'instantané « création » des bandes
  /// qui jouent leur première partie de la campagne.
  Future<void> recordGame(CampaignGame game, List<WarbandSnapshot> creationSnapshots) => db.transaction(() async {
    await insertGame(game);
    await insertSnapshots(creationSnapshots);
  });

  Future<void> setWinner(String gameId, String? winnerId) => (db.update(
    db.campaignGames,
  )..where((g) => g.id.equals(gameId))).write(CampaignGamesCompanion(winnerId: Value(winnerId)));

  /// Clôture une partie et enregistre l'instantané de chaque bande engagée
  /// (F16). Irréversible.
  Future<void> closeGame(String gameId, DateTime closedAt, List<WarbandSnapshot> snapshots) => db.transaction(() async {
    final updated = await (db.update(db.campaignGames)..where((g) => g.id.equals(gameId) & g.closedAt.isNull())).write(
      CampaignGamesCompanion(closedAt: Value(closedAt)),
    );
    if (updated != 1) throw StateError('Partie introuvable ou déjà clôturée : $gameId');
    await insertSnapshots(snapshots);
  });

  /// Insère une partie telle quelle, clôturée ou non (import, F19).
  Future<void> insertGame(CampaignGame game) async {
    await db
        .into(db.campaignGames)
        .insert(
          CampaignGamesCompanion.insert(
            id: game.id,
            campaignId: game.campaignId,
            number: game.number,
            date: game.date,
            winnerId: Value(game.winnerId),
            closedAt: Value(game.closedAt),
          ),
        );
    for (final id in game.warbandIds) {
      await db
          .into(db.campaignGameWarbands)
          .insert(
            CampaignGameWarbandsCompanion.insert(
              gameId: game.id,
              warbandId: id,
              reportedAt: Value(game.reported.contains(id) ? game.closedAt ?? game.date : null),
            ),
          );
    }
  }

  /// Insère des instantanés (à la clôture d'une partie, ou à l'import).
  Future<void> insertSnapshots(List<WarbandSnapshot> snapshots) async {
    for (final s in snapshots) {
      await db
          .into(db.warbandSnapshots)
          .insert(
            WarbandSnapshotsCompanion.insert(
              warbandId: s.warbandId,
              campaignId: s.campaignId,
              gameId: Value(s.gameId),
              gameNumber: s.gameNumber,
              date: s.date,
              rating: s.rating,
              state: jsonEncode(s.state.toJson()),
            ),
          );
    }
  }

  /// Campagnes, la plus récente d'abord, mises à jour à chaque modification.
  Stream<List<CampaignSummary>> watchAll() => _watch([db.campaigns, db.warbands, db.campaignGames], () async {
    final rows = await (db.select(db.campaigns)..orderBy([(c) => OrderingTerm.desc(c.startDate)])).get();
    return [
      for (final row in rows)
        (
          campaign: _toCampaign(row),
          warbands: (await (db.select(db.warbands)..where((w) => w.campaignId.equals(row.id))).get()).length,
          games: (await (db.select(db.campaignGames)..where((g) => g.campaignId.equals(row.id))).get()).length,
        ),
    ];
  });

  /// Tableau d'une campagne (F17), mis à jour à chaque modification des
  /// bandes, parties ou instantanés.
  Stream<CampaignData?> watch(String id) => _watch([
    db.campaigns,
    db.warbands,
    db.warriors,
    db.advances,
    db.campaignGames,
    db.campaignGameWarbands,
    db.warbandSnapshots,
  ], () => load(id));

  Future<CampaignData?> load(String id) async {
    final row = await (db.select(db.campaigns)..where((c) => c.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    final warbands = WarbandRepository(db);
    final enrolled =
        await (db.select(db.warbands)
              ..where((w) => w.campaignId.equals(id))
              ..orderBy([(w) => OrderingTerm.asc(w.createdAt)]))
            .get();
    final gameRows =
        await (db.select(db.campaignGames)
              ..where((g) => g.campaignId.equals(id))
              ..orderBy([(g) => OrderingTerm.asc(g.number)]))
            .get();
    final links = await (db.select(
      db.campaignGameWarbands,
    )..where((l) => l.gameId.isIn(gameRows.map((g) => g.id)))).get();
    final snapshotRows =
        await (db.select(db.warbandSnapshots)
              ..where((s) => s.campaignId.equals(id))
              ..orderBy([(s) => OrderingTerm.asc(s.gameNumber)]))
            .get();
    final involved = {...links.map((l) => l.warbandId), ...snapshotRows.map((s) => s.warbandId)};
    final nameRows = await (db.select(db.warbands)..where((w) => w.id.isIn(involved) | w.campaignId.equals(id))).get();

    return CampaignData(
      campaign: _toCampaign(row),
      warbands: [for (final w in enrolled) (await warbands.load(w.id))!],
      games: [
        for (final g in gameRows)
          CampaignGame(
            id: g.id,
            campaignId: g.campaignId,
            number: g.number,
            date: g.date,
            winnerId: g.winnerId,
            closedAt: g.closedAt,
            warbandIds: [
              for (final l in links)
                if (l.gameId == g.id) l.warbandId,
            ],
            reported: [
              for (final l in links)
                if (l.gameId == g.id && l.reportedAt != null) l.warbandId,
            ],
          ),
      ],
      snapshots: [for (final s in snapshotRows) _toSnapshot(s)],
      names: {for (final w in nameRows) w.id: w.name},
    );
  }

  /// Parties en cours, toutes campagnes confondues, pour rattacher les
  /// saisies de progression (F08, F13).
  Stream<List<CampaignGame>> watchGames() => _watch([db.campaignGames, db.campaignGameWarbands], () async {
    final rows = await db.select(db.campaignGames).get();
    final links = await db.select(db.campaignGameWarbands).get();
    return [
      for (final g in rows)
        CampaignGame(
          id: g.id,
          campaignId: g.campaignId,
          number: g.number,
          date: g.date,
          winnerId: g.winnerId,
          closedAt: g.closedAt,
          warbandIds: [
            for (final l in links)
              if (l.gameId == g.id) l.warbandId,
          ],
          reported: [
            for (final l in links)
              if (l.gameId == g.id && l.reportedAt != null) l.warbandId,
          ],
        ),
    ];
  });

  /// Lit [read], puis le relit après chaque écriture dans [tables].
  Stream<T> _watch<T>(List<TableInfo> tables, Future<T> Function() read) async* {
    yield await read();
    await for (final _ in db.tableUpdates(TableUpdateQuery.onAllTables(tables))) {
      yield await read();
    }
  }

  /// Instantanés d'une bande (toutes campagnes), dans l'ordre.
  Future<List<WarbandSnapshot>> snapshotsOf(String warbandId) async {
    final rows =
        await (db.select(db.warbandSnapshots)
              ..where((s) => s.warbandId.equals(warbandId))
              ..orderBy([(s) => OrderingTerm.asc(s.id)]))
            .get();
    return [for (final r in rows) _toSnapshot(r)];
  }

  static CampaignsCompanion _toRow(Campaign c) => CampaignsCompanion.insert(
    id: c.id,
    name: c.name,
    startDate: c.startDate,
    notes: Value(c.notes),
    status: Value(c.status.name),
    sharedRole: Value(c.sharedRole?.name),
    shareCode: Value(c.shareCode),
    hostAddress: Value(c.hostAddress),
    syncVersion: Value(c.syncVersion),
  );

  static Campaign _toCampaign(CampaignRow r) => Campaign(
    id: r.id,
    name: r.name,
    startDate: r.startDate,
    notes: r.notes,
    status: CampaignStatus.values.byName(r.status),
    sharedRole: r.sharedRole == null ? null : SharedRole.values.byName(r.sharedRole!),
    shareCode: r.shareCode,
    hostAddress: r.hostAddress,
    syncVersion: r.syncVersion,
  );

  static WarbandSnapshot _toSnapshot(WarbandSnapshotRow r) => WarbandSnapshot(
    warbandId: r.warbandId,
    campaignId: r.campaignId,
    gameId: r.gameId,
    gameNumber: r.gameNumber,
    date: r.date,
    rating: r.rating,
    state: WarbandState.fromJson(jsonDecode(r.state) as Map<String, Object?>),
  );
}
