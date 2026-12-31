import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/db_providers.dart';
import '../../data/rules/rules_providers.dart';
import '../../l10n/strings.dart';
import '../state/campaigns.dart';

/// Créer une campagne (F14) : nom, date de début, notes, bandes de départ.
/// Renvoie l'id de la campagne créée.
class CreateCampaignScreen extends ConsumerStatefulWidget {
  const CreateCampaignScreen({super.key});

  @override
  ConsumerState<CreateCampaignScreen> createState() => _CreateCampaignScreenState();
}

class _CreateCampaignScreenState extends ConsumerState<CreateCampaignScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _notes = TextEditingController();
  final _warbands = <String>{};
  DateTime _start = DateUtils.dateOnly(DateTime.now());
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final id = await ref
        .read(campaignActionsProvider)
        .create(name: _name.text.trim(), startDate: _start, notes: _notes.text.trim(), warbandIds: [..._warbands]);
    if (mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(rulesCatalogProvider).requireValue;
    // Une bande n'est inscrite qu'à une campagne à la fois.
    final free = (ref.watch(warbandListProvider).value ?? const []).where((w) => w.campaignId == null).toList();
    return Scaffold(
      appBar: AppBar(title: const Text(Strings.newCampaign)),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: Strings.campaignName),
              textCapitalization: TextCapitalization.sentences,
              // L'erreur disparaît dès que le nom est saisi.
              autovalidateMode: AutovalidateMode.onUserInteractionIfError,
              validator: (v) => (v ?? '').trim().isEmpty ? Strings.nameRequired : null,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: const Text(Strings.startDate),
              subtitle: Text(Strings.date(_start)),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _start,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (picked != null) setState(() => _start = picked);
              },
            ),
            TextFormField(
              controller: _notes,
              decoration: const InputDecoration(labelText: Strings.campaignNotes),
              textCapitalization: TextCapitalization.sentences,
              minLines: 2,
              maxLines: 5,
            ),
            const SizedBox(height: 16),
            Text(Strings.startingWarbands, style: Theme.of(context).textTheme.titleMedium),
            if (free.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text(Strings.noFreeWarband)),
            for (final w in free)
              CheckboxListTile(
                value: _warbands.contains(w.id),
                title: Text(w.state.name),
                subtitle: Text(catalog.warband(w.state.typeId)?.name ?? w.state.typeId),
                onChanged: (on) => setState(() => on! ? _warbands.add(w.id) : _warbands.remove(w.id)),
              ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _saving ? null : _create,
              icon: const Icon(Icons.check),
              label: const Text(Strings.create),
            ),
          ],
        ),
      ),
    );
  }
}
