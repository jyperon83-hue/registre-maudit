// Migrations de schéma (SPEC §5.5 : migrations testées, aucune perte de
// données). Les schémas de chaque version sont figés dans drift_schemas/ ;
// test/data/db/generated/ est produit par
// `dart run drift_dev schema generate drift_schemas/ test/data/db/generated/`.

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/db/app_database.dart';
import 'package:mordheim_app/data/db/campaign_repository.dart';
import 'package:mordheim_app/data/db/warband_repository.dart';
import 'package:mordheim_app/domain/models/rules/stat.dart';
import 'package:mordheim_app/domain/models/warband/advance.dart';
import 'package:mordheim_app/domain/models/warband/warband_state.dart';

import 'generated/schema.dart';
import 'generated/schema_v1.dart' as v1db;
import 'generated/schema_v2.dart' as v2db;
import 'generated/schema_v3.dart' as v3db;
import 'generated/schema_v4.dart' as v4db;
import 'generated/schema_v5.dart' as v5db;
import 'generated/schema_v6.dart' as v6db;
import 'generated/schema_v7.dart' as v7db;
import 'generated/schema_v8.dart' as v8db;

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

  // L'application migre toujours jusqu'à la dernière version. Une table créée
  // par une étape (ex. la réserve en v5) l'est avec ses colonnes actuelles :
  // les cibles intermédiaires postérieures ne sont donc plus vérifiables.
  // Les campagnes (v3) ont reçu des colonnes en v9 : une migration qui les crée
  // n'est vérifiable que vers v9.
  for (final (from, to) in [
    (3, 4),
    (5, 6),
    (5, 7),
    (6, 7),
    (3, 8),
    (4, 8),
    (5, 8),
    (6, 8),
    (7, 8),
    (1, 9),
    (2, 9),
    (3, 9),
    (5, 9),
    (7, 9),
    (8, 9),
  ]) {
    test('v$from → v$to : le schéma migré est celui d\'une base neuve', () async {
      final connection = await verifier.startAt(from);
      final db = AppDatabase(connection);
      await verifier.migrateAndValidate(db, to);
      await db.close();
    });
  }

  test('v2 → v3 : bande et journal retrouvés intacts, hors campagne', () async {
    final schema = await verifier.schemaAt(2);
    // Bande écrite par la version 2 de l'application (lot L3).
    final v2 = v2db.DatabaseAtV2(schema.newConnection());
    for (final sql in [
      "INSERT INTO warbands (id, type_id, name, starting_gold, created_at, status) "
          "VALUES ('b', 'skaven_eshin', 'Les Griffes', 500, 1764806400, 'active')",
      "INSERT INTO warriors VALUES ('chef', 'b', 'assassin_adept', 'Skrikk', 1, 1, 20, 0)",
      "INSERT INTO advances (warrior_id, position, kind, date, xp) VALUES ('chef', 0, 'experience', 1764806400, 3)",
      "INSERT INTO advances (warrior_id, position, kind, date, stat, gain) VALUES ('chef', 1, 'stat', 1764806400, 'A', 1)",
    ]) {
      await v2.customStatement(sql);
    }
    await v2.close();

    final db = AppDatabase(schema.newConnection());
    final stored = (await WarbandRepository(db).load('b'))!;
    expect(stored.campaignId, isNull);
    expect(stored.state.heroes.single.totalXp, 23);
    expect(stored.state.heroes.single.advances, hasLength(2));
    expect(await db.select(db.campaigns).get(), isEmpty);
    await db.close();
  });

  test('v3 → v4 : bande retrouvée intacte, sans partie libre', () async {
    final schema = await verifier.schemaAt(3);
    final v3 = v3db.DatabaseAtV3(schema.newConnection());
    for (final sql in [
      "INSERT INTO warbands (id, type_id, name, starting_gold, created_at, status) "
          "VALUES ('b', 'skaven_eshin', 'Les Griffes', 500, 1764806400, 'active')",
      "INSERT INTO warriors VALUES ('chef', 'b', 'assassin_adept', 'Skrikk', 1, 1, 20, 0)",
    ]) {
      await v3.customStatement(sql);
    }
    await v3.close();

    final db = AppDatabase(schema.newConnection());
    expect((await WarbandRepository(db).load('b'))!.state.heroes.single.name, 'Skrikk');
    expect(await db.select(db.freeGames).get(), isEmpty);
    await db.close();
  });

  test('v4 → v5 : bande intacte, pas commencée ; journal d\'or et réserve ensuite enregistrés', () async {
    final schema = await verifier.schemaAt(4);
    final v4 = v4db.DatabaseAtV4(schema.newConnection());
    for (final sql in [
      "INSERT INTO warbands (id, type_id, name, starting_gold, created_at, status) "
          "VALUES ('b', 'skaven_eshin', 'Les Griffes', 500, 1764806400, 'active')",
      "INSERT INTO warriors VALUES ('chef', 'b', 'assassin_adept', 'Skrikk', 1, 1, 20, 0)",
    ]) {
      await v4.customStatement(sql);
    }
    await v4.close();

    final db = AppDatabase(schema.newConnection());
    final repo = WarbandRepository(db);
    final stored = (await repo.load('b'))!;
    expect(stored.state.started, isFalse);
    expect(stored.state.gold, isEmpty);
    final next = stored.state.copyWith(
      gold: [GoldEntry(date: DateTime(2026, 12, 29), kind: GoldKind.start, amount: 440)],
      stash: [const StashedItem(item: OwnedItem(item: 'sword'), baseCost: 10)],
    );
    await repo.save('b', next);
    expect((await repo.load('b'))!.state, next);
    await db.close();
  });

  test('v5 → v6 : bande intacte, sans chef désigné ; blessure, chef et malepierre ensuite enregistrés', () async {
    final schema = await verifier.schemaAt(5);
    final v5 = v5db.DatabaseAtV5(schema.newConnection());
    for (final sql in [
      "INSERT INTO warbands (id, type_id, name, starting_gold, created_at, status) "
          "VALUES ('b', 'skaven_eshin', 'Les Griffes', 500, 1764806400, 'active')",
      "INSERT INTO warriors VALUES ('chef', 'b', 'assassin_adept', 'Skrikk', 1, 1, 20, 0)",
      "INSERT INTO warriors VALUES ('n', 'b', 'night_runner', '', 1, 1, 0, 1)",
    ]) {
      await v5.customStatement(sql);
    }
    await v5.close();

    final db = AppDatabase(schema.newConnection());
    final repo = WarbandRepository(db);
    final stored = (await repo.load('b'))!;
    expect(stored.state.leaderId, isNull);
    expect(stored.state.wyrdstone, 0);
    final hero = stored.state.heroes.first;
    final next = stored.state.copyWith(
      leaderId: 'n',
      wyrdstone: 3,
      heroes: [
        hero.copyWith(
          advances: [
            Advance.injury(date: DateTime(2026, 12, 29), name: 'Borgne', stat: Stat.bs, value: -1, text: 'Œil'),
            Advance.injury(date: DateTime(2026, 12, 29), name: 'Capturé'),
          ],
        ),
        stored.state.heroes.last,
      ],
    );
    await repo.save('b', next);
    expect((await repo.load('b'))!.state, next);
    await db.close();
  });

  test('v6 → v7 : objets et réserve intacts ; objets libres ensuite enregistrés', () async {
    final schema = await verifier.schemaAt(6);
    final v6 = v6db.DatabaseAtV6(schema.newConnection());
    for (final sql in [
      "INSERT INTO warbands (id, type_id, name, starting_gold, created_at, status) "
          "VALUES ('b', 'skaven_eshin', 'Les Griffes', 500, 1764806400, 'active')",
      "INSERT INTO warriors VALUES ('chef', 'b', 'assassin_adept', 'Skrikk', 1, 1, 20, 0)",
      "INSERT INTO warrior_items (warrior_id, position, item, pair) VALUES ('chef', 0, 'sword', 0)",
      "INSERT INTO warband_stash (warband_id, position, item, pair, base_cost) VALUES ('b', 0, 'dagger', 0, 2)",
    ]) {
      await v6.customStatement(sql);
    }
    await v6.close();

    final db = AppDatabase(schema.newConnection());
    final repo = WarbandRepository(db);
    final stored = (await repo.load('b'))!.state;
    expect(stored.heroes.single.equipment.single, const OwnedItem(item: 'sword'));
    expect(stored.stash.single.item, const OwnedItem(item: 'dagger'));
    const artefact = OwnedItem(item: OwnedItem.customId, name: 'Couronne de Némésis', note: 'Objet de quête');
    final next = stored.copyWith(
      heroes: [
        stored.heroes.single.copyWith(equipment: [...stored.heroes.single.equipment, artefact]),
      ],
      stash: [
        ...stored.stash,
        const StashedItem(
          item: OwnedItem(item: OwnedItem.customId, name: 'Carte'),
          baseCost: 0,
        ),
      ],
    );
    await repo.save('b', next);
    expect((await repo.load('b'))!.state, next);
    await db.close();
  });

  test('v7 → v8 : guerriers et journal d\'or intacts ; francs-tireurs ensuite enregistrés', () async {
    final schema = await verifier.schemaAt(7);
    final v7 = v7db.DatabaseAtV7(schema.newConnection());
    for (final sql in [
      "INSERT INTO warbands (id, type_id, name, starting_gold, created_at, status) "
          "VALUES ('b', 'skaven_eshin', 'Les Griffes', 500, 1764806400, 'active')",
      "INSERT INTO warriors VALUES ('chef', 'b', 'assassin_adept', 'Skrikk', 1, 1, 20, 0)",
      "INSERT INTO warriors VALUES ('v', 'b', 'verminkin', '', 0, 3, 0, 1)",
      "INSERT INTO warband_gold (warband_id, position, date, kind, amount, label) "
          "VALUES ('b', 0, 1764806400, 'start', 100, '')",
    ]) {
      await v7.customStatement(sql);
    }
    await v7.close();

    final db = AppDatabase(schema.newConnection());
    final repo = WarbandRepository(db);
    final stored = (await repo.load('b'))!.state;
    expect(stored.heroes.single.id, 'chef');
    expect(stored.henchmen.single.size, 3);
    expect(stored.hiredSwords, isEmpty);
    expect(stored.gold.single.warriorId, isNull);
    final next = stored.copyWith(
      hiredSwords: [const WarriorState(id: 'ogre', typeId: 'ogre_bodyguard', hirePrice: 80)],
      gold: [
        ...stored.gold,
        GoldEntry(date: DateTime(2026, 12, 30), kind: GoldKind.upkeep, amount: -30, label: 'Ogre', warriorId: 'ogre'),
      ],
    );
    await repo.save('b', next);
    expect((await repo.load('b'))!.state, next);
    await db.close();
  });

  test('v8 → v9 : bande, campagne et partie intactes, locales ; campagne partagée ensuite', () async {
    final schema = await verifier.schemaAt(8);
    final v8 = v8db.DatabaseAtV8(schema.newConnection());
    for (final sql in [
      "INSERT INTO campaigns (id, name, start_date, notes, status) VALUES ('c', 'Mordheim', 1764806400, '', 'ongoing')",
      "INSERT INTO warbands (id, type_id, name, starting_gold, created_at, status, campaign_id) "
          "VALUES ('b', 'skaven_eshin', 'Les Griffes', 500, 1764806400, 'active', 'c')",
      "INSERT INTO warriors (id, warband_id, type_id, name, is_hero, size, xp, position) "
          "VALUES ('chef', 'b', 'assassin_adept', 'Skrikk', 1, 1, 20, 0)",
      "INSERT INTO campaign_games (id, campaign_id, number, date) VALUES ('g', 'c', 1, 1764806400)",
      "INSERT INTO campaign_game_warbands (game_id, warband_id) VALUES ('g', 'b')",
    ]) {
      await v8.customStatement(sql);
    }
    await v8.close();

    final db = AppDatabase(schema.newConnection());
    final stored = (await WarbandRepository(db).load('b'))!;
    expect(stored.state.heroes.single.name, 'Skrikk');
    expect(stored.owner, isNull); // bande du joueur, pas une copie reçue
    final data = (await CampaignRepository(db).load('c'))!;
    expect(data.campaign.sharedRole, isNull);
    expect(data.games.single.warbandIds, ['b']);
    expect(data.games.single.reported, isEmpty);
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
