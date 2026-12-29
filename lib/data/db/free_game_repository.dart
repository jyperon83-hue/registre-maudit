// Parties libres (V2-1) : lecture et écriture.

import 'package:drift/drift.dart';

import '../../domain/models/campaign/free_game.dart';
import 'app_database.dart';

class FreeGameRepository {
  FreeGameRepository(this.db);
  final AppDatabase db;

  /// Parties libres d'une bande, la plus récente d'abord, mises à jour en
  /// direct.
  Stream<List<FreeGame>> watchFor(String warbandId) => _query(warbandId).watch().map(_toGames);

  Future<List<FreeGame>> listFor(String warbandId) async => _toGames(await _query(warbandId).get());

  Future<void> insert(FreeGame g) => db
      .into(db.freeGames)
      .insert(
        FreeGamesCompanion.insert(
          id: g.id,
          warbandId: g.warbandId,
          date: g.date,
          opponent: Value(g.opponent),
          result: Value(g.result?.name),
          notes: Value(g.notes),
        ),
      );

  Future<void> delete(String id) => (db.delete(db.freeGames)..where((t) => t.id.equals(id))).go();

  SimpleSelectStatement<$FreeGamesTable, FreeGameRow> _query(String warbandId) => db.select(db.freeGames)
    ..where((t) => t.warbandId.equals(warbandId))
    ..orderBy([(t) => OrderingTerm.desc(t.date)]);

  static List<FreeGame> _toGames(List<FreeGameRow> rows) => [
    for (final r in rows)
      FreeGame(
        id: r.id,
        warbandId: r.warbandId,
        date: r.date,
        opponent: r.opponent,
        result: r.result == null ? null : FreeGameResult.values.byName(r.result!),
        notes: r.notes,
      ),
  ];
}
