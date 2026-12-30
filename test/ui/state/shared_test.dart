// Lot D (SPEC §6.4), critère d'acceptation : un organisateur et un joueur,
// chacun avec son téléphone (sa base, ses réglages), reliés en boucle locale.
// Le joueur rejoint avec sa bande, déclare une partie ; chacun fait son
// après-partie ; la partie se clôture d'office et chacun voit les deux bandes
// à jour, celle de l'autre en lecture seule.

import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/db/app_database.dart';
import 'package:mordheim_app/data/db/campaign_repository.dart';
import 'package:mordheim_app/data/db/db_providers.dart';
import 'package:mordheim_app/data/db/warband_repository.dart';
import 'package:mordheim_app/data/net/campaign_client.dart';
import 'package:mordheim_app/data/net/discovery.dart';
import 'package:mordheim_app/data/rules/rules_providers.dart';
import 'package:mordheim_app/domain/engine/creation_actions.dart';
import 'package:mordheim_app/domain/engine/progression_actions.dart';
import 'package:mordheim_app/domain/models/campaign/campaign.dart';
import 'package:mordheim_app/domain/models/warband/warband_state.dart';
import 'package:mordheim_app/ui/state/campaigns.dart';
import 'package:mordheim_app/ui/state/settings.dart';
import 'package:mordheim_app/ui/state/shared.dart';
import 'package:mordheim_app/ui/state/warband_editor.dart';

import '../../support/rules_sources.dart';

class SilentDiscovery implements CampaignDiscovery {
  @override
  Future<void> announce({required String name, required String campaignId, required int port}) async {}
  @override
  Future<void> stopAnnounce() async {}
  @override
  Stream<List<FoundCampaign>> browse() => const Stream.empty();
}

/// Un téléphone : sa base, ses réglages, ses providers.
class Phone {
  Phone(String player) : db = AppDatabase(NativeDatabase.memory()) {
    container = ProviderContainer(
      overrides: [
        rulesSourceProvider.overrideWithValue(MemoryRulesSource.real()),
        databaseProvider.overrideWithValue(db),
        settingsStoreProvider.overrideWithValue(MemorySettingsStore(AppSettings(playerName: player))),
        campaignDiscoveryProvider.overrideWithValue(SilentDiscovery()),
        shareServerBindProvider.overrideWithValue((address: InternetAddress.loopbackIPv4, port: 0)),
      ],
    );
  }

  final AppDatabase db;
  late final ProviderContainer container;

  SharedSync get sync => container.read(sharedSyncProvider.notifier);
  Future<CampaignData> campaign(String id) async => (await CampaignRepository(db).load(id))!;
  Future<StoredWarband> warband(String id) async => (await WarbandRepository(db).load(id))!;
  WarbandEditor editor(String id) => container.read(warbandEditorProvider(id).notifier);

  Future<void> init(String warbandId, String type, String leader) async {
    await container.read(rulesCatalogProvider.future);
    await container.read(settingsProvider.future);
    container.listen(sharedSyncProvider, (_, _) {});
    await WarbandRepository(db)
        .create(warbandId, WarbandState(typeId: type, name: 'Bande $warbandId', startingGold: 500));
    container.listen(warbandEditorProvider(warbandId), (_, _) {});
    await container.read(warbandEditorProvider(warbandId).future);
    expect(await editor(warbandId).apply(RecruitHero(id: '$warbandId-chef', typeId: leader), 'Chef'), isEmpty);
  }

