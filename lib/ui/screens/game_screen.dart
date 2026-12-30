import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/campaign_repository.dart';
import '../../data/db/db_providers.dart';
import '../../domain/models/campaign/campaign.dart';
import '../../domain/models/warband/advance.dart';
import '../../l10n/strings.dart';
import '../state/campaigns.dart';
import '../state/shared.dart';
import '../state/warband_editor.dart';
import '../widgets/dialogs.dart';
import '../widgets/share_flow.dart';
import 'experience_screen.dart';
import 'post_battle_screen.dart';
import 'warband_screen.dart';

/// Enregistrer une partie (F15) : date, bandes engagées, vainqueur
/// facultatif. Renvoie l'id de la partie.
class NewGameScreen extends ConsumerStatefulWidget {
  const NewGameScreen({super.key, required this.campaignId});

  final String campaignId;

  @override
  ConsumerState<NewGameScreen> createState() => _NewGameScreenState();
}

class _NewGameScreenState extends ConsumerState<NewGameScreen> {
  DateTime _date = DateUtils.dateOnly(DateTime.now());

  /// Bandes engagées ; `null` tant que le joueur n'a rien changé (toutes).
  Set<String>? _engaged;
  String? _winner;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(campaignProvider(widget.campaignId)).value;
    if (data == null) return Scaffold(appBar: AppBar());
    final engine = ref.watch(campaignEngineProvider);
    final engaged = _engaged ?? data.enrolled;
    final winner = engaged.contains(_winner) ? _winner : null;

    return Scaffold(
      appBar: AppBar(title: Text('${Strings.newGame} : ${Strings.gameNumber(engine.nextGameNumber(data.games))}')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          ListTile(
            leading: const Icon(Icons.event),
            title: const Text(Strings.gameDate),
            subtitle: Text(Strings.date(_date)),
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (picked != null) setState(() => _date = picked);
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(Strings.engagedWarbands, style: Theme.of(context).textTheme.titleMedium),
          ),
          for (final w in data.warbands)
            CheckboxListTile(
              value: engaged.contains(w.id),
              title: Text(w.state.name),
              onChanged: (on) => setState(() {
                final next = {...engaged};
                if (on!) {
                  next.add(w.id);
                } else {
                  next.remove(w.id);
                }
                _engaged = next;
              }),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: DropdownButtonFormField<String?>(
              initialValue: winner,
              isExpanded: true,
              decoration: const InputDecoration(labelText: Strings.winner),
              items: [
                const DropdownMenuItem(child: Text(Strings.noWinner)),
                for (final w in data.warbands.where((w) => engaged.contains(w.id)))
                  DropdownMenuItem(value: w.id, child: Text(w.state.name)),
              ],
              onChanged: (id) => setState(() => _winner = id),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: FilledButton.icon(
              icon: const Icon(Icons.check),
              label: const Text(Strings.save),
              onPressed: _saving
                  ? null
                  : () async {
                      setState(() => _saving = true);
                      final ids = [
                        for (final w in data.warbands)
                          if (engaged.contains(w.id)) w.id,
                      ];
                      if (data.campaign.sharedRole == SharedRole.member) {
                        // Lot D : la partie est déclarée chez l'organisateur.
                        final r = await ref
                            .read(sharedSyncProvider.notifier)
                            .declareGame(data.campaign.id, date: _date, warbandIds: ids, winnerId: winner);
                        if (!context.mounted) return;
                        if (r.errors.isNotEmpty) {
                          setState(() => _saving = false);
                          await showMessage(context, title: Strings.newGame, message: r.errors.join('\n'));
                          return;
                        }
                        Navigator.pop(context, r.gameId);
                        return;
                      }
                      final result = await ref
                          .read(campaignActionsProvider)
                          .recordGame(
                            data,
                            date: _date,
                            warbandIds: [
                              for (final w in data.warbands)
                                if (engaged.contains(w.id)) w.id,
                            ],
                            winnerId: winner,
                          );
                      if (!context.mounted) return;
                      if (result.violations.isNotEmpty) {
                        setState(() => _saving = false);
                        showRuleErrors(context, result.violations);
                        return;
                      }
                      Navigator.pop(context, result.gameId);
                    },
            ),
          ),
        ],
      ),
    );
  }
}

