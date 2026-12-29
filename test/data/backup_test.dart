// Critère d'acceptation du lot L5 (SPEC §6) : export d'une campagne puis
// import sur un autre téléphone : bandes, parties et instantanés identiques
// (F19). L'« autre téléphone » est une seconde base, vide.

import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/backup/backup_file.dart';
import 'package:mordheim_app/data/db/app_database.dart';
import 'package:mordheim_app/data/db/campaign_repository.dart';
import 'package:mordheim_app/data/db/db_providers.dart';
import 'package:mordheim_app/data/db/free_game_repository.dart';
import 'package:mordheim_app/domain/models/campaign/free_game.dart';
import 'package:mordheim_app/data/db/warband_repository.dart';
import 'package:mordheim_app/data/rules/rules_providers.dart';
import 'package:mordheim_app/domain/engine/creation_actions.dart';
import 'package:mordheim_app/domain/engine/progression_actions.dart';
import 'package:mordheim_app/domain/models/rules/stat.dart';
import 'package:mordheim_app/domain/models/warband/advance.dart';
import 'package:mordheim_app/domain/models/warband/warband_state.dart';
import 'package:mordheim_app/ui/state/campaigns.dart';
import 'package:mordheim_app/ui/state/export.dart';
import 'package:mordheim_app/ui/state/warband_editor.dart';

import '../support/fake_files.dart';
import '../support/rules_sources.dart';

/// Un téléphone : sa base et son état d'application.
class Phone {
  Phone() : db = AppDatabase(NativeDatabase.memory()) {
    container = ProviderContainer(
      overrides: [
        rulesSourceProvider.overrideWithValue(MemoryRulesSource.real()),
        databaseProvider.overrideWithValue(db),
        fileGatewayProvider.overrideWithValue(files),
      ],
    );
  }

  final AppDatabase db;
  final files = FakeFiles();
  late final ProviderContainer container;

  ExportActions get export => container.read(exportActionsProvider);
  Future<CampaignData> campaign(String id) async => (await CampaignRepository(db).load(id))!;
  Future<StoredWarband?> warband(String id) => WarbandRepository(db).load(id);
  Future<List<FreeGame>> freeGames(String warbandId) => FreeGameRepository(db).listFor(warbandId);
  Future<List<StoredWarband>> allWarbands() async => [
    for (final row in await db.select(db.warbands).get()) (await warband(row.id))!,
  ];

  Future<void> dispose() async {
    container.dispose();
    await db.close();
  }
}

