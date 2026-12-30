// Campagne partagée en réseau local (lot D, SPEC §6.4) : état et actions.
//
// - Organisateur : tant que l'application est ouverte, chaque campagne qu'il
//   partage est servie sur le réseau local (`CampaignServer`) et annoncée
//   (mDNS). Les requêtes des joueurs passent par [AppHostHandler], qui
//   applique les mêmes règles que sur ce téléphone (`CampaignActions`).
// - Joueur : la campagne est relue chez l'organisateur toutes les
//   [SharedSync.pollEvery] et fusionnée dans la base (ses propres bandes ne
//   sont jamais écrasées). Sa bande part à la fin de son après-partie.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/campaign_repository.dart';
import '../../data/db/db_providers.dart';
import '../../data/db/shared_campaign_repository.dart';
import '../../data/ids.dart';
import '../../data/net/campaign_client.dart';
import '../../data/net/campaign_server.dart';
import '../../data/net/discovery.dart';
import '../../data/net/protocol.dart';
import '../../domain/engine/creation_actions.dart';
import '../../domain/engine/creation_engine.dart';
import '../../domain/models/campaign/campaign.dart';
import '../../domain/models/campaign/shared_campaign.dart';
import '../../domain/models/warband/warband_state.dart';
import '../../l10n/strings.dart';
import 'campaigns.dart';
import 'settings.dart';
import 'warband_editor.dart';

final sharedCampaignRepositoryProvider = Provider<SharedCampaignRepository>(
  (ref) => SharedCampaignRepository(ref.watch(databaseProvider)),
);

/// Annonce et recherche sur le réseau ; remplacée dans les tests.
final campaignDiscoveryProvider = Provider<CampaignDiscovery>((ref) => BonsoirCampaignDiscovery());

/// Adresse et port d'écoute de l'organisateur ; les tests écoutent en boucle
/// locale sur un port libre.
final shareServerBindProvider = Provider<({InternetAddress address, int port})>(
  (ref) => (address: InternetAddress.anyIPv4, port: preferredPort),
);

/// Client vers l'organisateur ; remplaçable dans les tests.
final campaignClientFactoryProvider = Provider<CampaignClient Function(String address, String code)>(
  (ref) => CampaignClient.new,
);

/// État de la connexion d'une campagne partagée.
class ShareStatus {
  const ShareStatus({this.error, this.lastSync, this.addresses = const []});

  /// Dernière erreur (joueur : organisateur injoignable…), `null` si tout va.
  final String? error;
  final DateTime? lastSync;

  /// Organisateur : adresses `hôte:port` à donner aux joueurs.
  final List<String> addresses;
}

final sharedSyncProvider = NotifierProvider<SharedSync, Map<String, ShareStatus>>(SharedSync.new);

class SharedSync extends Notifier<Map<String, ShareStatus>> {
  static const pollEvery = Duration(seconds: 5);

  final _servers = <String, CampaignServer>{};
  Timer? _timer;
  bool _ticking = false;

  @override
  Map<String, ShareStatus> build() {
    // Démarre ou arrête serveurs et relecture selon les campagnes partagées.
    ref.listen(campaignListProvider, (_, next) {
      final shared = next.value?.where((c) => c.campaign.isShared).toList() ?? const [];
      if (shared.isEmpty) {
        _timer?.cancel();
        _timer = null;
      } else {
        _timer ??= Timer.periodic(pollEvery, (_) => tick());
      }
      unawaited(tick());
    }, fireImmediately: true);
    final discovery = ref.read(campaignDiscoveryProvider);
    ref.onDispose(() {
      _timer?.cancel();
      for (final s in _servers.values) {
        unawaited(s.stop());
      }
      _servers.clear();
      unawaited(discovery.stopAnnounce());
    });
    return const {};
  }

  SharedCampaignRepository get _shared => ref.read(sharedCampaignRepositoryProvider);
  CampaignRepository get _campaigns => ref.read(campaignRepositoryProvider);

  Future<({String deviceId, String playerName})> _identity() async {
    final settings = ref.read(settingsProvider.notifier);
    final id = await settings.deviceId();
    return (deviceId: id, playerName: ref.read(settingsProvider).value?.playerName ?? '');
  }

