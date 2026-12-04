// Lecture et écriture des bandes du joueur.
//
// Une bande est toujours enregistrée en entier, dans une transaction : soit
// tout l'état est écrit, soit rien (SPEC §5.5 : aucune perte de données).

import 'package:drift/drift.dart';

import '../../domain/models/warband/warband_state.dart';
import 'app_database.dart';

/// Bande enregistrée : son identifiant, sa date de création et son état.
class StoredWarband {
  const StoredWarband({required this.id, required this.createdAt, required this.state});
  final String id;
  final DateTime createdAt;
  final WarbandState state;
}

class WarbandRepository {
  WarbandRepository(this.db);
  final AppDatabase db;

  /// Enregistre une nouvelle bande.
  Future<void> create(String id, WarbandState state, {DateTime? createdAt}) => db.transaction(() async {
    await db
        .into(db.warbands)
        .insert(
          WarbandsCompanion.insert(
            id: id,
            typeId: state.typeId,
            name: state.name,
            startingGold: state.startingGold,
            createdAt: createdAt ?? DateTime.now(),
          ),
        );
    await _writeWarriors(id, state);
  });

  /// Remplace l'état enregistré d'une bande.
  Future<void> save(String id, WarbandState state) => db.transaction(() async {
    final updated = await (db.update(db.warbands)..where((w) => w.id.equals(id))).write(
      WarbandsCompanion(typeId: Value(state.typeId), name: Value(state.name), startingGold: Value(state.startingGold)),
    );
    if (updated != 1) throw StateError('Bande introuvable : $id');
    // Les objets et options sont supprimés en cascade avec les guerriers.
    await (db.delete(db.warriors)..where((w) => w.warbandId.equals(id))).go();
    await _writeWarriors(id, state);
  });

  Future<void> delete(String id) => (db.delete(db.warbands)..where((w) => w.id.equals(id))).go();

  Future<StoredWarband?> load(String id) async {
    final row = await (db.select(db.warbands)..where((w) => w.id.equals(id))).getSingleOrNull();
    return row == null ? null : _read(row);
  }

  /// Bandes actives, de la plus récente à la plus ancienne, mises à jour à
  /// chaque modification.
  Stream<List<StoredWarband>> watchAll() {
    final query = db.select(db.warbands)
      ..where((w) => w.status.equals('active'))
      ..orderBy([(w) => OrderingTerm.desc(w.createdAt)]);
    // Toute écriture sur les tables liées relance la lecture.
    return query.watch().asyncMap((rows) => Future.wait(rows.map(_read)));
  }

  Future<StoredWarband> _read(WarbandRow row) async {
    final warriors =
        await (db.select(db.warriors)
              ..where((w) => w.warbandId.equals(row.id))
              ..orderBy([(w) => OrderingTerm.asc(w.position)]))
            .get();
    final ids = warriors.map((w) => w.id).toList();
    final items =
        await (db.select(db.warriorItems)
              ..where((i) => i.warriorId.isIn(ids))
              ..orderBy([(i) => OrderingTerm.asc(i.position)]))
            .get();
    final options =
        await (db.select(db.warriorOptions)
              ..where((o) => o.warriorId.isIn(ids))
              ..orderBy([(o) => OrderingTerm.asc(o.position)]))
            .get();

    WarriorState toState(WarriorRow w) => WarriorState(
      id: w.id,
      typeId: w.typeId,
      name: w.name,
      size: w.size,
      startingXp: w.xp,
      equipment: [
        for (final i in items.where((i) => i.warriorId == w.id))
          OwnedItem(item: i.item, pair: i.pair, baseItem: i.baseItem),
      ],
      options: [for (final o in options.where((o) => o.warriorId == w.id)) o.optionId],
    );

    return StoredWarband(
      id: row.id,
      createdAt: row.createdAt,
      state: WarbandState(
        typeId: row.typeId,
        name: row.name,
        startingGold: row.startingGold,
        heroes: [for (final w in warriors.where((w) => w.isHero)) toState(w)],
        henchmen: [for (final w in warriors.where((w) => !w.isHero)) toState(w)],
      ),
    );
  }

  Future<void> _writeWarriors(String warbandId, WarbandState state) async {
    var position = 0;
    for (final (w, isHero) in [for (final h in state.heroes) (h, true), for (final h in state.henchmen) (h, false)]) {
      await db
          .into(db.warriors)
          .insert(
            WarriorsCompanion.insert(
              id: w.id,
              warbandId: warbandId,
              typeId: w.typeId,
              name: w.name,
              isHero: isHero,
              size: w.size,
              xp: w.startingXp,
              position: position++,
            ),
          );
      for (final (i, item) in w.equipment.indexed) {
        await db
            .into(db.warriorItems)
            .insert(
              WarriorItemsCompanion.insert(
                warriorId: w.id,
                position: i,
                item: item.item,
                pair: Value(item.pair),
                baseItem: Value(item.baseItem),
              ),
            );
      }
      for (final (i, option) in w.options.indexed) {
        await db
            .into(db.warriorOptions)
            .insert(WarriorOptionsCompanion.insert(warriorId: w.id, position: i, optionId: option));
      }
    }
  }
}
