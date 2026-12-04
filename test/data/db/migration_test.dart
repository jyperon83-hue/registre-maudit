// Migrations de schéma (SPEC §5.5 : migrations testées, aucune perte de
// données). Les schémas de chaque version sont figés dans drift_schemas/ ;
// test/data/db/generated/ est produit par
// `dart run drift_dev schema generate drift_schemas/ test/data/db/generated/`.

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/db/app_database.dart';
import 'package:mordheim_app/data/db/warband_repository.dart';
import 'package:mordheim_app/domain/models/warband/advance.dart';

import 'generated/schema.dart';
import 'generated/schema_v1.dart' as v1db;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test('v1 → v2 : le schéma migré est celui d\'une base neuve', () async {
    final connection = await verifier.startAt(1);
    final db = AppDatabase(connection);
    await verifier.migrateAndValidate(db, 2);
    await db.close();
  });

  test('v1 → v2 : une bande enregistrée en v1 est retrouvée intacte', () async {
    final schema = await verifier.schemaAt(1);
    // Bande écrite par la version 1 de l'application (lot L2).
    final v1 = v1db.DatabaseAtV1(schema.newConnection());
    await v1.customStatement(
      "INSERT INTO warbands (id, type_id, name, starting_gold, created_at, status) "
      "VALUES ('b', 'skaven_eshin', 'Les Griffes', 500, 1764806400, 'active')",
    );
    for (final sql in [
      "INSERT INTO warriors VALUES ('chef', 'b', 'assassin_adept', 'Skrikk', 1, 1, 20, 0)",
      "INSERT INTO warriors VALUES ('v', 'b', 'verminkin', '', 0, 3, 0, 1)",
      "INSERT INTO warrior_items (warrior_id, position, item, pair) VALUES ('v', 0, 'spear', 0)",
    ]) {
      await v1.customStatement(sql);
    }
    await v1.close();

    final db = AppDatabase(schema.newConnection());
    final stored = (await WarbandRepository(db).load('b'))!;
    expect(stored.state.name, 'Les Griffes');
    expect(stored.state.heroes.single.name, 'Skrikk');
    expect(stored.state.heroes.single.totalXp, 20);
    expect(stored.state.henchmen.single.size, 3);
    expect(stored.state.henchmen.single.equipment.single.item, 'spear');
    expect(stored.state.allWarriors.expand((w) => w.advances), isEmpty);

    // Le journal s'enregistre ensuite normalement.
    final next = stored.state.copyWith(
      heroes: [
        stored.state.heroes.single.copyWith(advances: [Advance.experience(date: DateTime(2026, 12, 4), xp: 2)]),
      ],
    );
    await WarbandRepository(db).save('b', next);
    expect((await WarbandRepository(db).load('b'))!.state.heroes.single.totalXp, 22);
    await db.close();
  });
}
