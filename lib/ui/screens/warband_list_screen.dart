import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/db_providers.dart';
import '../../data/db/warband_repository.dart';
import '../../data/rules/rules_providers.dart';
import '../../l10n/strings.dart';
import '../state/warband_editor.dart';
import '../widgets/backup_flow.dart';
import '../widgets/dialogs.dart';
import '../state/campaigns.dart';
import 'about_screen.dart';
import 'create_warband_screen.dart';
import 'warband_screen.dart';

/// Accueil : liste de mes bandes (F01).
class WarbandListScreen extends ConsumerWidget {
  const WarbandListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final warbands = ref.watch(warbandListProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text(Strings.myWarbands),
        actions: [
          IconButton(
            tooltip: Strings.importFile,
            icon: const Icon(Icons.file_open_outlined),
            onPressed: () => importBackup(context, ref),
          ),
          IconButton(
            tooltip: Strings.about,
            icon: const Icon(Icons.info_outline),
            onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const AboutScreen())),
          ),
        ],
      ),
      body: warbands.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('$error')),
        data: (list) => list.isEmpty
            ? const Center(child: Text(Strings.noWarband, textAlign: TextAlign.center))
            : ListView(
                padding: const EdgeInsets.only(bottom: 88),
                children: [for (final w in list) _WarbandCard(warband: w)],
              ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'newWarband',
        icon: const Icon(Icons.add),
        label: const Text(Strings.newWarband),
        onPressed: () async {
          final id = await Navigator.push<String>(
            context,
            MaterialPageRoute(builder: (_) => const CreateWarbandScreen()),
          );
          if (id != null && context.mounted) {
            await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => WarbandScreen(warbandId: id)));
          }
        },
      ),
    );
  }
}

class _WarbandCard extends ConsumerWidget {
  const _WarbandCard({required this.warband});

  final StoredWarband warband;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final engine = ref.watch(creationEngineProvider);
    final catalog = ref.watch(rulesCatalogProvider).requireValue;
    final state = warband.state;
    final typeName = catalog.warband(state.typeId)?.name ?? state.typeId;
    final valid = engine.validate(state).isEmpty;
    final campaigns = ref.watch(campaignListProvider).value ?? const [];
    final campaign = campaigns.where((c) => c.campaign.id == warband.campaignId).firstOrNull?.campaign;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Icon(
          valid ? Icons.shield_outlined : Icons.warning_amber,
          color: valid ? null : Theme.of(context).colorScheme.error,
        ),
        title: Text(state.name),
        subtitle: Text(
          '$typeName\n${campaign == null ? Strings.noCampaign : '${Strings.campaign} : ${campaign.name}'}',
        ),
        isThreeLine: true,
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('${Strings.rating} ${engine.rating(state)}'),
            Text('${Strings.treasury} ${Strings.co(engine.treasury(state))}'),
          ],
        ),
        onTap: () =>
            Navigator.push(context, MaterialPageRoute<void>(builder: (_) => WarbandScreen(warbandId: warband.id))),
        onLongPress: () async {
          final ok = await confirmAction(
            context,
            title: Strings.deleteWarband,
            message: Strings.deleteWarbandConfirm(state.name),
            confirmLabel: Strings.deleteWarband,
          );
          if (ok) await ref.read(warbandRepositoryProvider).delete(warband.id);
        },
      ),
    );
  }
}
