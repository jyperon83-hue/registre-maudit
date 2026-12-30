import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/campaign_repository.dart';
import '../../data/db/db_providers.dart';
import '../../data/rules/rules_providers.dart';
import '../../domain/engine/rule_violation.dart';
import '../../domain/models/campaign/campaign.dart';
import '../../l10n/strings.dart';
import '../state/campaigns.dart';
import '../state/export.dart';
import '../state/shared.dart';
import '../widgets/share_flow.dart';
import '../widgets/backup_flow.dart';
import '../state/warband_editor.dart';
import '../widgets/dialogs.dart';
import '../widgets/rating_chart.dart';
import 'game_screen.dart';
import 'warband_history_screen.dart';
import 'warband_screen.dart';

/// Tableau de campagne (F17) : bandes inscrites avec leur valeur, leurs XP et
/// leurs parties jouées, graphique de la valeur de bande, liste des parties
/// (F15). Inscription et retrait de bandes en cours de campagne (F14).
class CampaignScreen extends ConsumerWidget {
  const CampaignScreen({super.key, required this.campaignId});

  final String campaignId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(campaignProvider(campaignId));
    return data.when(
      loading: () => Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => Scaffold(
        appBar: AppBar(),
        body: Center(child: Text('$error')),
      ),
      // La campagne a pu être supprimée.
      data: (data) => data == null ? Scaffold(appBar: AppBar()) : _CampaignView(data: data),
    );
  }
}

class _CampaignView extends ConsumerWidget {
  const _CampaignView({required this.data});

