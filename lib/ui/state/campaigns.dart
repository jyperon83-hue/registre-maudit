// Campagnes (lot L4, F14 à F17) : lecture et actions.
//
// Les actions contrôlent les règles de gestion avec `CampaignEngine`, puis
// écrivent en base dans une transaction. Les instantanés sont pris sur l'état
// enregistré des bandes ; ensuite l'historique d'annulation de ces bandes est
// vidé : « annuler la dernière opération » n'agit que sur l'état courant,
// avant l'enregistrement de l'instantané (SPEC §5.4).

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/campaign_repository.dart';
import '../../data/db/db_providers.dart';
import '../../data/ids.dart';
import '../../domain/engine/campaign_engine.dart';
import '../../domain/engine/creation_actions.dart';
import '../../domain/engine/creation_engine.dart';
import '../../domain/engine/rule_violation.dart';
import '../../domain/models/campaign/campaign.dart';
import 'warband_editor.dart';

final campaignEngineProvider = Provider<CampaignEngine>((ref) => const CampaignEngine());

/// Liste des campagnes.
final campaignListProvider = StreamProvider<List<CampaignSummary>>(
  (ref) => ref.watch(campaignRepositoryProvider).watchAll(),
);

/// Tableau d'une campagne (F17).
final campaignProvider = StreamProvider.family<CampaignData?, String>(
  (ref, id) => ref.watch(campaignRepositoryProvider).watch(id),
);

/// Toutes les parties, toutes campagnes confondues.
final allGamesProvider = StreamProvider<List<CampaignGame>>(
  (ref) => ref.watch(campaignRepositoryProvider).watchGames(),
);

/// Partie en cours où la bande est engagée : les saisies d'XP et de
/// progression y sont rattachées (F08, F13). `null` hors partie.
final openGameProvider = Provider.family<CampaignGame?, String>((ref, warbandId) {
  final games = ref.watch(allGamesProvider).value ?? const [];
  return ref.watch(campaignEngineProvider).openGameFor(warbandId, games);
});

final campaignActionsProvider = Provider<CampaignActions>(CampaignActions.new);

class CampaignActions {
  CampaignActions(this.ref);
  final Ref ref;

  CampaignRepository get _repo => ref.read(campaignRepositoryProvider);
  CampaignEngine get _engine => ref.read(campaignEngineProvider);

  /// Crée une campagne avec ses bandes de départ (F14). Renvoie son id.
  Future<String> create({
    required String name,
    required DateTime startDate,
    String notes = '',
    List<String> warbandIds = const [],
  }) async {
    final id = newId();
    await _repo.create(Campaign(id: id, name: name, startDate: startDate, notes: notes), warbandIds);
    return id;
  }

  Future<void> update(Campaign campaign) => _repo.update(campaign);

  Future<void> delete(String id) => _repo.delete(id);

  /// Inscrit une bande en cours de campagne (F14).
  Future<List<RuleViolation>> enroll(CampaignData data, String warbandId) async {
    final stored = await ref.read(warbandRepositoryProvider).load(warbandId);
    final violations = _engine.checkEnroll(data.campaign, stored?.campaignId);
    if (violations.isEmpty) await _repo.setCampaign(warbandId, data.campaign.id);
    return violations;
  }

  /// Retire une bande de la campagne (F14). Ses instantanés restent.
  Future<List<RuleViolation>> withdraw(CampaignData data, String warbandId) async {
    final violations = _engine.checkWithdraw(warbandId, data.games);
    if (violations.isEmpty) await _repo.setCampaign(warbandId, null);
    return violations;
  }

  /// Enregistre une partie (F15). Les bandes qui jouent leur première partie
  /// de la campagne reçoivent leur instantané « création » (F16) ; celles qui
  /// n'avaient jamais joué commencent leur campagne (journal d'or, V2-3). Renvoie
  /// l'id de la partie, ou les règles enfreintes.
  Future<({String? gameId, List<RuleViolation> violations})> recordGame(
    CampaignData data, {
    required DateTime date,
    required List<String> warbandIds,
    String? winnerId,
  }) async {
    final violations = _engine.checkNewGame(
      campaign: data.campaign,
      games: data.games,
      enrolled: data.enrolled,
      engaged: warbandIds,
      winnerId: winnerId,
    );
    if (violations.isNotEmpty) return (gameId: null, violations: violations);
    final game = CampaignGame(
      id: newId(),
      campaignId: data.campaign.id,
      number: _engine.nextGameNumber(data.games),
      date: date,
      warbandIds: warbandIds,
      winnerId: winnerId,
    );
    final ids = _engine.needCreationSnapshot(warbandIds, data.snapshots);
    final snapshots = [for (final id in ids) await _snapshot(id, data.campaign.id, date: date, gameNumber: 0)];
    await _repo.recordGame(game, snapshots);
    // Première partie d'une bande : sa campagne commence, le trésor restant
    // ouvre son journal d'or (V2-3). L'instantané « création » ci-dessus
    // garde l'état d'avant.
    final warbands = ref.read(warbandRepositoryProvider);
    final started = <String>[];
    for (final id in warbandIds) {
      final state = (await warbands.load(id))!.state;
      if (state.started) continue;
      final result = ref.read(creationEngineProvider).apply(state, const StartWarband(), date: date, gameId: game.id);
      if (result case Accepted(state: final next)) {
        await warbands.save(id, next);
        started.add(id);
      }
    }
    _resetUndo({...ids, ...started});
    // L'éditeur relit la bande commencée avant toute autre saisie, sinon il
    // réécrirait l'état d'avant le début de campagne.
    for (final id in started) {
      await ref.read(warbandEditorProvider(id).future);
    }
    return (gameId: game.id, violations: const <RuleViolation>[]);
  }

  Future<List<RuleViolation>> setWinner(CampaignGame game, String? winnerId) async {
    final violations = _engine.checkWinner(game, winnerId);
    if (violations.isEmpty) await _repo.setWinner(game.id, winnerId);
    return violations;
  }

  /// Clôture une partie : instantané de chaque bande engagée (F16).
  Future<List<RuleViolation>> closeGame(CampaignGame game) async {
    final violations = _engine.checkClose(game);
    if (violations.isNotEmpty) return violations;
    final now = DateTime.now();
    final snapshots = [
      for (final id in game.warbandIds)
        await _snapshot(id, game.campaignId, date: now, gameNumber: game.number, gameId: game.id),
    ];
    await _repo.closeGame(game.id, now, snapshots);
    _resetUndo(game.warbandIds);
    return const [];
  }

  Future<WarbandSnapshot> _snapshot(
    String warbandId,
    String campaignId, {
    required DateTime date,
    required int gameNumber,
    String? gameId,
  }) async {
    final state = (await ref.read(warbandRepositoryProvider).load(warbandId))!.state;
    return WarbandSnapshot(
      warbandId: warbandId,
      campaignId: campaignId,
      gameId: gameId,
      gameNumber: gameNumber,
      date: date,
      rating: ref.read(creationEngineProvider).rating(state),
      state: state,
    );
  }

  /// Vide l'historique d'annulation : l'état enregistré dans l'instantané ne
  /// peut plus être défait.
  void _resetUndo(Iterable<String> warbandIds) {
    for (final id in warbandIds) {
      ref.invalidate(warbandEditorProvider(id));
    }
  }
}

/// Instantanés d'une bande, toutes campagnes (F16), relus à chaque ouverture.
final warbandSnapshotsProvider = FutureProvider.autoDispose.family<List<WarbandSnapshot>, String>(
  (ref, warbandId) => ref.watch(campaignRepositoryProvider).snapshotsOf(warbandId),
);
