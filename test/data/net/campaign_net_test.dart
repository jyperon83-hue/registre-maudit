// Lot D (SPEC §6.4) : serveur de l'organisateur et client du joueur, reliés
// en boucle locale ; l'organisateur est simulé ([FakeHost]).

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/ids.dart';
import 'package:mordheim_app/data/net/campaign_client.dart';
import 'package:mordheim_app/data/net/campaign_server.dart';
import 'package:mordheim_app/data/net/protocol.dart';
import 'package:mordheim_app/domain/models/campaign/campaign.dart';
import 'package:mordheim_app/domain/models/campaign/shared_campaign.dart';
import 'package:mordheim_app/domain/models/warband/warband_state.dart';

final day = DateTime(2026, 12, 30);

class FakeHost implements HostHandler {
  int version = 3;
  final uploads = <WarbandUpload>[];
  final games = <GameDeclaration>[];
  List<String> refuse = const [];

  @override
  Future<SyncBundle> bundle() async => SyncBundle(
    version: version,
    campaign: Campaign(id: 'camp', name: 'Les Ruines', startDate: day),
    games: const [],
    snapshots: const [],
    warbands: [for (final u in uploads) u.warband],
  );

  @override
  Future<List<String>> receiveWarband(WarbandUpload upload) async {
    if (refuse.isNotEmpty) return refuse;
    uploads.add(upload);
    version++;
    return const [];
  }

  @override
  Future<List<String>> declareGame(GameDeclaration declaration) async {
    if (refuse.isNotEmpty) return refuse;
    games.add(declaration);
    version++;
    return const [];
  }
}

SharedWarband band() => SharedWarband(
  id: 'm1',
  owner: 'Joueur',
  ownerDevice: 'appareil',
  createdAt: day,
  state: const WarbandState(typeId: 'mercenaires_reikland', name: 'Les Loups', startingGold: 500),
);

void main() {
  late FakeHost host;
  late CampaignServer server;
  var now = day;
  final clients = <CampaignClient>[];

  CampaignClient client({String code = '123456'}) {
    final c = CampaignClient('127.0.0.1:${server.port}', code);
    clients.add(c);
    return c;
  }

  setUp(() async {
    host = FakeHost();
    now = day;
    server = await CampaignServer.start(
      host,
      code: '123456',
      port: 0,
      address: InternetAddress.loopbackIPv4,
      clock: () => now,
    );
  });
  tearDown(() async {
    for (final c in clients) {
      c.close();
    }
    clients.clear();
    await server.stop();
  });

  test('info sans code, paquet avec code, 304 si rien de neuf', () async {
    final info = await client(code: 'faux').info();
    expect(info.name, 'Les Ruines');
    expect(info.version, 3);

    final c = client();
    expect((await c.fetch())!.campaign.id, 'camp');
    expect(await c.fetch(since: 3), isNull);
    expect((await c.fetch(since: 2))!.version, 3);
  });

  test('envoi de bande et déclaration de partie : paquet à jour en réponse', () async {
    final c = client();
    final reply = await c.sendWarband(WarbandUpload(warband: band(), gameId: 'g1'));
    expect(reply.ok, isTrue);
    expect(reply.bundle!.warbands.single.state.name, 'Les Loups');
    expect(host.uploads.single.gameId, 'g1');

    final game = await c.declareGame(GameDeclaration(deviceId: 'appareil', date: day, warbandIds: ['m1', 'h1']));
    expect(game.ok, isTrue);
    expect(game.bundle!.version, 5);
    expect(host.games.single.warbandIds, ['m1', 'h1']);
  });

  test('un refus de l\'organisateur revient en français, sans paquet', () async {
    host.refuse = ['La partie 1 est en cours : clôturez-la avant d\'en enregistrer une autre.'];
    final reply = await client().declareGame(GameDeclaration(deviceId: 'a', date: day, warbandIds: ['m1']));
    expect(reply.ok, isFalse);
    expect(reply.errors.single, contains('en cours'));
    expect(reply.bundle, isNull);
  });

  test('code faux refusé, puis blocage après 5 essais pendant une minute', () async {
    final bad = client(code: '000000');
    for (var i = 0; i < CampaignServer.maxFailures; i++) {
      await expectLater(
        bad.fetch(),
        throwsA(isA<CampaignNetError>().having((e) => e.message, 'message', contains('refusé'))),
      );
    }
    // Même le bon code est bloqué depuis cette adresse.
    await expectLater(
      client().fetch(),
      throwsA(isA<CampaignNetError>().having((e) => e.message, 'm', contains('minute'))),
    );
    now = now.add(CampaignServer.lockout);
    expect(await client().fetch(), isNotNull);
  });

  test('corps illisible ou trop gros refusé, le serveur continue', () async {
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    Future<int> post(List<int> bytes) async {
      final r = await http.post('127.0.0.1', server.port, '/v1/bande');
      r.headers.set(codeHeader, '123456');
      r.add(bytes);
      final res = await r.close();
      await res.drain<void>();
      return res.statusCode;
    }

    expect(await post(utf8.encode('{pas du json')), HttpStatus.badRequest);
    expect(await post(List.filled(maxBodyBytes + 1, 32)), HttpStatus.requestEntityTooLarge);
    expect(await client().fetch(), isNotNull);
  });

  test('organisateur absent ou adresse illisible : message clair', () async {
    final port = server.port;
    await server.stop();
    final c = CampaignClient('127.0.0.1:$port', '123456');
    clients.add(c);
    await expectLater(c.info(), throwsA(isA<CampaignNetError>()));
    server = await CampaignServer.start(host, code: '123456', port: 0, address: InternetAddress.loopbackIPv4);
    expect(() => CampaignClient.parseAddress('  '), throwsA(isA<CampaignNetError>()));
    expect(CampaignClient.parseAddress('192.168.1.20').port, preferredPort);
    expect(CampaignClient.parseAddress('192.168.1.20:5000').toString(), 'http://192.168.1.20:5000');
  });

  test('code de campagne : 6 chiffres', () {
    for (var i = 0; i < 50; i++) {
      expect(newShareCode(), matches(RegExp(r'^\d{6}$')));
    }
  });
}
