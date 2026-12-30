// Engager un franc-tireur (lot B des retours de test) : liste des
// francs-tireurs de common/hired_swords.json, filtrée par grade et par les
// bandes qui peuvent les engager, avec leur fiche complète.
// Source des règles générales : Livre de règles, « Hired Swords ».

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/ids.dart';
import '../../data/rules/rules_providers.dart';
import '../../domain/engine/creation_actions.dart';
import '../../domain/engine/creation_engine.dart';
import '../../domain/models/rules/hired_sword.dart';
import '../../domain/models/rules/warband_def.dart';
import '../../domain/models/warband/warband_state.dart';
import '../../l10n/strings.dart';
import '../state/warband_editor.dart';
import '../widgets/hired_sword_details.dart';

/// Renvoie le libellé de l'opération effectuée (pour proposer « Annuler »).
class HireSwordScreen extends ConsumerStatefulWidget {
  const HireSwordScreen({super.key, required this.warbandId});

  final String warbandId;

  @override
  ConsumerState<HireSwordScreen> createState() => _HireSwordScreenState();
}

class _HireSwordScreenState extends ConsumerState<HireSwordScreen> {
  /// Grades masqués par le joueur (tous affichés par défaut).
  final Set<Grade> _hiddenGrades = {};
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(warbandEditorProvider(widget.warbandId)).requireValue;
    final engine = ref.watch(creationEngineProvider);
    final catalog = ref.watch(rulesCatalogProvider).requireValue;
    final def = catalog.warband(data.state.typeId)!;
    final theme = Theme.of(context);
    final all = catalog.hiredSwords.values.toList();
    final grades = {for (final h in all) h.grade}.toList()..sort((a, b) => a.index - b.index);
    final shown = [
      for (final h in all)
        if (!_hiddenGrades.contains(h.grade) && (_showAll || h.hiredBy.allows(def))) h,
    ]..sort((a, b) => a.name.compareTo(b.name));

    return Scaffold(
      appBar: AppBar(title: const Text(Strings.hireSword)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          ExpansionTile(
            title: const Text(Strings.hiredSwordRules),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final t in catalog.hiredSwordRules.text)
                Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text('• $t')),
              const SizedBox(height: 4),
              Text(catalog.hiredSwordRules.source, style: theme.textTheme.bodySmall),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(
              spacing: 8,
              children: [
                for (final g in grades)
                  FilterChip(
                    label: Text(Strings.grade(g.label)),
                    selected: !_hiddenGrades.contains(g),
                    onSelected: (on) => setState(() => on ? _hiddenGrades.remove(g) : _hiddenGrades.add(g)),
                  ),
              ],
            ),
          ),
          SwitchListTile(
            title: const Text(Strings.showAllHiredSwords),
            value: _showAll,
            onChanged: (v) => setState(() => _showAll = v),
          ),
          if (shown.isEmpty) const ListTile(title: Text(Strings.noHiredSwordShown)),
          for (final hs in shown)
            Builder(
              builder: (context) {
                final probe = engine.apply(data.state, HireSword(id: newId(), typeId: hs.id));
                final blocked = probe is Rejected ? probe.violations.first.message : null;
                return ExpansionTile(
                  key: PageStorageKey(hs.id),
                  title: Text(hs.name),
                  subtitle: Text(
                    [
                      Strings.hireLine(
                        hireLabel(hs),
                        Strings.upkeepLabel(engine.upkeep(data.state, hs), hs.upkeepNote),
                      ),
                      ?blocked,
                    ].join('\n'),
                    style: blocked == null ? null : TextStyle(color: theme.colorScheme.error),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HiredSwordDetails(catalog: catalog, hs: hs),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      icon: const Icon(Icons.handshake_outlined),
                      label: const Text(Strings.hire),
                      onPressed: blocked == null ? () => _hire(context, engine, data.state, hs) : null,
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  /// Confirmation avec nom et prix : engager dépense de l'or (SPEC §4).
  Future<void> _hire(BuildContext context, CreationEngine engine, WarbandState state, HiredSwordDef hs) async {
    final id = newId();
    final choice = await showDialog<({String name, int? price})>(
      context: context,
      builder: (context) => _HireDialog(engine: engine, state: state, hs: hs, id: id),
    );
    if (choice == null || !context.mounted) return;
    final label = '${Strings.hire} : ${hs.name}';
    final violations = await ref
        .read(warbandEditorProvider(widget.warbandId).notifier)
        .apply(HireSword(id: id, typeId: hs.id, name: choice.name, price: choice.price), label);
    if (!context.mounted) return;
    if (violations.isEmpty) {
      Navigator.pop(context, label);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(violations.join('\n'))));
    }
  }
}

/// Nom facultatif et, si la fiche le demande (prix variable ou hors or), le
/// prix payé ; total et raisons d'un refus.
class _HireDialog extends StatefulWidget {
  const _HireDialog({required this.engine, required this.state, required this.hs, required this.id});

  final CreationEngine engine;
  final WarbandState state;
  final HiredSwordDef hs;
  final String id;

  @override
  State<_HireDialog> createState() => _HireDialogState();
}

class _HireDialogState extends State<_HireDialog> {
  final _name = TextEditingController();
  late final _price = TextEditingController(text: '${widget.engine.hireCost(widget.state, widget.hs)}');

  /// Le prix se saisit quand la fiche a une note de prix (Ninja : 70 + 3D6 ;
  /// Vieux prospecteur : 2 trésors).
  bool get _askPrice => widget.hs.hireNote != null;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final price = _askPrice ? int.tryParse(_price.text.trim()) : null;
    final action = HireSword(id: widget.id, typeId: widget.hs.id, price: price);
    final result = widget.engine.apply(widget.state, action);
    final cost = switch (result) {
      Accepted(state: final next) => widget.engine.treasury(widget.state) - widget.engine.treasury(next),
      Rejected() => price ?? widget.engine.hireCost(widget.state, widget.hs),
    };
    final valid = result is Accepted && (!_askPrice || price != null);
    return AlertDialog(
      title: Text('${Strings.hire} : ${widget.hs.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: Strings.optionalName),
              textCapitalization: TextCapitalization.sentences,
            ),
            if (_askPrice) ...[
              const SizedBox(height: 8),
              Text(widget.hs.hireNote!),
              TextField(
                controller: _price,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: Strings.hirePriceLabel),
                onChanged: (_) => setState(() {}),
              ),
            ],
            const SizedBox(height: 8),
            Text('${Strings.total} : ${Strings.co(cost)}', style: Theme.of(context).textTheme.titleMedium),
            Text(
              '${Strings.upkeepTitle} : ${Strings.upkeepLabel(widget.engine.upkeep(widget.state, widget.hs), widget.hs.upkeepNote)}',
            ),
            if (result case Rejected(:final violations))
              for (final v in violations) Text(v.message, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text(Strings.cancel)),
        FilledButton(
          onPressed: valid ? () => Navigator.pop(context, (name: _name.text.trim(), price: price)) : null,
          child: const Text(Strings.hire),
        ),
      ],
    );
  }
}
