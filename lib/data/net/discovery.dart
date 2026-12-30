// Découverte des campagnes partagées sur le réseau local (lot D, SPEC §6.4) :
// l'organisateur annonce sa campagne (mDNS / Bonjour, paquet `bonsoir`), les
// joueurs la voient apparaître. Le code reste demandé pour la rejoindre. Si le
// réseau bloque l'annonce (partage de connexion, Wi-Fi d'invités), l'adresse
// se saisit à la main.

import 'dart:async';

import 'package:bonsoir/bonsoir.dart';

import 'protocol.dart';

/// Campagne trouvée sur le réseau.
class FoundCampaign {
  const FoundCampaign({required this.name, required this.campaignId, required this.address});

  final String name;
  final String campaignId;

  /// `hôte:port`, à passer à `CampaignClient`.
  final String address;
}

/// Annonce et recherche ; remplacées par un faux dans les tests.
abstract class CampaignDiscovery {
  /// Annonce la campagne [campaignId] ([name]) servie sur [port].
  Future<void> announce({required String name, required String campaignId, required int port});

  Future<void> stopAnnounce();

  /// Campagnes visibles, mises à jour au fil des annonces. S'arrête à
  /// l'annulation de l'abonnement.
  Stream<List<FoundCampaign>> browse();
}

class BonsoirCampaignDiscovery implements CampaignDiscovery {
  BonsoirBroadcast? _broadcast;

  @override
  Future<void> announce({required String name, required String campaignId, required int port}) async {
    await stopAnnounce();
    final broadcast = BonsoirBroadcast(
      service: BonsoirService(name: name, type: serviceType, port: port, attributes: {'campagne': campaignId}),
    );
    await broadcast.initialize();
    await broadcast.start();
    _broadcast = broadcast;
  }

  @override
  Future<void> stopAnnounce() async {
    await _broadcast?.stop();
    _broadcast = null;
  }

  @override
  Stream<List<FoundCampaign>> browse() {
    late final StreamController<List<FoundCampaign>> controller;
    final found = <String, FoundCampaign>{};
    BonsoirDiscovery? discovery;
    StreamSubscription<BonsoirDiscoveryEvent>? sub;

    Future<void> start() async {
      final d = BonsoirDiscovery(type: serviceType);
      discovery = d;
      await d.initialize();
      sub = d.eventStream?.listen((event) {
        switch (event) {
          case BonsoirDiscoveryServiceFoundEvent(:final service):
            service.resolve(d.serviceResolver);
          case BonsoirDiscoveryServiceResolvedEvent(:final service):
          case BonsoirDiscoveryServiceUpdatedEvent(:final service):
            final host = service.hostAddresses.where((a) => !a.contains(':')).firstOrNull ?? service.hostname;
            final id = service.attributes['campagne'];
            if (host == null || id == null) return;
            found[service.name] = FoundCampaign(name: service.name, campaignId: id, address: '$host:${service.port}');
            controller.add(found.values.toList());
          case BonsoirDiscoveryServiceLostEvent(:final service):
            if (found.remove(service.name) != null) controller.add(found.values.toList());
          default:
        }
      });
      await d.start();
    }

    controller = StreamController(
      onListen: () => start().catchError((Object e) => controller.addError(e)),
      onCancel: () async {
        await sub?.cancel();
        await discovery?.stop();
      },
    );
    return controller.stream;
  }
}
