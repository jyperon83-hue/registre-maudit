import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/db_providers.dart';
import '../../data/ids.dart';
import '../../data/rules/rules_providers.dart';
import '../../domain/engine/creation_engine.dart';
import '../../domain/models/rules/warband_def.dart';
import '../../l10n/sort.dart';
import '../../l10n/strings.dart';
import '../../data/db/campaign_repository.dart';
import '../../domain/models/campaign/campaign.dart';
import '../state/campaigns.dart';
import '../state/warband_editor.dart';

/// Créer une bande (F02) : type, nom, budget de départ proposé selon la
/// bande, rattachement facultatif à une campagne en cours. Renvoie l'id de la
/// bande créée.
class CreateWarbandScreen extends ConsumerStatefulWidget {
  const CreateWarbandScreen({super.key});

  @override
  ConsumerState<CreateWarbandScreen> createState() => _CreateWarbandScreenState();
}

class _CreateWarbandScreenState extends ConsumerState<CreateWarbandScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _gold = TextEditingController();
  WarbandDef? _type;

  /// Grades décochés dans le filtre (SPEC §3 : « bandes autorisées »). Par
  /// défaut, tous les grades sont proposés.
  final Set<Grade> _hiddenGrades = {};
  String? _campaignId;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _gold.dispose();
    super.dispose();
  }

  void _selectType(WarbandDef type) {
    setState(() {
      _type = type;
      // Budget proposé selon la bande (ex. 600 co pour Marienburg).
      _gold.text = '${type.startingGold}';
    });
  }

  void _toggleGrade(Grade grade, bool shown) {
    setState(() {
      shown ? _hiddenGrades.remove(grade) : _hiddenGrades.add(grade);
      // Le type choisi n'est plus proposé : on l'oublie.
      if (_type != null && _hiddenGrades.contains(_type!.grade)) _type = null;
    });
  }

  Future<void> _create() async {
    if (_type == null || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final result = ref
        .read(creationEngineProvider)
        .createWarband(typeId: _type!.id, name: _name.text.trim(), startingGold: int.parse(_gold.text));
    if (result case Accepted(:final state)) {
      final id = newId();
      await ref.read(warbandRepositoryProvider).create(id, state, campaignId: _campaignId);
      if (mounted) Navigator.pop(context, id);
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(rulesCatalogProvider).requireValue;
    final campaigns = [
      for (final c in ref.watch(campaignListProvider).value ?? const <CampaignSummary>[])
        if (c.campaign.status == CampaignStatus.ongoing) c.campaign,
    ];
    final grades = {for (final w in catalog.warbands) w.grade}.toList()..sort((a, b) => a.index - b.index);
    // Retours de test : bandes par ordre alphabétique, tous grades mêlés.
    final shown = [
      for (final w in catalog.warbands)
        if (!_hiddenGrades.contains(w.grade)) w,
    ]..sort((a, b) => compareFr(a.name, b.name));
    return Scaffold(
      appBar: AppBar(title: const Text(Strings.newWarband)),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (grades.length > 1) ...[
              Text(Strings.allowedGrades, style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                children: [
                  for (final g in grades)
                    FilterChip(
                      label: Text(Strings.grade(g.label)),
                      selected: !_hiddenGrades.contains(g),
                      onSelected: (on) => _toggleGrade(g, on),
                    ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            DropdownButtonFormField<WarbandDef>(
              // La clé change avec le filtre pour vider le choix retiré.
              key: ValueKey(_hiddenGrades.join()),
              initialValue: _type,
              isExpanded: true,
              decoration: const InputDecoration(labelText: Strings.warbandType),
              items: [
                for (final w in shown)
                  DropdownMenuItem(value: w, child: Text('${w.name}  ·  ${Strings.grade(w.grade.label)}')),
              ],
              onChanged: (type) {
                if (type != null) _selectType(type);
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: Strings.warbandName),
              textCapitalization: TextCapitalization.sentences,
              // L'erreur disparaît dès que le nom est saisi.
              autovalidateMode: AutovalidateMode.onUserInteractionIfError,
              validator: (v) => (v ?? '').trim().isEmpty ? Strings.nameRequired : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _gold,
              enabled: _type != null,
              decoration: const InputDecoration(labelText: Strings.startingGold),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (v) => int.tryParse(v ?? '') == null ? Strings.goldInvalid : null,
            ),
            if (campaigns.isNotEmpty) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<String?>(
                initialValue: _campaignId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: Strings.optionalCampaign),
                items: [
                  const DropdownMenuItem(child: Text(Strings.noCampaign)),
                  for (final c in campaigns) DropdownMenuItem(value: c.id, child: Text(c.name)),
                ],
                onChanged: (id) => setState(() => _campaignId = id),
              ),
            ],
            if (_type != null) ...[
              const SizedBox(height: 16),
              Text(
                '${_type!.source} · ${_type!.minWarriors} à ${_type!.maxWarriors} figurines',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 32),
            FilledButton.icon(
              onPressed: _type == null || _saving ? null : _create,
              icon: const Icon(Icons.check),
              label: const Text(Strings.create),
            ),
          ],
        ),
      ),
    );
  }
}