  void _setStatus(String campaignId, ShareStatus status) => state = {...state, campaignId: status};

  /// Un passage : serveurs de l'organisateur à jour, campagnes des joueurs
  /// relues. Appelé par la minuterie, et directement dans les tests.
  Future<void> tick() async {
    if (_ticking) return;
    _ticking = true;
    try {
      final list = await _campaigns.watchAll().first;
      final hosted = {
        for (final c in list)
          if (c.campaign.sharedRole == SharedRole.host) c.campaign.id: c.campaign,
      };
      for (final id in _servers.keys.toList()) {
        if (!hosted.containsKey(id)) await _stopServer(id);
      }
      for (final c in hosted.values) {
        if (!_servers.containsKey(c.id)) await _startServer(c);
      }
      for (final c in list.map((c) => c.campaign).where((c) => c.sharedRole == SharedRole.member)) {
        await refresh(c.id);
      }
    } finally {
      _ticking = false;
    }
  }

  Future<void> _startServer(Campaign campaign) async {
    final bind = ref.read(shareServerBindProvider);
    try {
      final server = await CampaignServer.start(
        AppHostHandler(ref, campaign.id, this),
        code: campaign.shareCode ?? '',
        address: bind.address,
        port: bind.port,
      );
      _servers[campaign.id] = server;
      final addresses = [for (final a in await CampaignServer.localAddresses()) '$a:${server.port}'];
      _setStatus(campaign.id, ShareStatus(addresses: addresses, lastSync: DateTime.now()));
      try {
        await ref
            .read(campaignDiscoveryProvider)
            .announce(name: campaign.name, campaignId: campaign.id, port: server.port);
      } on Object {
        // Annonce impossible (réseau sans mDNS) : l'adresse se saisit à la main.
      }
    } on Object catch (e) {
      _setStatus(campaign.id, ShareStatus(error: '$e'));
    }
  }

  Future<void> _stopServer(String campaignId) async {
    await _servers.remove(campaignId)?.stop();
    await ref.read(campaignDiscoveryProvider).stopAnnounce();
    state = {...state}..remove(campaignId);
  }

  /// Port d'écoute de l'organisateur pour [campaignId] (tests, affichage).
  int? hostPort(String campaignId) => _servers[campaignId]?.port;

  // --- Organisateur ---------------------------------------------------------

  /// Ouvre la campagne au partage : code tiré, serveur démarré.
  Future<void> openSharing(String campaignId) async {
    await _identity();
    await _shared.setShared(campaignId, SharedRole.host, shareCode: newShareCode());
    await tick();
  }

  /// Arrête le partage : la campagne redevient locale, bandes reçues gardées
  /// en lecture seule.
  Future<void> stopSharing(String campaignId) async {
    await _shared.setShared(campaignId, null);
    await _stopServer(campaignId);
  }

  // --- Joueur -------------------------------------------------------------

  CampaignClient _client(Campaign c) => ref.read(campaignClientFactoryProvider)(c.hostAddress ?? '', c.shareCode ?? '');

  /// Rejoint la campagne servie à [address] avec [code], en y inscrivant la
  /// bande [warbandId]. Renvoie l'id de la campagne. Lève
  /// [CampaignNetError] (message en français).
  Future<String> join({required String address, required String code, required String warbandId}) async {
    final me = await _identity();
    final local = await ref.read(warbandRepositoryProvider).load(warbandId);
    final client = ref.read(campaignClientFactoryProvider)(address, code.trim());
    try {
      final bundle = await client.fetch();
      if (bundle == null) throw const CampaignNetError(Strings.notConnected);
      if (local == null) throw const CampaignNetError(Strings.warbandOwnedElsewhere);
      if (local.campaignId != null && local.campaignId != bundle.campaign.id) {
        throw const CampaignNetError(Strings.warbandInOtherCampaign);
      }
      final hostAddress = client.base.authority;
      await _shared.apply(bundle, deviceId: me.deviceId, hostAddress: hostAddress, shareCode: code.trim());
      final reply = await client.sendWarband(
        WarbandUpload(warband: _toShared(local.id, local.createdAt, local.state, me)),
      );
      if (!reply.ok) throw CampaignNetError(reply.errors.join('\n'));
      await _applyReply(bundle.campaign.id, reply.bundle, me.deviceId);
      return bundle.campaign.id;
    } finally {
      client.close();
    }
  }