const warbands = [
  ('a', 'skaven_eshin', 'assassin_adept'),
  ('b', 'mercenaires_reikland', 'captain'),
  ('c', 'soeurs_de_sigmar', 'matriarch'),
  ('d', 'horde_orque', 'orc_boss'),
  // Retirée après la partie 1 : ses instantanés restent dans la campagne.
  ('e', 'chasseurs_de_sorcieres', 'witch_hunter_captain'),
];

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final day = DateTime(2026, 12, 4);
  late Phone phone;
  late String campaignId;

  /// Campagne de 5 bandes sur 3 parties clôturées, plus une partie en cours ;
  /// la bande `e` est retirée après la partie 1.
  Future<void> playCampaign(Phone phone) async {
    final c = phone.container;
    await c.read(rulesCatalogProvider.future);
    WarbandEditor editor(String id) => c.read(warbandEditorProvider(id).notifier);
    for (final (id, type, leader) in warbands) {
      await WarbandRepository(phone.db).create(
        id,
        WarbandState(typeId: type, name: 'Bande « $id »', startingGold: 500),
        createdAt: day,
      );
      c.listen(warbandEditorProvider(id), (_, _) {});
      await c.read(warbandEditorProvider(id).future);
      expect(await editor(id).apply(RecruitHero(id: '$id-chef', typeId: leader), 'Recrutement'), isEmpty);
    }
    // Partie libre de « a » (V2-1), notée hors campagne.
    await FreeGameRepository(phone.db).insert(
      FreeGame(id: 'libre', warbandId: 'a', date: day, opponent: 'Paul', result: FreeGameResult.win, notes: 'Ruines'),
    );
    final actions = c.read(campaignActionsProvider);
    campaignId = await actions.create(
      name: 'Campagne d\'hiver',
      startDate: day,
      warbandIds: [for (final w in warbands) w.$1],
    );
    for (var n = 1; n <= 4; n++) {
      final engaged = [for (final w in warbands) w.$1].where((w) => n == 1 || w != 'e').toList();
      final result = await actions.recordGame(
        await phone.campaign(campaignId),
        date: day.add(Duration(days: 7 * n)),
        warbandIds: engaged,
        winnerId: n.isOdd ? 'a' : null,
      );
      expect(result.violations, isEmpty);
      final game = (await phone.campaign(campaignId)).games.last;
      // Le chef de « c » meurt à la partie 3 : il ne gagne plus d'XP ensuite.
      for (final w in engaged.where((w) => !(w == 'c' && n == 4))) {
        expect(
          await editor(w).progress(RecordExperience(gains: {'$w-chef': n}, date: game.date, gameId: game.id), 'XP'),
          isEmpty,
        );
      }
      await editor('b').progress(AddStatGain(warriorId: 'b-chef', stat: Stat.a, date: game.date, gameId: game.id), 'A');
      if (n == 3) {
        final death = RetireWarrior(
          warriorId: 'c-chef',
          reason: RetirementReason.dead,
          date: game.date,
          gameId: game.id,
        );
        expect(await editor('c').progress(death, 'Mort'), isEmpty);
      }
      if (n < 4) expect(await actions.closeGame(game), isEmpty);
      if (n == 1) expect(await actions.withdraw(await phone.campaign(campaignId), 'e'), isEmpty);
    }
  }

  setUp(() async {
    phone = Phone();
    await playCampaign(phone);
  });

  tearDown(() => phone.dispose());

  test('critère L5 : campagne exportée puis importée sur un autre téléphone, identique', () async {
    await phone.export.exportCampaign(campaignId);
    final shared = phone.files.shared.single;
    expect(shared.name, 'campagne-campagne-d-hiver.json');
    expect(shared.mimeType, jsonMimeType);

    final other = Phone();
    addTearDown(other.dispose);
    await other.container.read(rulesCatalogProvider.future);
    other.files.toPick = shared.bytes;
    final preview = (await other.export.pickImport())!;
    expect(preview.asCopy, isFalse);
    expect(preview.file.kind, BackupKind.campaign);
    await other.export.import(preview);

    final before = await phone.campaign(campaignId);
    final after = await other.campaign(campaignId);
    expect(after.campaign, before.campaign);
    expect(after.games, before.games);
    expect(after.games, hasLength(4));
    expect(after.games.last.isClosed, isFalse, reason: 'la partie en cours reste en cours');
    expect(after.snapshots, before.snapshots);
    expect(after.snapshots, hasLength(5 + 5 + 4 + 4), reason: 'création + parties 1 (avec e) à 3');
    expect(after.names, before.names);
    // Bandes : mêmes ids, dates, états (journal compris) et inscriptions ; la
    // bande retirée est importée hors campagne.
    final mine = await phone.allWarbands();
    final theirs = await other.allWarbands();
    expect(theirs, hasLength(5));
    for (final w in mine) {
      final t = theirs.singleWhere((x) => x.id == w.id);
      expect(t.state, w.state);
      expect(t.createdAt, w.createdAt);
      expect(t.campaignId, w.campaignId);
    }
    expect(theirs.singleWhere((w) => w.id == 'e').campaignId, isNull);
    // La partie libre de « a » est importée telle quelle.
    expect(await other.freeGames('a'), await phone.freeGames('a'));
    expect(await other.freeGames('a'), hasLength(1));
    // Le retrait du chef de « c » est conservé, rattaché à la partie 3.
    final death = theirs.singleWhere((w) => w.id == 'c').state.warrior('c-chef')!.advances.whereType<Retirement>();
    expect(death.single.gameId, after.games[2].id);
    // La partie en cours continue sur l'autre téléphone : les saisies de la
    // bande y sont rattachées.
    expect(other.container.read(campaignEngineProvider).openGameFor('a', after.games)?.number, 4);
  });

  test('fichier lisible, avec format et version', () async {
    final file = await phone.export.exportCampaign(campaignId).then((_) => phone.files.shared.single);
    final json = jsonDecode(utf8.decode(file.bytes)) as Map<String, Object?>;
    expect(json['format'], BackupFile.formatId);
    expect(json['version'], BackupFile.version);
    expect(json['kind'], 'campaign');
    expect(utf8.decode(file.bytes), contains('Bande « a »'));
  });

  test('un fichier de version 1 (sans retrait) reste lisible', () async {
    await phone.export.exportWarband('a');
    final json = jsonDecode(utf8.decode(phone.files.shared.single.bytes)) as Map<String, Object?>;
    json['version'] = 1;
    final other = Phone();
    addTearDown(other.dispose);
    await other.container.read(rulesCatalogProvider.future);
    other.files.toPick = Uint8List.fromList(utf8.encode(jsonEncode(json)));
    final preview = (await other.export.pickImport())!;
    await other.export.import(preview);
    expect((await other.warband('a'))!.state, (await phone.warband('a'))!.state);
  });

  test('import sur le même téléphone : copie à part, original intact', () async {
    final before = await phone.campaign(campaignId);
    final warbandCount = (await phone.allWarbands()).length;
    await phone.export.exportCampaign(campaignId);
    phone.files.toPick = phone.files.shared.single.bytes;
    final preview = (await phone.export.pickImport())!;
    expect(preview.asCopy, isTrue);
    final copy = await phone.export.import(preview);

    expect(copy.campaign!.id, isNot(campaignId));
    expect(copy.title, 'Campagne d\'hiver (copie)');
    expect(await phone.campaign(campaignId), isA<CampaignData>());
    expect((await phone.campaign(campaignId)).snapshots, before.snapshots);
    expect(await phone.allWarbands(), hasLength(warbandCount + 5));

    final imported = await phone.campaign(copy.campaign!.id);
    expect(imported.games, hasLength(4));
    expect(imported.snapshots, hasLength(before.snapshots.length));
    expect(imported.warbands.map((w) => w.state.name), everyElement(endsWith(' (copie)')));
    // Aucun id partagé avec l'original, et le journal suit les nouvelles
    // parties.
    final originalIds = {for (final w in before.warbands) w.id, for (final g in before.games) g.id};
    expect(imported.warbands.map((w) => w.id).toSet().intersection(originalIds), isEmpty);
    expect(imported.games.map((g) => g.id).toSet().intersection(originalIds), isEmpty);
    // La partie libre suit la copie de sa bande, avec un nouvel id.
    final a = imported.warbands.singleWhere((w) => w.state.name == 'Bande « a » (copie)');
    final freeCopy = (await phone.freeGames(a.id)).single;
    expect(freeCopy.id, isNot('libre'));
    expect(freeCopy.copyWith(id: 'libre', warbandId: 'a'), (await phone.freeGames('a')).single);
    final b = imported.warbands.singleWhere((w) => w.state.name == 'Bande « b » (copie)');
    expect(b.state.heroes.single.id, isNot('b-chef'));
    final journal = b.state.heroes.single.advances.whereType<ExperienceGain>();
    expect([for (final a in journal) a.gameId], [for (final g in imported.games) g.id]);
    // Le journal d'or (V2-3) s'ouvre à la première partie, nouvel id compris.
    expect(b.state.gold.first.kind, GoldKind.start);
    expect(b.state.gold.first.gameId, imported.games.first.id);
    // Instantanés identiques à l'original, ids mis à part.
    final snap = imported.snapshot(b.id, 2)!;
    final original = before.snapshot('b', 2)!;
    expect(snap.rating, original.rating);
    expect(snap.state.heroes.single.statGains, original.state.heroes.single.statGains);
    expect(snap.state.name, original.state.name, reason: 'un instantané garde le nom de l\'époque');
  });

  test('bande seule : état courant, hors campagne, sur un autre téléphone', () async {
    await phone.export.exportWarband('b');
    final shared = phone.files.shared.single;
    expect(shared.name, 'bande-bande-b.json');
    final other = Phone();
    addTearDown(other.dispose);
    await other.container.read(rulesCatalogProvider.future);
    other.files.toPick = shared.bytes;
    final preview = (await other.export.pickImport())!;
    expect(preview.file.kind, BackupKind.warband);
    expect(preview.asCopy, isFalse);
    await other.export.import(preview);
    final w = (await other.warband('b'))!;
    expect(w.state, (await phone.warband('b'))!.state);
    expect(w.campaignId, isNull);
  });

  test('import annulé : rien à faire', () async {
    expect(await phone.export.pickImport(), isNull);
  });

  group('fichiers refusés, avec un message lisible', () {
    Future<String> refusal(String text) async {
      phone.files.toPick = Uint8List.fromList(utf8.encode(text));
      try {
        await phone.export.pickImport();
      } on BackupException catch (e) {
        return e.message;
      }
      fail('fichier accepté');
    }

    Future<Map<String, Object?>> exported() async {
      await phone.export.exportCampaign(campaignId);
      return jsonDecode(utf8.decode(phone.files.shared.last.bytes)) as Map<String, Object?>;
    }

    test('pas du JSON', () async => expect(await refusal('PDF ?'), contains('pas un fichier JSON')));

    test('pas du texte', () async {
      phone.files.toPick = Uint8List.fromList([0xff, 0xfe, 0x00]);
      expect(phone.export.pickImport(), throwsA(isA<BackupException>()));
    });

    test('autre application', () async {
      expect(await refusal('{"a": 1}'), contains('pas une sauvegarde de cette application'));
    });

    test('version plus récente', () async {
      final json = await exported()
        ..['version'] = BackupFile.version + 1;
      expect(await refusal(jsonEncode(json)), contains('version plus récente'));
    });

    test('champ manquant', () async {
      final json = await exported();
      ((json['games']! as List).first as Map).remove('date');
      expect(await refusal(jsonEncode(json)), contains('incomplet ou abîmé'));
    });

    test('partie engageant une bande absente', () async {
      final json = await exported();
      (json['warbands']! as List).removeWhere((w) => (w as Map)['id'] == 'e');
      final message = await refusal(jsonEncode(json));
      expect(message, contains('Partie 1 : une bande engagée est absente.'));
      expect(message, contains('sa bande est absente'));
    });

    test('objet, option, compétence ou sort inconnus des règles installées', () async {
      final json = await exported();
      final state = ((json['warbands']! as List).first as Map)['state'] as Map;
      final chef = (state['heroes'] as List).first as Map;
      chef['equipment'] = [
        {'item': 'laser'},
      ];
      chef['options'] = ['aile'];
      (chef['advances'] as List)
        ..add({'kind': 'skill', 'date': '2026-12-04T00:00:00.000', 'skillId': 'vol', 'listId': 'combat'})
        ..add({'kind': 'spell', 'date': '2026-12-04T00:00:00.000', 'spellId': 'boule_de_feu'});
      final message = await refusal(jsonEncode(json));
      expect(message, contains('objet inconnu (laser)'));
      expect(message, contains('option inconnue (aile)'));
      expect(message, contains('compétence inconnue (vol)'));
      expect(message, contains('sort inconnu (boule_de_feu)'));
    });

    test('type de bande inconnu des règles installées', () async {
      final json = await exported();
      (((json['warbands']! as List).first as Map)['state'] as Map)['typeId'] = 'nains_du_chaos';
      expect(await refusal(jsonEncode(json)), contains('type de bande inconnu (nains_du_chaos)'));
    });
  });

  test('import atomique : un échec n\'écrit rien', () async {
    final file = await phone.container.read(backupRepositoryProvider).exportCampaign(campaignId);
    // Ids déjà présents : l'insertion échoue en cours de route.
    final renamed = BackupFile(
      kind: file.kind,
      exportedAt: file.exportedAt,
      campaign: file.campaign!.copyWith(id: 'nouvelle'),
      warbands: file.warbands,
    );
    final count = (await phone.db.select(phone.db.campaigns).get()).length;
    await expectLater(phone.container.read(backupRepositoryProvider).import(renamed), throwsA(anything));
    expect(await phone.db.select(phone.db.campaigns).get(), hasLength(count));
  });

  test('BackupFile.check : sauvegarde de bande avec une campagne refusée', () {
    final w = BackupWarband(
      id: 'x',
      createdAt: day,
      state: const WarbandState(typeId: 't', name: 'n', startingGold: 0),
    );
    expect(BackupFile(kind: BackupKind.warband, exportedAt: day, warbands: [w]).check(), isEmpty);
    expect(BackupFile(kind: BackupKind.warband, exportedAt: day, warbands: [w, w]).check(), hasLength(2));
    expect(BackupFile(kind: BackupKind.campaign, exportedAt: day, warbands: [w]).check(), [
      'La campagne est absente du fichier.',
    ]);
  });
}
