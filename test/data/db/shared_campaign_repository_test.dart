// Lot D (SPEC §6.4) : synchronisation d'une campagne partagée entre
// l'organisateur et un joueur, chacun avec sa propre base. Le paquet passe
// par JSON comme sur le réseau.

import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/db/app_database.dart';
import 'package:mordheim_app/data/db/campaign_repository.dart';
import 'package:mordheim_app/data/db/shared_campaign_repository.dart';
import 'package:mordheim_app/data/db/warband_repository.dart';
import 'package:mordheim_app/domain/engine/campaign_engine.dart';
import 'package:mordheim_app/domain/models/campaign/campaign.dart';
import 'package:mordheim_app/domain/models/campaign/shared_campaign.dart';
import 'package:mordheim_app/domain/models/warband/warband_state.dart';

const hostDevice = 'appareil-hote';
const memberDevice = 'appareil-joueur';

WarbandState band(String name, {int gold = 500}) =>
    WarbandState(typeId: 'mercenaires_reikland', name: name, startingGold: gold);

/// Aller-retour JSON, comme le paquet envoyé sur le réseau.
SyncBundle wire(SyncBundle b) => SyncBundle.fromJson(jsonDecode(jsonEncode(b.toJson())) as Map<String, Object?>);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase host;
  late AppDatabase member;
  final day = DateTime(2026, 12, 30);
  final campaign = Campaign(id: 'camp', name: 'Les Ruines', startDate: day);

  setUp(() async {
    host = AppDatabase(NativeDatabase.memory());
    member = AppDatabase(NativeDatabase.memory());
    await WarbandRepository(host).create('h1', band('Bande hôte'));
    await CampaignRepository(host).create(campaign.copyWith(sharedRole: SharedRole.host, shareCode: '123456'), ['h1']);
    await WarbandRepository(member).create('m1', band('Bande joueur'));
  });
  tearDown(() async {
    await host.close();
    await member.close();
  });

  Future<SyncBundle> hostBundle() async =>
      wire((await SharedCampaignRepository(host).bundle('camp', deviceId: hostDevice, playerName: 'Hôte'))!);

  SharedWarband memberBand(WarbandState state) =>
      SharedWarband(id: 'm1', owner: 'Joueur', ownerDevice: memberDevice, createdAt: day, state: state);

  test('rejoindre : la campagne et la bande de l\'hôte arrivent en lecture seule', () async {
    final b = await hostBundle();
    expect(b.campaign.sharedRole, isNull);
    expect(b.campaign.shareCode, isNull);
    expect(b.warbands.single.ownerDevice, hostDevice);

    await SharedCampaignRepository(member).apply(b, deviceId: memberDevice, hostAddress: '192.168.1.10:4040');
    final data = (await CampaignRepository(member).load('camp'))!;
    expect(data.campaign.sharedRole, SharedRole.member);
    expect(data.campaign.hostAddress, '192.168.1.10:4040');
    final remote = (await WarbandRepository(member).load('h1'))!;
    expect(remote.isRemote, isTrue);
    expect(remote.owner, 'Hôte');
    expect(remote.campaignId, 'camp');
    // La bande reçue n'apparaît pas dans l'onglet Bandes du joueur.
    final mine = await WarbandRepository(member).watchAll().first;
    expect(mine.map((w) => w.id), ['m1']);
  });

  test('l\'hôte reçoit la bande d\'un joueur et monte de version', () async {
    final shared = SharedCampaignRepository(host);
    expect(await shared.receiveWarband('camp', memberBand(band('Bande joueur'))), isTrue);
    final data = (await CampaignRepository(host).load('camp'))!;
    expect(data.enrolled, {'h1', 'm1'});
    expect(data.campaign.syncVersion, 1);
    expect((await WarbandRepository(host).load('m1'))!.ownerDevice, memberDevice);

    // Un autre appareil ne peut pas remplacer cette bande, ni celle de l'hôte.
    final intruder = memberBand(band('Pirate')).copyWith(ownerDevice: 'autre');
    expect(await shared.receiveWarband('camp', intruder), isFalse);
    expect(await shared.receiveWarband('camp', intruder.copyWith(id: 'h1')), isFalse);
    expect((await WarbandRepository(host).load('h1'))!.state.name, 'Bande hôte');
  });

  test('une bande du joueur n\'est jamais écrasée par le paquet de l\'hôte', () async {
    await SharedCampaignRepository(host).receiveWarband('camp', memberBand(band('Ancienne version')));
    await SharedCampaignRepository(member).apply(await hostBundle(), deviceId: memberDevice);
    final mine = (await WarbandRepository(member).load('m1'))!;
    expect(mine.state.name, 'Bande joueur');
    expect(mine.isRemote, isFalse);
    expect(mine.campaignId, 'camp');
  });

  test('partie : après-parties rendues, clôture d\'office, instantanés repris sans doublon', () async {
    final hostShared = SharedCampaignRepository(host);
    final hostCampaigns = CampaignRepository(host);
    await hostShared.receiveWarband('camp', memberBand(band('Bande joueur')));
    final game = CampaignGame(id: 'g1', campaignId: 'camp', number: 1, date: day, warbandIds: ['h1', 'm1']);
    await hostCampaigns.recordGame(game, const []);

    // Le joueur rend son après-partie : la partie attend encore l'hôte.
    expect(await hostShared.report('camp', 'g1', memberBand(band('Bande joueur', gold: 520)), day), isTrue);
    var g = (await hostCampaigns.load('camp'))!.games.single;
    expect(g.reported, ['m1']);
    expect(const CampaignEngine().awaitingReport(g), ['h1']);
    expect(const CampaignEngine().readyToClose(g), isFalse);
    expect((await WarbandRepository(host).load('m1'))!.state.startingGold, 520);

    // Une bande non engagée ne peut pas rendre d'après-partie.
    final other = SharedWarband(id: 'x', owner: 'X', ownerDevice: 'x', createdAt: day, state: band('X'));
    expect(await hostShared.report('camp', 'g1', other, day), isFalse);

    await hostShared.markReported('g1', 'h1', day);
    g = (await hostCampaigns.load('camp'))!.games.single;
    expect(const CampaignEngine().readyToClose(g), isTrue);
    final snaps = [
      for (final id in ['h1', 'm1'])
        WarbandSnapshot(
          warbandId: id,
          campaignId: 'camp',
          gameId: 'g1',
          gameNumber: 1,
          date: day,
          rating: 0,
          state: (await WarbandRepository(host).load(id))!.state,
        ),
    ];
    await hostCampaigns.closeGame('g1', day, snaps);

    // Le joueur reçoit deux fois le paquet : aucun doublon.
    final memberShared = SharedCampaignRepository(member);
    await memberShared.apply(await hostBundle(), deviceId: memberDevice);
    await memberShared.apply(await hostBundle(), deviceId: memberDevice);
    final data = (await CampaignRepository(member).load('camp'))!;
    expect(data.games.single.isClosed, isTrue);
    expect(data.games.single.reported.toSet(), {'h1', 'm1'});
    expect(data.snapshots, hasLength(2));
    expect((await WarbandRepository(member).load('m1'))!.state.startingGold, 500);
  });

  test('une partie supprimée chez l\'hôte disparaît chez le joueur', () async {
    final game = CampaignGame(id: 'g1', campaignId: 'camp', number: 1, date: day, warbandIds: ['h1']);
    await CampaignRepository(host).recordGame(game, const []);
    final memberShared = SharedCampaignRepository(member);
    await memberShared.apply(await hostBundle(), deviceId: memberDevice);
    expect((await CampaignRepository(member).load('camp'))!.games, hasLength(1));

    await (host.delete(host.campaignGames)..where((g) => g.id.equals('g1'))).go();
    await memberShared.apply(await hostBundle(), deviceId: memberDevice);
    expect((await CampaignRepository(member).load('camp'))!.games, isEmpty);
  });

  test('version et rôle', () async {
    final shared = SharedCampaignRepository(host);
    expect(await shared.bumpVersion('camp'), 1);
    expect(await shared.bumpVersion('camp'), 2);
    await shared.setShared('camp', null);
    final c = (await CampaignRepository(host).load('camp'))!.campaign;
    expect(c.isShared, isFalse);
    expect(c.syncVersion, 2);
    expect(await shared.bundle('inconnue', deviceId: hostDevice, playerName: 'Hôte'), isNull);
  });
}