  final CampaignData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final campaign = data.campaign;
    final engine = ref.watch(campaignEngineProvider);
    final creation = ref.watch(creationEngineProvider);
    final catalog = ref.watch(rulesCatalogProvider).requireValue;
    final theme = Theme.of(context);
    final open = engine.openGame(data.games);
    final series = engine.ratingSeries(data.snapshots);
    final finished = campaign.status == CampaignStatus.finished;
    final maxGame = data.games.isEmpty ? 0 : data.games.last.number;
    final member = campaign.sharedRole == SharedRole.member;
    final host = campaign.sharedRole == SharedRole.host;
    final share = ref.watch(sharedSyncProvider)[campaign.id];

    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(text, style: theme.textTheme.titleLarge),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(campaign.name),
        actions: [
          PopupMenuButton<String>(
            onSelected: (choice) => _menu(context, ref, choice),
            itemBuilder: (_) => [
              // Lot D : chez un joueur, la campagne est celle de l'organisateur.
              if (!member) const PopupMenuItem(value: 'edit', child: Text(Strings.editCampaign)),
              if (!campaign.isShared) const PopupMenuItem(value: 'share', child: Text(Strings.shareCampaign)),
              if (host) const PopupMenuItem(value: 'unshare', child: Text(Strings.stopSharing)),
              const PopupMenuItem(value: 'export', child: Text(Strings.exportCampaign)),
              if (!member)
                PopupMenuItem(value: 'status', child: Text(finished ? Strings.reopenCampaign : Strings.finishCampaign)),
              if (member)
                const PopupMenuItem(value: 'leave', child: Text(Strings.leaveSharedCampaign))
              else
                const PopupMenuItem(value: 'delete', child: Text(Strings.deleteCampaign)),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 88),
        children: [
          ListTile(
            title: Text('${campaign.status.label} · ${Strings.startDate} : ${Strings.date(campaign.startDate)}'),
            subtitle: campaign.notes.isEmpty ? null : Text(campaign.notes),
          ),
          if (campaign.isShared)
            Card(
              key: const Key('shareCard'),
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              color: theme.colorScheme.secondaryContainer,
              child: ListTile(
                leading: Icon(share?.error == null ? Icons.wifi_tethering : Icons.wifi_tethering_error),
                title: Text(host ? Strings.shareHosting : Strings.shareMember),
                subtitle: Text(
                  host
                      ? '${Strings.shareDetails(campaign.shareCode ?? '', share?.addresses.join(', ') ?? '…')}\n'
                            '${share?.error ?? Strings.sharedLocalNote}'
                      : share?.error ??
                            (share?.lastSync == null ? Strings.searchingCampaigns : Strings.lastSync(share!.lastSync!)),
                ),
                isThreeLine: host,
                trailing: member
                    ? IconButton(
                        tooltip: Strings.refresh,
                        icon: const Icon(Icons.refresh),
                        onPressed: () => ref.read(sharedSyncProvider.notifier).refresh(campaign.id),
                      )
                    : null,
              ),
            ),
          if (open != null)
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 12),
              color: theme.colorScheme.tertiaryContainer,
              child: ListTile(
                leading: const Icon(Icons.flag),
                title: Text('${Strings.gameNumber(open.number)} ${Strings.inProgress}'),
                subtitle: Text(open.warbandIds.map((id) => data.names[id] ?? id).join(', ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openGame(context, open),
              ),
            ),

          // Bandes inscrites (F14, F17).
          header(Strings.enrolledWarbands),
          if (data.warbands.isEmpty) const ListTile(title: Text(Strings.noEnrolled)),
          for (final w in data.warbands)
            ListTile(
              title: Text(w.state.name),
              subtitle: Text(
                '${w.isRemote ? '${Strings.ownedBy(w.owner ?? '')}\n' : ''}'
                '${catalog.warband(w.state.typeId)?.name ?? w.state.typeId}\n'
                '${Strings.rating} ${creation.rating(w.state)} · ${Strings.treasury} ${Strings.co(creation.treasury(w.state))} · '
                '${Strings.xp(w.state.totalXp)} · '
                '${Strings.gamesPlayed} ${engine.gamesPlayed(w.id, data.games)}',
              ),
              isThreeLine: true,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => WarbandScreen(warbandId: w.id, remote: w.isRemote ? w : null),
                ),
              ),
              trailing: PopupMenuButton<String>(
                onSelected: (choice) async {
                  if (choice == 'history') {
                    await Navigator.push(
                      context,
                      MaterialPageRoute<void>(builder: (_) => WarbandHistoryScreen(warbandId: w.id)),
                    );
                  } else if (await confirmAction(
                        context,
                        title: Strings.withdraw,
                        message: Strings.withdrawConfirm(w.state.name),
                        confirmLabel: Strings.withdraw,
                      ) &&
                      context.mounted) {
                    final violations = await ref.read(campaignActionsProvider).withdraw(data, w.id);
                    if (context.mounted) _report(context, violations);
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'history', child: Text(Strings.warbandHistory)),
                  // Lot D : seule la campagne de l'organisateur retire une
                  // bande, et jamais celle d'un autre joueur.
                  if (!member && !w.isRemote) const PopupMenuItem(value: 'withdraw', child: Text(Strings.withdraw)),
                ],
              ),
            ),
          if (!finished)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.group_add_outlined),
                label: const Text(Strings.enroll),
                onPressed: () => _enroll(context, ref),
              ),
            ),

          // Graphique de la valeur de bande (F17), et les mêmes valeurs en
          // tableau.
          header(Strings.ratingChart),
          if (series.isEmpty)
            const ListTile(title: Text(Strings.chartEmpty))
          else ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: RatingChart(series: series, names: data.names),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: DataTable(
                columnSpacing: 16,
                columns: [
                  const DataColumn(label: Text('')),
                  for (var g = 0; g <= maxGame; g++) DataColumn(numeric: true, label: Text(g == 0 ? 'C' : '$g')),
                ],
                rows: [
                  for (final id in series.keys)
                    DataRow(
                      cells: [
                        DataCell(Text(data.names[id] ?? id)),
                        for (var g = 0; g <= maxGame; g++) DataCell(Text('${data.snapshot(id, g)?.rating ?? '–'}')),
                      ],
                    ),
                ],
              ),
            ),
          ],

          // Parties (F15), la plus récente d'abord.
          header(Strings.games),
          if (data.games.isEmpty) const ListTile(title: Text(Strings.noGames)),
          for (final g in data.games.reversed)
            ListTile(
              leading: Icon(g.isClosed ? Icons.flag_outlined : Icons.flag),
              title: Text(
                '${Strings.gameNumber(g.number)} · ${Strings.date(g.date)}'
                '${g.isClosed ? '' : ' · ${Strings.inProgress}'}',
              ),
              subtitle: Text(
                [
                  g.warbandIds.map((id) => data.names[id] ?? id).join(', '),
                  if (g.winnerId case final w?) '${Strings.winner} : ${data.names[w] ?? w}',
                ].join('\n'),
              ),
              onTap: () => _openGame(context, g),
            ),
        ],
      ),
      floatingActionButton: finished || open != null || data.warbands.isEmpty
          ? null
          : FloatingActionButton.extended(
              heroTag: 'newGame',
              icon: const Icon(Icons.add),
              label: const Text(Strings.newGame),
              onPressed: () async {
                final gameId = await Navigator.push<String>(
                  context,
                  MaterialPageRoute(builder: (_) => NewGameScreen(campaignId: data.campaign.id)),
                );
                if (gameId != null && context.mounted) {
                  await Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => GameScreen(campaignId: data.campaign.id, gameId: gameId),
                    ),
                  );
                }
              },
            ),
    );
  }

  void _openGame(BuildContext context, CampaignGame game) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => GameScreen(campaignId: game.campaignId, gameId: game.id),
    ),
  );

  static void _report(BuildContext context, List<RuleViolation> violations) {
    if (violations.isNotEmpty) showRuleErrors(context, violations);
  }

  Future<void> _enroll(BuildContext context, WidgetRef ref) async {
    final catalog = ref.read(rulesCatalogProvider).requireValue;
    final free = (await ref.read(warbandListProvider.future)).where((w) => w.campaignId == null).toList();
    if (!context.mounted) return;
    final id = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text(Strings.enroll),
        children: [
          if (free.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text(Strings.noFreeWarband)),
          for (final w in free)
            ListTile(
              title: Text(w.state.name),
              subtitle: Text(catalog.warband(w.state.typeId)?.name ?? w.state.typeId),
              onTap: () => Navigator.pop(context, w.id),
            ),
        ],
      ),
    );
    if (id == null || !context.mounted) return;
    if (data.campaign.sharedRole == SharedRole.member) {
      // Lot D : la bande est inscrite chez l'organisateur.
      final error = await ref.read(sharedSyncProvider.notifier).sendWarband(data.campaign.id, id);
      if (context.mounted) showSnack(context, error ?? Strings.warbandSent);
      return;
    }
    final violations = await ref.read(campaignActionsProvider).enroll(data, id);
    if (context.mounted) _report(context, violations);
  }

  Future<void> _menu(BuildContext context, WidgetRef ref, String choice) async {
    final actions = ref.read(campaignActionsProvider);
    final campaign = data.campaign;
    switch (choice) {
      case 'edit':
        final name = await askText(context, title: Strings.campaignName, initial: campaign.name);
        if (name == null || name.isEmpty || !context.mounted) return;
        final notes = await askText(
          context,
          title: Strings.campaignNotes,
          initial: campaign.notes,
          label: Strings.campaignNotes,
        );
        await actions.update(campaign.copyWith(name: name, notes: notes ?? campaign.notes));
      case 'export':
        await runExport(context, () => ref.read(exportActionsProvider).exportCampaign(campaign.id));
      case 'status':
        await actions.update(
          campaign.copyWith(
            status: campaign.status == CampaignStatus.finished ? CampaignStatus.ongoing : CampaignStatus.finished,
          ),
        );
      case 'share':
        if (!await ensurePlayerName(context, ref)) return;
        await ref.read(sharedSyncProvider.notifier).openSharing(campaign.id);
      case 'unshare':
        if (!await confirmAction(
          context,
          title: Strings.stopSharing,
          message: Strings.stopSharingConfirm,
          confirmLabel: Strings.stopSharing,
        )) {
          return;
        }
        await ref.read(sharedSyncProvider.notifier).stopSharing(campaign.id);
      case 'leave':
        final ok = await confirmAction(
          context,
          title: Strings.leaveSharedCampaign,
          message: Strings.leaveSharedConfirm,
          confirmLabel: Strings.leaveSharedCampaign,
        );
        if (!ok || !context.mounted) return;
        Navigator.pop(context);
        await ref.read(sharedSyncProvider.notifier).leave(campaign.id);
      case 'delete':
        final ok = await confirmAction(
          context,
          title: Strings.deleteCampaign,
          message: Strings.deleteCampaignConfirm(campaign.name),
          confirmLabel: Strings.deleteCampaign,
        );
        if (!ok || !context.mounted) return;
        Navigator.pop(context);
        await actions.delete(campaign.id);
    }
  }
}
