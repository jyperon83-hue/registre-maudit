// Export et import des fichiers de sauvegarde (F19).
//
// L'import se fait dans une seule transaction : soit tout le fichier est
// enregistré, soit rien (SPEC §5.5 : aucune perte de données).

import 'package:drift/drift.dart';

import '../backup/backup_file.dart';
import 'app_database.dart';
import 'campaign_repository.dart';
import 'free_game_repository.dart';
import 'warband_repository.dart';

class BackupRepository {
  BackupRepository(this.db);
  final AppDatabase db;

  WarbandRepository get _warbands => WarbandRepository(db);
  CampaignRepository get _campaigns => CampaignRepository(db);
  FreeGameRepository get _freeGames => FreeGameRepository(db);

  /// Sauvegarde d'une bande seule : son état courant, hors campagne. Ses
  /// instantanés restent avec sa campagne (export de la campagne).
  Future<BackupFile> exportWarband(String id, {DateTime? now}) async {
    final w = await _warbands.load(id);
    if (w == null) throw StateError('Bande introuvable : $id');
    return BackupFile(
      kind: BackupKind.warband,
      exportedAt: now ?? DateTime.now(),
      warbands: [BackupWarband(id: w.id, createdAt: w.createdAt, state: w.state)],
      freeGames: await _freeGames.listFor(id),
    );
  }

  /// Sauvegarde d'une campagne complète : la campagne, ses bandes inscrites,
  /// les bandes retirées qui y ont joué, ses parties et ses instantanés.
  Future<BackupFile> exportCampaign(String id, {DateTime? now}) async {
    final data = await _campaigns.load(id);
    if (data == null) throw StateError('Campagne introuvable : $id');
    final enrolled = data.enrolled;
    // Bandes retirées depuis : les parties et les instantanés y renvoient.
    final withdrawn = <String>{
      for (final g in data.games) ...g.warbandIds,
      for (final s in data.snapshots) s.warbandId,
    }.difference(enrolled);
    final warbands = [
      for (final w in data.warbands) BackupWarband(id: w.id, createdAt: w.createdAt, state: w.state, campaignId: id),
      for (final wid in withdrawn)
        if (await _warbands.load(wid) case final w?) BackupWarband(id: w.id, createdAt: w.createdAt, state: w.state),
    ];
    return BackupFile(
      kind: BackupKind.campaign,
      exportedAt: now ?? DateTime.now(),
      // Lot D : une campagne partagée se sauvegarde comme une campagne locale
      // (sans rôle, code ni adresse) ; ses bandes reçues deviennent des bandes
      // ordinaires à l'import.
      campaign: data.campaign.copyWith(sharedRole: null, shareCode: null, hostAddress: null, syncVersion: 0),
      warbands: warbands,
      games: data.games,
      snapshots: data.snapshots,
      freeGames: [for (final w in warbands) ...await _freeGames.listFor(w.id)],
    );
  }

  /// Vrai si une campagne, une bande, une partie ou un guerrier du fichier
  /// existe déjà sur ce téléphone : il faut alors l'importer comme copie
  /// (`BackupFile.withNewIds`).
  Future<bool> conflicts(BackupFile file) async {
    final ids = file.ids;
    Future<bool> any<T extends Table, R>(
      TableInfo<T, R> table,
      Expression<String> Function(T) column,
      Set<String> ids,
    ) async => ids.isNotEmpty && (await (db.select(table)..where((t) => column(t).isIn(ids))).get()).isNotEmpty;
    return await any(db.campaigns, (t) => t.id, ids.campaigns) ||
        await any(db.warbands, (t) => t.id, ids.warbands) ||
        await any(db.campaignGames, (t) => t.id, ids.games) ||
        await any(db.warriors, (t) => t.id, ids.warriors) ||
        await any(db.freeGames, (t) => t.id, ids.freeGames);
  }

  /// Enregistre tout le contenu du fichier. Échoue sans rien écrire si un id
  /// existe déjà (voir [conflicts]).
  Future<void> import(BackupFile file) => db.transaction(() async {
    if (file.campaign case final c?) await _campaigns.create(c);
    for (final w in file.warbands) {
      await _warbands.create(w.id, w.state, createdAt: w.createdAt, campaignId: w.campaignId);
    }
    for (final g in file.games) {
      await _campaigns.insertGame(g);
    }
    await _campaigns.insertSnapshots(file.snapshots);
    for (final g in file.freeGames) {
      await _freeGames.insert(g);
    }
  });
}
