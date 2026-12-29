// Critère d'acceptation du lot L4 (SPEC §6) : campagne de 4 bandes sur 5
// parties ; l'état de chaque bande après la partie 2 est consultable et
// identique à ce qu'il était ; le graphique montre 6 points par bande
// (création + 5 parties).

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/db/app_database.dart';
import 'package:mordheim_app/data/db/campaign_repository.dart';
import 'package:mordheim_app/data/db/db_providers.dart';
import 'package:mordheim_app/data/db/warband_repository.dart';
import 'package:mordheim_app/data/rules/rules_providers.dart';
import 'package:mordheim_app/domain/engine/creation_actions.dart';
import 'package:mordheim_app/domain/engine/post_battle_engine.dart';
import 'package:mordheim_app/domain/engine/progression_actions.dart';
import 'package:mordheim_app/domain/engine/rule_violation.dart';
import 'package:mordheim_app/domain/models/rules/stat.dart';
import 'package:mordheim_app/domain/models/warband/advance.dart';
import 'package:mordheim_app/domain/models/warband/warband_state.dart';
import 'package:mordheim_app/ui/state/campaigns.dart';
import 'package:mordheim_app/ui/state/warband_editor.dart';

import '../../support/rules_sources.dart';

/// Bandes de la campagne : id, type, chef.
const warbands = [
  ('a', 'skaven_eshin', 'assassin_adept'),
  ('b', 'mercenaires_reikland', 'captain'),
  ('c', 'soeurs_de_sigmar', 'matriarch'),
  ('d', 'horde_orque', 'orc_boss'),
];

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late ProviderContainer container;
  late AppDatabase db;
  final day = DateTime(2026, 12, 4);

  WarbandEditor editor(String id) => container.read(warbandEditorProvider(id).notifier);
  Future<WarbandState> stored(String id) async => (await WarbandRepository(db).load(id))!.state;
  Future<CampaignData> campaign(String id) async => (await CampaignRepository(db).load(id))!;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        rulesSourceProvider.overrideWithValue(MemoryRulesSource.real()),
        databaseProvider.overrideWithValue(db),
      ],
    );
    await container.read(rulesCatalogProvider.future);
    for (final (id, type, leader) in warbands) {
      await WarbandRepository(db).create(id, WarbandState(typeId: type, name: 'Bande $id', startingGold: 500));
      container.listen(warbandEditorProvider(id), (_, _) {});
      await container.read(warbandEditorProvider(id).future);
      expect(await editor(id).apply(RecruitHero(id: '$id-chef', typeId: leader), 'Recrutement'), isEmpty);
    }
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  test('critère L4 : 4 bandes, 5 parties, état après la partie 2 identique, 6 points par bande', () async {
    final actions = container.read(campaignActionsProvider);
    final id = await actions.create(
      name: 'Mordheim 1999',
      startDate: day,
      warbandIds: [for (final w in warbands) w.$1],
    );
    final afterGame2 = <String, WarbandState>{};

    for (var n = 1; n <= 5; n++) {
      var data = await campaign(id);
      final result = await actions.recordGame(
        data,
        date: day.add(Duration(days: 7 * n)),
        warbandIds: [for (final w in warbands) w.$1],
        winnerId: 'a',
      );
      expect(result.violations, isEmpty);
      data = await campaign(id);
      final game = data.games.last;
      expect(game.number, n);
      expect(game.id, result.gameId);

      // Expérience et progression saisies pendant la partie.
      for (final (w, _, _) in warbands) {
        await container.read(warbandEditorProvider(w).future);
        expect(
          await editor(w).progress(RecordExperience(gains: {'$w-chef': n}, date: game.date, gameId: game.id), 'XP'),
          isEmpty,
        );
      }
      await editor('a')
          .progress(AddStatGain(warriorId: 'a-chef', stat: Stat.i, date: game.date, gameId: game.id), '+1 I');

      expect(await actions.closeGame(game), isEmpty);
      if (n == 2) {
        for (final (w, _, _) in warbands) {
          afterGame2[w] = await stored(w);
        }
      }
    }

    final data = await campaign(id);
    expect(data.games, hasLength(5));
    expect(data.games.every((g) => g.isClosed), isTrue);

    // L'état après la partie 2 est consultable et identique.
    for (final (w, _, _) in warbands) {
      final snapshot = data.snapshot(w, 2)!;
      expect(snapshot.state, afterGame2[w]);
      expect(snapshot.state.heroes.single.totalXp, isNot((await stored(w)).heroes.single.totalXp));
      expect(snapshot.rating, container.read(creationEngineProvider).rating(afterGame2[w]!));
    }
    expect(data.snapshot('a', 2)!.state.heroes.single.statGains, {Stat.i: 2});

    // 6 points par bande : création + 5 parties.
    final series = container.read(campaignEngineProvider).ratingSeries(data.snapshots);
    expect(series.keys, unorderedEquals(['a', 'b', 'c', 'd']));
    for (final points in series.values) {
      expect([for (final p in points) p.gameNumber], [0, 1, 2, 3, 4, 5]);
      // La valeur monte avec l'XP saisie.
      for (var i = 1; i < points.length; i++) {
        expect(points[i].rating, greaterThan(points[i - 1].rating));
      }
    }
    // Les saisies sont rattachées à leur partie (F08, F13).
    final journal = (await stored('b')).heroes.single.advances.whereType<ExperienceGain>();
    expect([for (final a in journal) a.gameId], [for (final g in data.games) g.id]);
  });

  test('instantané figé : une modification ultérieure ne le change pas', () async {
    final actions = container.read(campaignActionsProvider);
    final id = await actions.create(name: 'C', startDate: day, warbandIds: ['a', 'b']);
    await actions.recordGame(await campaign(id), date: day, warbandIds: ['a']);
    final creation = (await campaign(id)).snapshot('a', 0)!;
    expect((await campaign(id)).snapshot('b', 0), isNull); // b n'a pas encore joué

    await editor('a').edit((s) => s.copyWith(name: 'Renommée'), 'Renommer');
    await actions.closeGame((await campaign(id)).games.single);
    final data = await campaign(id);
    expect(data.snapshot('a', 0), creation);
    expect(data.snapshot('a', 0)!.state.name, 'Bande a');
    expect(data.snapshot('a', 1)!.state.name, 'Renommée');
  });

  test('la clôture vide l\'historique d\'annulation des bandes engagées', () async {
    final actions = container.read(campaignActionsProvider);
    final id = await actions.create(name: 'C', startDate: day, warbandIds: ['a', 'b']);
    await actions.recordGame(await campaign(id), date: day, warbandIds: ['a']);
    final game = (await campaign(id)).games.single;
    await container.read(warbandEditorProvider('a').future);
    await editor('a').progress(RecordExperience(gains: const {'a-chef': 2}, date: day, gameId: game.id), 'XP');
    await editor('b').edit((s) => s.copyWith(name: 'B2'), 'Renommer');
    expect(container.read(warbandEditorProvider('a')).requireValue.history, isNotEmpty);

    await actions.closeGame(game);
    expect((await container.read(warbandEditorProvider('a').future)).history, isEmpty);
    // La bande non engagée garde son historique.
    expect((await container.read(warbandEditorProvider('b').future)).history, isNotEmpty);
    // Une partie clôturée ne se clôture pas deux fois.
    expect(
      [for (final v in await actions.closeGame((await campaign(id)).games.single)) v.code],
      [ViolationCode.gameAlreadyClosed],
    );
  });

  test('inscription et retrait en cours de campagne (F14)', () async {
    final actions = container.read(campaignActionsProvider);
    final id = await actions.create(name: 'C', startDate: day, warbandIds: ['a', 'b']);
    final other = await actions.create(name: 'Autre', startDate: day, warbandIds: ['d']);
    expect((await campaign(id)).enrolled, {'a', 'b'});

    expect(await actions.enroll(await campaign(id), 'c'), isEmpty);
    expect([for (final v in await actions.enroll(await campaign(id), 'd')) v.code], [ViolationCode.alreadyEnrolled]);
    await actions.recordGame(await campaign(id), date: day, warbandIds: ['a', 'c']);
    expect(
      [for (final v in await actions.withdraw(await campaign(id), 'a')) v.code],
      [ViolationCode.warbandInOpenGame],
    );
    expect(await actions.withdraw(await campaign(id), 'b'), isEmpty);
    expect((await campaign(id)).enrolled, {'a', 'c'});

    await actions.closeGame((await campaign(id)).games.single);
    expect(await actions.withdraw(await campaign(id), 'a'), isEmpty);
    final data = await campaign(id);
    // La bande retirée garde ses instantanés et reste nommée dans les parties.
    expect(data.enrolled, {'c'});
    expect(data.snapshot('a', 1), isNotNull);
    expect(data.names['a'], 'Bande a');

    // Supprimer une campagne garde les bandes, hors campagne.
    await actions.delete(other);
    expect((await WarbandRepository(db).load('d'))!.campaignId, isNull);
  });

  test('vainqueur facultatif, modifiable parmi les bandes engagées', () async {
    final actions = container.read(campaignActionsProvider);
    final id = await actions.create(name: 'C', startDate: day, warbandIds: ['a', 'b', 'c']);
    await actions.recordGame(await campaign(id), date: day, warbandIds: ['a', 'b']);
    final game = (await campaign(id)).games.single;
    expect(game.winnerId, isNull);
    expect(await actions.setWinner(game, 'b'), isEmpty);
    expect((await campaign(id)).games.single.winnerId, 'b');
    expect([for (final v in await actions.setWinner(game, 'c')) v.code], [ViolationCode.winnerNotEngaged]);
    expect(
      [
        for (final v in (await actions.recordGame(await campaign(id), date: day, warbandIds: ['a'])).violations) v.code,
      ],
      [ViolationCode.gameInProgress],
    );
  });

  test('V2-4 : l\'instantané de la partie reflète l\'après-partie', () async {
    final actions = container.read(campaignActionsProvider);
    final id = await actions.create(name: 'Hiver', startDate: day, warbandIds: ['a']);
    final result = await actions.recordGame(await campaign(id), date: day, warbandIds: ['a']);
    final game = (await campaign(id)).games.single;
    expect(result.violations, isEmpty);
    expect((await stored('a')).started, isTrue, reason: 'la première partie démarre la bande');

    // Blessure grave du chef (D66 = 31, borgne) et malepierre trouvée.
    final engine = container.read(postBattleEngineProvider);
    final borgne = engine.lookup(engine.rules.injuries.heroes, 31)!;
    expect(
      await editor('a').runStep(
        (s) => engine.applyHeroInjury(
          s,
          'a-chef',
          [for (final e in borgne.effects) ResolvedEffect(e, source: borgne.name)],
          date: day,
          gameId: game.id,
        ),
        'Blessure',
      ),
      isEmpty,
    );
    expect(
      await editor('a')
          .runStep((s) => engine.applyExploration(s, shards: 3, date: day, gameId: game.id), 'Exploration'),
      isEmpty,
    );
    expect(await actions.closeGame(game), isEmpty);

    final snap = (await campaign(id)).snapshot('a', 1)!;
    expect(snap.state.wyrdstone, 3);
    expect(snap.state.heroes.single.injuryModifiers, {Stat.bs: -1});
  });
}
