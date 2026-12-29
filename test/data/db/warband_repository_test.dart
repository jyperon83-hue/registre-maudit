import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/db/app_database.dart';
import 'package:mordheim_app/data/db/warband_repository.dart';
import 'package:mordheim_app/domain/models/rules/stat.dart';
import 'package:mordheim_app/domain/models/warband/advance.dart';
import 'package:mordheim_app/domain/models/warband/warband_state.dart';

const sample = WarbandState(
  typeId: 'chasseurs_de_tresors_nains',
  name: 'Les Barbes',
  startingGold: 500,
  heroes: [
    WarriorState(
      id: 'noble',
      typeId: 'noble',
      name: 'Thorgrim',
      startingXp: 20,
      equipment: [
        OwnedItem(item: 'gromril_weapon', baseItem: 'axe'),
        OwnedItem(item: 'pistol', pair: true),
        OwnedItem(item: 'dagger'),
      ],
    ),
  ],
  henchmen: [
    WarriorState(
      id: 'c',
      typeId: 'clansman',
      size: 3,
      equipment: [OwnedItem(item: 'axe')],
    ),
    WarriorState(id: 'b', typeId: 'beardling', name: 'Les Jeunes', size: 2),
  ],
);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase db;
  late WarbandRepository repo;
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = WarbandRepository(db);
  });
  tearDown(() => db.close());

  test('enregistrer puis relire une bande : état identique', () async {
    await repo.create('w1', sample);
    final loaded = await repo.load('w1');
    expect(loaded!.state, sample);
    expect(loaded.id, 'w1');
  });

  test('le journal de progression est relu à l\'identique, dans l\'ordre', () async {
    final day = DateTime(2026, 12, 4, 21, 30);
    final state = sample.copyWith(
      heroes: [
        sample.heroes.single.copyWith(
          advances: [
            Advance.experience(date: day, gameId: 'g1', xp: 3),
            Advance.stat(date: day, stat: Stat.a, value: 1),
            Advance.skill(date: day, skillId: 'resilient', listId: 'strength'),
            Advance.experience(date: day, xp: 1),
            Advance.spell(date: day, gameId: 'g1', spellId: 'warpfire', starting: true),
          ],
        ),
        WarriorState(
          id: 'promu',
          typeId: 'clansman',
          advances: [
            Advance.stat(date: day, stat: Stat.ld, value: 1),
            Advance.promotion(date: day, skillLists: const ['combat', 'strength']),
            Advance.retirement(date: day, gameId: 'g2', reason: RetirementReason.dead),
          ],
        ),
        WarriorState(
          id: 'groupe',
          typeId: 'clansman',
          size: 4,
          advances: [Advance.retirement(date: day, count: 2, reason: RetirementReason.dismissed)],
        ),
      ],
    );
    await repo.create('w1', state);
    expect((await repo.load('w1'))!.state, state);
    // Remplacer l'état ne laisse pas d'entrées orphelines.
    await repo.save('w1', sample);
    expect((await repo.load('w1'))!.state, sample);
    expect(await db.select(db.advances).get(), isEmpty);
  });

  test('sorts dans le journal', () async {
    final state = WarbandState(
      typeId: 'skaven_eshin',
      name: 'S',
      startingGold: 500,
      heroes: [
        WarriorState(
          id: 's',
          typeId: 'eshin_sorcerer',
          advances: [Advance.spell(date: DateTime(2026), spellId: 'warpfire')],
        ),
      ],
    );
    await repo.create('w2', state);
    expect((await repo.load('w2'))!.state, state);
  });

  test('les options gardent leur ordre d\'achat', () async {
    const state = WarbandState(
      typeId: 'culte_des_possedes',
      name: 'Culte',
      startingGold: 500,
      heroes: [
        WarriorState(id: 'm', typeId: 'mutant', options: ['spines', 'daemon_soul', 'tentacle']),
      ],
    );
    await repo.create('w', state);
    expect((await repo.load('w'))!.state, state);
  });

  test('save remplace tout l\'état', () async {
    await repo.create('w1', sample);
    final changed = sample.copyWith(name: 'Renommée', henchmen: [sample.henchmen.last.copyWith(size: 5)]);
    await repo.save('w1', changed);
    expect((await repo.load('w1'))!.state, changed);
    // Les lignes des guerriers retirés ont disparu (pas d'orphelins).
    expect(await db.select(db.warriors).get(), hasLength(2));
    expect(await db.select(db.warriorItems).get(), hasLength(3));
  });

  test('save d\'une bande inconnue échoue sans rien écrire', () async {
    await expectLater(repo.save('absente', sample), throwsStateError);
    expect(await db.select(db.warriors).get(), isEmpty);
  });

  test('supprimer une bande supprime ses guerriers, objets et options', () async {
    await repo.create('w1', sample);
    await repo.delete('w1');
    expect(await repo.load('w1'), isNull);
    expect(await db.select(db.warriors).get(), isEmpty);
    expect(await db.select(db.warriorItems).get(), isEmpty);
  });

  test('liste des bandes, la plus récente d\'abord, mise à jour en direct', () async {
    const empty = WarbandState(typeId: 'skaven_eshin', name: '', startingGold: 500);
    await repo.create('ancienne', empty.copyWith(name: 'Ancienne'), createdAt: DateTime(2026, 1, 1));
    await repo.create('recente', empty.copyWith(name: 'Récente'), createdAt: DateTime(2026, 6, 1));
    final stream = repo.watchAll();
    expect((await stream.first).map((w) => w.state.name), ['Récente', 'Ancienne']);
    final next = stream.skip(1).first;
    await repo.save('ancienne', empty.copyWith(name: 'Modifiée'));
    expect((await next).map((w) => w.state.name), ['Récente', 'Modifiée']);
  });

  test('la bande est retrouvée intacte après fermeture et réouverture de la base', () async {
    final dir = await Directory.systemTemp.createTemp('bandes');
    final file = File('${dir.path}/bandes.sqlite');
    try {
      final first = AppDatabase(NativeDatabase(file));
      await WarbandRepository(first).create('w1', sample);
      await first.close();

      final reopened = AppDatabase(NativeDatabase(file));
      expect((await WarbandRepository(reopened).load('w1'))!.state, sample);
      await reopened.close();
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