  SharedWarband _toShared(
    String id,
    DateTime createdAt,
    WarbandState state,
    ({String deviceId, String playerName}) me,
  ) => SharedWarband(id: id, owner: me.playerName, ownerDevice: me.deviceId, createdAt: createdAt, state: state);

  /// Relit la campagne chez l'organisateur (joueur).
  Future<void> refresh(String campaignId) async {
    final data = await _campaigns.load(campaignId);
    if (data == null || data.campaign.sharedRole != SharedRole.member) return;
    final me = await _identity();
    final client = _client(data.campaign);
    try {
      final bundle = await client.fetch(since: data.campaign.syncVersion);
      if (bundle != null) await _applyReply(campaignId, bundle, me.deviceId);
      _setStatus(campaignId, ShareStatus(lastSync: DateTime.now()));
    } on CampaignNetError catch (e) {
      _setStatus(campaignId, ShareStatus(error: e.message, lastSync: state[campaignId]?.lastSync));
    } finally {
      client.close();
    }
  }

  /// Fusionne un paquet, puis commence la campagne de ses propres bandes
  /// engagées dans une partie en cours (comme `CampaignActions.recordGame`
  /// chez l'organisateur, V2-3).
  Future<void> _applyReply(String campaignId, SyncBundle? bundle, String deviceId) async {
    if (bundle == null) return;
    await _shared.apply(bundle, deviceId: deviceId);
    final data = await _campaigns.load(campaignId);
    final open = data == null ? null : ref.read(campaignEngineProvider).openGame(data.games);
    if (data == null || open == null) return;
    final warbands = ref.read(warbandRepositoryProvider);
    for (final w in data.warbands.where((w) => !w.isRemote && open.warbandIds.contains(w.id))) {
      if (w.state.started) continue;
      final result = ref
          .read(creationEngineProvider)
          .apply(w.state, const StartWarband(), date: open.date, gameId: open.id);
      if (result case Accepted(state: final next)) {
        await warbands.save(w.id, next);
        ref.invalidate(warbandEditorProvider(w.id));
      }
    }
  }

  /// Déclare une partie chez l'organisateur (joueur). Renvoie les refus, ou
  /// l'id de la partie créée.
  Future<({String? gameId, List<String> errors})> declareGame(
    String campaignId, {
    required DateTime date,
    required List<String> warbandIds,
    String? winnerId,
  }) async {
    final data = (await _campaigns.load(campaignId))!;
    final me = await _identity();
    final client = _client(data.campaign);
    try {
      final reply = await client.declareGame(
        GameDeclaration(deviceId: me.deviceId, date: date, warbandIds: warbandIds, winnerId: winnerId),
      );
      if (!reply.ok) return (gameId: null, errors: reply.errors);
      await _applyReply(campaignId, reply.bundle, me.deviceId);
      final open = ref.read(campaignEngineProvider).openGame(reply.bundle?.games ?? const []);
      return (gameId: open?.id, errors: const <String>[]);
    } on CampaignNetError catch (e) {
      return (gameId: null, errors: [e.message]);
    } finally {
      client.close();
    }
  }

  /// Fin de l'après-partie d'une de ses bandes ([gameId]) dans une campagne
  /// partagée : le joueur l'envoie à l'organisateur ; l'organisateur la note
  /// rendue. Clôture d'office quand tout est rendu. Renvoie un message
  /// d'erreur, ou `null`. Sans effet hors campagne partagée.
  Future<String?> report(String warbandId, CampaignGame game) async {
    final data = await _campaigns.load(game.campaignId);
    if (data == null || !data.campaign.isShared) return null;
    if (data.campaign.sharedRole == SharedRole.host) {
      await _shared.markReported(game.id, warbandId, DateTime.now());
      await autoClose(game.campaignId, game.id);
      return null;
    }
    return sendWarband(game.campaignId, warbandId, gameId: game.id);
  }

