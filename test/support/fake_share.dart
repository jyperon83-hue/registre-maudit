import 'package:mordheim_app/data/net/discovery.dart';
import 'package:mordheim_app/ui/state/shared.dart';

/// Campagne partagée sans réseau dans les tests d'interface : ni serveur, ni
/// relecture, ni minuterie.
class IdleSharedSync extends SharedSync {
  @override
  Map<String, ShareStatus> build() => const {};

  @override
  Future<void> tick() async {}

  @override
  Future<void> refresh(String campaignId) async {}
}

/// Découverte qui trouve toujours les mêmes campagnes.
class FixedDiscovery implements CampaignDiscovery {
  FixedDiscovery([this.found = const []]);
  final List<FoundCampaign> found;

  @override
  Future<void> announce({required String name, required String campaignId, required int port}) async {}

  @override
  Future<void> stopAnnounce() async {}

  @override
  Stream<List<FoundCampaign>> browse() => Stream.value(found);
}