/// Une partie (F15) : bandes engagées, saisie de leur expérience, vainqueur,
/// puis clôture avec instantané de chaque bande (F16).
class GameScreen extends ConsumerWidget {
  const GameScreen({super.key, required this.campaignId, required this.gameId});

  final String campaignId;
  final String gameId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(campaignProvider(campaignId)).value;
    final game = data?.games.where((g) => g.id == gameId).firstOrNull;
    if (data == null || game == null) return Scaffold(appBar: AppBar());
    final theme = Theme.of(context);
    final member = data.campaign.sharedRole == SharedRole.member;

    return Scaffold(
      appBar: AppBar(title: Text(Strings.gameNumber(game.number))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          ListTile(
            leading: Icon(game.isClosed ? Icons.flag_outlined : Icons.flag),
            title: Text(Strings.date(game.date)),
            subtitle: Text(game.isClosed ? Strings.closed : Strings.inProgress),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButtonFormField<String?>(
              key: ValueKey(game.winnerId),
              initialValue: game.winnerId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: Strings.winner),
              items: [
                const DropdownMenuItem(child: Text(Strings.noWinner)),
                for (final id in game.warbandIds) DropdownMenuItem(value: id, child: Text(data.names[id] ?? id)),
              ],
              // Lot D : chez un joueur, le vainqueur est celui de l'organisateur.
              onChanged: member
                  ? null
                  : (id) async {
                      final violations = await ref.read(campaignActionsProvider).setWinner(game, id);
                      if (violations.isNotEmpty && context.mounted) showRuleErrors(context, violations);
                    },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
            child: Text(Strings.engagedWarbands, style: theme.textTheme.titleMedium),
          ),
          for (final id in game.warbandIds) _EngagedWarband(data: data, game: game, warbandId: id),
          if (!game.isClosed && member) const Padding(padding: EdgeInsets.all(16), child: Text(Strings.hostCloses)),
          if (!game.isClosed && !member)
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                icon: const Icon(Icons.lock_clock),
                label: const Text(Strings.closeGame),
                onPressed: () => _close(context, ref, game),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _close(BuildContext context, WidgetRef ref, CampaignGame game) async {
    // Retours de test : l'après-partie de chaque bande engagée s'enchaîne
    // avant la clôture, page par page, pour que l'instantané en tienne
    // compte. Quitter l'assistant sans « Terminer » annule la clôture.
    final data = ref.read(campaignProvider(campaignId)).value;
    final shared = data?.campaign.isShared ?? false;
    bool remote(String id) => data?.warbands.where((w) => w.id == id).firstOrNull?.isRemote ?? false;
    // Lot D : l'organisateur ne fait l'après-partie que de ses bandes, et pas
    // deux fois.
    for (final id in game.warbandIds.where((id) => !remote(id) && !(shared && game.reported.contains(id)))) {
      await ref.read(warbandEditorProvider(id).future);
      if (!context.mounted) return;
      final done = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => PostBattleScreen(warbandId: id, closing: true)),
      );
      if (done != true || !context.mounted) return;
    }
    var current = game;
    if (shared) {
      // La dernière après-partie a pu clôturer la partie d'office.
      final fresh = await ref.read(campaignRepositoryProvider).load(campaignId);
      current = fresh?.games.where((g) => g.id == game.id).firstOrNull ?? game;
      if (!context.mounted) return;
      if (current.isClosed) {
        showSnack(context, Strings.autoClosed(game.number));
        return;
      }
    }
    final awaiting = shared ? ref.read(campaignEngineProvider).awaitingReport(current) : const <String>[];
    final ok = await confirmAction(
      context,
      title: Strings.closeGame,
      message: awaiting.isEmpty
          ? Strings.closeGameConfirm(game.number)
          : Strings.forceClose([for (final id in awaiting) data?.names[id] ?? id]),
      confirmLabel: Strings.closeGame,
    );
    if (!ok || !context.mounted) return;
    final violations = await ref.read(campaignActionsProvider).closeGame(current);
    if (!context.mounted) return;
    if (violations.isNotEmpty) {
      showRuleErrors(context, violations);
    } else {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(Strings.gameClosed(game.number))));
    }
  }
}