  /// Envoie une de ses bandes à l'organisateur (joueur), pour l'inscrire ou à
  /// la fin de l'après-partie de [gameId]. Renvoie un message d'erreur, ou
  /// `null`.
  Future<String?> sendWarband(String campaignId, String warbandId, {String? gameId}) async {
    final data = (await _campaigns.load(campaignId))!;
    final local = await ref.read(warbandRepositoryProvider).load(warbandId);
    if (local == null || local.isRemote) return Strings.warbandOwnedElsewhere;
    final me = await _identity();
    final client = _client(data.campaign);
    try {
      final reply = await client.sendWarband(
        WarbandUpload(warband: _toShared(local.id, local.createdAt, local.state, me), gameId: gameId),
      );
      if (!reply.ok) return reply.errors.join('\n');
      await _applyReply(campaignId, reply.bundle, me.deviceId);
      return null;
    } on CampaignNetError catch (e) {
      return e.message;
    } finally {
      client.close();
    }
  }

  /// Organisateur : clôture la partie si toutes les bandes engagées ont rendu
  /// leur après-partie. Renvoie `true` si elle est clôturée.
  Future<bool> autoClose(String campaignId, String gameId) async {
    final game = (await _campaigns.load(campaignId))?.games.where((g) => g.id == gameId).firstOrNull;
    if (game == null || !ref.read(campaignEngineProvider).readyToClose(game)) return false;
    return (await ref.read(campaignActionsProvider).closeGame(game)).isEmpty;
  }

  /// Quitte une campagne partagée (joueur) : sa copie est supprimée, ses
  /// propres bandes restent, hors campagne.
  Future<void> leave(String campaignId) => _campaigns.delete(campaignId);
}

/// Requêtes des joueurs, traitées chez l'organisateur avec les règles de ce
/// téléphone.
class AppHostHandler implements HostHandler {
  AppHostHandler(this.ref, this.campaignId, this.sync);
  final Ref ref;
  final String campaignId;
  final SharedSync sync;

  /// Contenu du dernier paquet servi : tout changement (une saisie de
  /// l'organisateur comprise) fait monter la version.
  String? _lastContent;

  SharedCampaignRepository get _shared => ref.read(sharedCampaignRepositoryProvider);

  @override
  Future<SyncBundle> bundle() async {
    final settings = ref.read(settingsProvider.notifier);
    final deviceId = await settings.deviceId();
    final name = ref.read(settingsProvider).value?.playerName ?? '';
    var b = (await _shared.bundle(campaignId, deviceId: deviceId, playerName: name))!;
    final content = jsonEncode(b.copyWith(version: 0).toJson());
    if (content != _lastContent) {
      b = b.copyWith(version: await _shared.bumpVersion(campaignId));
      _lastContent = content;
    }
    return b;
  }

  @override
  Future<List<String>> receiveWarband(WarbandUpload upload) async {
    final data = (await ref.read(campaignRepositoryProvider).load(campaignId))!;
    final known = data.enrolled.contains(upload.warband.id);
    if (!known && data.campaign.status == CampaignStatus.finished) return const [Strings.campaignFinishedShare];
    final now = DateTime.now();
    if (upload.gameId case final gameId?) {
      final game = data.games.where((g) => g.id == gameId).firstOrNull;
      if (game == null || game.isClosed || !game.warbandIds.contains(upload.warband.id)) {
        return const [Strings.warbandNotEngaged];
      }
      if (!await _shared.report(campaignId, gameId, upload.warband, now)) return const [Strings.warbandOwnedElsewhere];
      ref.invalidate(warbandEditorProvider(upload.warband.id));
      await sync.autoClose(campaignId, gameId);
      return const [];
    }
    if (!await _shared.receiveWarband(campaignId, upload.warband)) return const [Strings.warbandOwnedElsewhere];
    ref.invalidate(warbandEditorProvider(upload.warband.id));
    return const [];
  }

  @override
  Future<List<String>> declareGame(GameDeclaration declaration) async {
    final data = (await ref.read(campaignRepositoryProvider).load(campaignId))!;
    final result = await ref
        .read(campaignActionsProvider)
        .recordGame(data, date: declaration.date, warbandIds: declaration.warbandIds, winnerId: declaration.winnerId);
    return [for (final v in result.violations) v.message];
  }
}
