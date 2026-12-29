import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/ids.dart';
import '../../data/rules/rules_providers.dart';
import '../../domain/engine/creation_actions.dart';
import '../../domain/engine/creation_engine.dart';
import '../../domain/models/rules/stat.dart';
import '../../domain/models/rules/warband_def.dart';
import '../../domain/models/warband/warband_state.dart';
import '../../l10n/strings.dart';
import '../state/warband_editor.dart';

/// Recruter un Héros (F03) ou un groupe d'hommes de main (F04).
///
/// Chaque type affiche son coût et sa limite ; il est grisé, avec la raison,
/// si la limite ou le budget est atteint. Renvoie le libellé de l'opération
/// effectuée (pour proposer « Annuler »).
class RecruitScreen extends ConsumerWidget {
  const RecruitScreen({super.key, required this.warbandId, required this.heroes});

  final String warbandId;
  final bool heroes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(warbandEditorProvider(warbandId)).requireValue;
    final engine = ref.watch(creationEngineProvider);
    final def = ref.watch(rulesCatalogProvider).requireValue.warband(data.state.typeId)!;
    final types = heroes ? def.heroes : def.henchmen;

    return Scaffold(
      appBar: AppBar(title: Text(heroes ? Strings.recruitHero : Strings.recruitHenchmen)),
      body: ListView(
        children: [
          for (final type in types)
            Builder(
              builder: (context) {
                final probe = _action(type, newId(), '', type.groupMin);
                final result = engine.apply(data.state, probe);
                final blocked = result is Rejected ? result.violations.first.message : null;
                return ListTile(
                  enabled: blocked == null,
                  title: Text(type.name),
                  subtitle: Text(
                    [
                      _limitLabel(type, data.state),
                      Stat.values.map((s) => '${s.label} ${type.profile.display(s)}').join('  '),
                      ?blocked,
                    ].join('\n'),
                  ),
                  isThreeLine: true,
                  trailing: Text(Strings.co(type.cost)),
                  onTap: () => _recruit(context, ref, engine, data.state, type),
                );
              },
            ),
        ],
      ),
    );
  }

  CreationAction _action(WarriorDef type, String id, String name, int size) => type.isHero
      ? RecruitHero(id: id, typeId: type.id, name: name)
      : RecruitHenchmen(id: id, typeId: type.id, size: size, name: name);

  /// Ex. « 0-2 · 1 recruté », « Groupe de 1 à 5 · illimité ».
  String _limitLabel(WarriorDef type, WarbandState state) {
    final count = (type.isHero ? state.heroes : state.henchmen)
        .where((w) => w.typeId == type.id)
        .fold(0, (sum, w) => sum + w.activeSize);
    final limit = '${type.min}-${type.max ?? '∞'}';
    final group = type.isHero ? '' : ' · groupe de ${type.groupMin} à ${type.groupMax ?? '∞'}';
    return '$limit$group · $count recruté(s)';
  }

  /// Confirmation avec nom et effectif : recruter dépense de l'or (SPEC §4).
  Future<void> _recruit(
    BuildContext context,
    WidgetRef ref,
    CreationEngine engine,
    WarbandState state,
    WarriorDef type,
  ) async {
    final id = newId();
    final choice = await showDialog<({String name, int size})>(
      context: context,
      builder: (context) =>
          _RecruitDialog(engine: engine, state: state, type: type, actionFor: (size) => _action(type, id, '', size)),
    );
    if (choice == null || !context.mounted) return;

    final label = type.isHero ? 'Recrutement : ${type.name}' : 'Recrutement : ${choice.size} × ${type.name}';
    final violations = await ref
        .read(warbandEditorProvider(warbandId).notifier)
        .apply(_action(type, id, choice.name, choice.size), label);
    if (!context.mounted) return;
    if (violations.isEmpty) {
      Navigator.pop(context, label);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(violations.join('\n'))));
    }
  }
}

/// Dialogue de recrutement : nom facultatif, effectif du groupe, coût total
/// et raisons d'un éventuel refus. Renvoie le nom et l'effectif choisis.
class _RecruitDialog extends StatefulWidget {
  const _RecruitDialog({required this.engine, required this.state, required this.type, required this.actionFor});

  final CreationEngine engine;
  final WarbandState state;
  final WarriorDef type;
  final CreationAction Function(int size) actionFor;

  @override
  State<_RecruitDialog> createState() => _RecruitDialogState();
}

class _RecruitDialogState extends State<_RecruitDialog> {
  final _name = TextEditingController();
  late int _size = widget.type.groupMin;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final type = widget.type;
    final engine = widget.engine;
    final result = engine.apply(widget.state, widget.actionFor(_size));
    final cost = switch (result) {
      Accepted(state: final next) => engine.totalCost(next) - engine.totalCost(widget.state),
      Rejected() => type.cost * _size,
    };
    final maxSize = type.groupMax ?? 99;
    return AlertDialog(
      title: Text('${Strings.recruit} : ${type.name}'),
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
            if (!type.isHero) ...[
              const SizedBox(height: 16),
              const Text(Strings.groupSize),
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: _size > type.groupMin ? () => setState(() => _size--) : null,
                  ),
                  Text('$_size', style: Theme.of(context).textTheme.titleLarge),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline),
                    onPressed: _size < maxSize ? () => setState(() => _size++) : null,
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Text('${Strings.total} : ${Strings.co(cost)}', style: Theme.of(context).textTheme.titleMedium),
            if (result case Rejected(:final violations))
              for (final v in violations) Text(v.message, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text(Strings.cancel)),
        FilledButton(
          onPressed: result is Accepted ? () => Navigator.pop(context, (name: _name.text.trim(), size: _size)) : null,
          child: const Text(Strings.recruit),
        ),
      ],
    );
  }
}