  Future<void> dispose() async {
    container.dispose();
    await db.close();
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Phone host;
  late Phone member;
  final day = DateTime(2026, 12, 30);

  setUp(() async {
    host = Phone('Alice');
    member = Phone('Bruno');
    await host.init('h', 'mercenaires_reikland', 'captain');
    await member.init('m', 'skaven_eshin', 'assassin_adept');
  });
  tearDown(() async {
    await host.dispose();
    await member.dispose();
  });

  test('critère lot D : rejoindre, déclarer, après-parties, clôture d\'office', () async {
    final campaignId = await host.container
        .read(campaignActionsProvider)
        .create(name: 'Soirée Mordheim', startDate: day, warbandIds: ['h']);
    await host.sync.openSharing(campaignId);
    final hosted = (await host.campaign(campaignId)).campaign;
    expect(hosted.sharedRole, SharedRole.host);
    expect(hosted.shareCode, matches(RegExp(r'^\d{6}$')));
    final address = '127.0.0.1:${host.sync.hostPort(campaignId)}';

    // Code faux : refusé, rien n'est créé chez le joueur.
    await expectLater(
      member.sync.join(address: address, code: '------', warbandId: 'm'),
      throwsA(isA<CampaignNetError>()),
    );
    expect(await member.container.read(campaignRepositoryProvider).watchAll().first, isEmpty);

    // Le joueur rejoint avec sa bande.
    expect(await member.sync.join(address: address, code: hosted.shareCode!, warbandId: 'm'), campaignId);
    expect((await host.campaign(campaignId)).enrolled, {'h', 'm'});
    final hostCopy = await host.warband('m');
    expect(hostCopy.isRemote, isTrue);
    expect(hostCopy.owner, 'Bruno');
    var seen = await member.campaign(campaignId);
    expect(seen.campaign.sharedRole, SharedRole.member);
    expect(seen.enrolled, {'h', 'm'});
    expect((await member.warband('h')).owner, 'Alice');
    expect((await member.warband('m')).isRemote, isFalse);

    // Le joueur déclare la partie ; l'organisateur la contrôle.
    final refused = await member.sync.declareGame(campaignId, date: day, warbandIds: ['inconnue']);
    expect(refused.errors, isNotEmpty);
    final declared = await member.sync.declareGame(campaignId, date: day, warbandIds: ['h', 'm'], winnerId: 'm');
    expect(declared.errors, isEmpty);
    final game = (await host.campaign(campaignId)).games.single;
    expect(declared.gameId, game.id);
    expect(game.winnerId, 'm');
    // Sa bande commence sa campagne chez lui aussi (journal d'or).
    expect((await member.warband('m')).state.started, isTrue);

    // Après-partie du joueur : XP saisie, puis envoi.
    await member.container.read(warbandEditorProvider('m').future);
    expect(
      await member.editor('m').progress(RecordExperience(gains: {'m-chef': 3}, date: day, gameId: game.id), 'XP'),
      isEmpty,
    );
    expect(await member.sync.report('m', game), isNull);
    var g = (await host.campaign(campaignId)).games.single;
    expect(g.reported, ['m']);
    expect(g.isClosed, isFalse);
    expect((await host.warband('m')).state.totalXp, (await member.warband('m')).state.totalXp);

    // Après-partie de l'organisateur : la partie se clôture d'office.
    await host.container.read(warbandEditorProvider('h').future);
    expect(
      await host.editor('h').progress(RecordExperience(gains: {'h-chef': 1}, date: day, gameId: game.id), 'XP'),
      isEmpty,
    );
    expect(await host.sync.report('h', game), isNull);
    g = (await host.campaign(campaignId)).games.single;
    expect(g.isClosed, isTrue);
    expect((await host.campaign(campaignId)).snapshots.where((s) => s.gameNumber == 1), hasLength(2));

    // Le joueur relit : partie clôturée, instantanés et bande de l'organisateur
    // à jour.
    await member.sync.refresh(campaignId);
    seen = await member.campaign(campaignId);
    expect(seen.games.single.isClosed, isTrue);
    expect(seen.snapshots.where((s) => s.gameNumber == 1), hasLength(2));
    expect((await member.warband('h')).state.totalXp, (await host.warband('h')).state.totalXp);
    expect(member.container.read(sharedSyncProvider)[campaignId]?.error, isNull);

    // Rien de neuf : la relecture ne change rien.
    final version = seen.campaign.syncVersion;
    await member.sync.refresh(campaignId);
    expect((await member.campaign(campaignId)).campaign.syncVersion, version);

    // L'organisateur arrête le partage : le joueur voit l'erreur, garde sa copie.
    await host.sync.stopSharing(campaignId);
    await member.sync.refresh(campaignId);
    expect(member.container.read(sharedSyncProvider)[campaignId]?.error, isNotNull);

    // Quitter : la copie et la bande de l'organisateur disparaissent, la
    // sienne reste.
    await member.sync.leave(campaignId);
    expect(await WarbandRepository(member.db).load('h'), isNull);
    expect((await member.warband('m')).campaignId, isNull);
  });

  test('une bande déjà dans une autre campagne ne rejoint pas', () async {
    final campaignId = await host.container
        .read(campaignActionsProvider)
        .create(name: 'Soirée', startDate: day, warbandIds: ['h']);
    await host.sync.openSharing(campaignId);
    final code = (await host.campaign(campaignId)).campaign.shareCode!;
    await member.container.read(campaignActionsProvider).create(name: 'Locale', startDate: day, warbandIds: ['m']);
    await expectLater(
      member.sync.join(address: '127.0.0.1:${host.sync.hostPort(campaignId)}', code: code, warbandId: 'm'),
      throwsA(isA<CampaignNetError>()),
    );
    expect((await host.campaign(campaignId)).enrolled, {'h'});
  });
}
