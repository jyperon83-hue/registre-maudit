import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/strings.dart';
import '../state/campaigns.dart';
import '../state/shared.dart';
import '../widgets/backup_flow.dart';
import 'campaign_screen.dart';
import 'create_campaign_screen.dart';
import 'join_campaign_screen.dart';

/// Mes campagnes (F14).
class CampaignListScreen extends ConsumerWidget {
  const CampaignListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final campaigns = ref.watch(campaignListProvider);
    // Lot D : serveurs de l'organisateur et relecture des campagnes partagées,
    // actifs tant que l'application est ouverte.
    ref.watch(sharedSyncProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text(Strings.campaigns),
        actions: [
          IconButton(
            tooltip: Strings.joinCampaign,
            icon: const Icon(Icons.wifi_tethering),
            onPressed: () async {
              final id = await Navigator.push<String>(
                context,
                MaterialPageRoute(builder: (_) => const JoinCampaignScreen()),
              );
              if (id != null && context.mounted) {
                await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => CampaignScreen(campaignId: id)));
              }
            },
          ),
          IconButton(
            tooltip: Strings.importFile,
            icon: const Icon(Icons.file_open_outlined),
            onPressed: () => importBackup(context, ref),
          ),
        ],
      ),
      body: campaigns.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('$error')),
        data: (list) => list.isEmpty
            ? const Center(child: Text(Strings.noCampaigns, textAlign: TextAlign.center))
            : ListView(
                padding: const EdgeInsets.only(bottom: 88),
                children: [
                  for (final c in list)
                    Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: ListTile(
                        leading: Icon(c.campaign.isShared ? Icons.wifi_tethering : Icons.map_outlined),
                        title: Text(c.campaign.name),
                        subtitle: Text(
                          '${c.campaign.status.label} · ${Strings.date(c.campaign.startDate)}\n'
                          '${Strings.campaignSummary(c.warbands, c.games)}',
                        ),
                        isThreeLine: true,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(builder: (_) => CampaignScreen(campaignId: c.campaign.id)),
                        ),
                      ),
                    ),
                ],
              ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'newCampaign',
        icon: const Icon(Icons.add),
        label: const Text(Strings.newCampaign),
        onPressed: () async {
          final id = await Navigator.push<String>(
            context,
            MaterialPageRoute(builder: (_) => const CreateCampaignScreen()),
          );
          if (id != null && context.mounted) {
            await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => CampaignScreen(campaignId: id)));
          }
        },
      ),
    );
  }
}