class _EngagedWarband extends ConsumerWidget {
  const _EngagedWarband({required this.data, required this.game, required this.warbandId});

  final CampaignData data;
  final CampaignGame game;
  final String warbandId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = data.names[warbandId] ?? warbandId;
    final winner = game.winnerId == warbandId ? ' · ${Strings.winnerMark}' : '';
    if (game.isClosed) {
      // Partie clôturée : la bande telle qu'elle était après la partie.
      final snapshot = data.snapshot(warbandId, game.number);
      return ListTile(
        title: Text('$name$winner'),
        subtitle: snapshot == null ? null : Text('${Strings.rating} ${snapshot.rating}'),
        trailing: const Icon(Icons.lock_clock),
        onTap: snapshot == null
            ? null
            : () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => WarbandScreen(warbandId: warbandId, snapshot: snapshot),
                ),
              ),
      );
    }
    final stored = data.warbands.where((w) => w.id == warbandId).firstOrNull;
    final shared = data.campaign.isShared;
    final reported = game.reported.contains(warbandId);
    final reportLine = reported ? Strings.reportDone : Strings.reportAwaited;
    if (stored != null && stored.isRemote) {
      // Lot D : bande d'un autre joueur, en lecture seule.
      return ListTile(
        title: Text('$name$winner'),
        subtitle: Text('${Strings.ownedBy(stored.owner ?? '')}\n$reportLine'),
        isThreeLine: true,
        trailing: Icon(reported ? Icons.check_circle_outline : Icons.hourglass_empty),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => WarbandScreen(warbandId: warbandId, remote: stored),
          ),
        ),
      );
    }
    final state = stored?.state;
    final entered =
        state?.allWarriors.any((w) => w.advances.any((a) => a is ExperienceGain && a.gameId == game.id)) ?? false;
    // Sorts de départ à tirer avant la première partie (V2-1) : rappel ;
    // la saisie se fait depuis la feuille de bande.
    final progression = ref.watch(progressionEngineProvider);
    final spellsToChoose = state == null
        ? 0
        : state.activeHeroes.fold(0, (sum, w) => sum + progression.missingStartingSpells(state, w));
    final tile = ListTile(
      title: Text('$name$winner'),
      subtitle: Text(
        [
          entered ? Strings.xpEntered : Strings.xpNotEntered,
          if (spellsToChoose > 0) Strings.startingSpellsPending,
          if (shared) reportLine,
        ].join('\n'),
      ),
      onTap: () =>
          Navigator.push(context, MaterialPageRoute<void>(builder: (_) => WarbandScreen(warbandId: warbandId))),
      trailing: TextButton(
        onPressed: () async {
          // Le contrôleur d'édition doit être chargé avant la saisie.
          await ref.read(warbandEditorProvider(warbandId).future);
          if (!context.mounted) return;
          await Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => ExperienceScreen(warbandId: warbandId)),
          );
        },
        child: const Text(Strings.recordGameXp),
      ),
    );
    // Après la partie (V2-4) : blessures, exploration, vente, succession.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tile,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: OutlinedButton.icon(
            icon: const Icon(Icons.healing_outlined),
            label: const Text(Strings.openPostBattle),
            onPressed: () async {
              await ref.read(warbandEditorProvider(warbandId).future);
              if (!context.mounted) return;
              await Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => PostBattleScreen(warbandId: warbandId)),
              );
            },
          ),
        ),
        // Lot D : renvoyer sa bande si l'envoi de fin d'après-partie a échoué.
        if (data.campaign.sharedRole == SharedRole.member && !reported)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextButton.icon(
              icon: const Icon(Icons.send_outlined),
              label: const Text(Strings.sendWarband),
              onPressed: () async {
                final error = await ref.read(sharedSyncProvider.notifier).report(warbandId, game);
                if (context.mounted) showSnack(context, error ?? Strings.warbandSent);
              },
            ),
          ),
      ],
    );
  }
}
