import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/strings.dart';
import '../state/campaigns.dart';
import 'warband_screen.dart';

/// État d'une bande dans le temps (F16) : ses instantanés, de la création à
/// la dernière partie, chacun consultable en lecture seule.
class WarbandHistoryScreen extends ConsumerWidget {
  const WarbandHistoryScreen({super.key, required this.warbandId});

  final String warbandId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshots = ref.watch(warbandSnapshotsProvider(warbandId));
    final campaigns = {for (final c in ref.watch(campaignListProvider).value ?? const []) c.campaign.id: c.campaign};
    return Scaffold(
      appBar: AppBar(title: const Text(Strings.warbandHistory)),
      body: snapshots.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('$error')),
        data: (list) => list.isEmpty
            ? const Padding(padding: EdgeInsets.all(24), child: Text(Strings.noSnapshot))
            : ListView(
                children: [
                  for (final (i, s) in list.indexed) ...[
                    if (i == 0 || list[i - 1].campaignId != s.campaignId)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                        child: Text(
                          campaigns[s.campaignId]?.name ?? Strings.campaign,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ListTile(
                      leading: const Icon(Icons.lock_clock),
                      title: Text(Strings.snapshotTitle(s.gameNumber)),
                      subtitle: Text('${Strings.date(s.date)} · ${Strings.rating} ${s.rating}'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => WarbandScreen(warbandId: warbandId, snapshot: s),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
