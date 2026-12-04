import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/rules/rules_providers.dart';
import '../../domain/models/rules/warband_def.dart';
import '../../domain/models/warband/warband_state.dart';
import '../../l10n/strings.dart';
import '../state/warband_editor.dart';
import '../widgets/dialogs.dart';
import '../widgets/editor_actions.dart';
import 'experience_screen.dart';
import 'recruit_screen.dart';
import 'warrior_screen.dart';

/// Feuille de bande en cours de création : résumé, validation en temps réel
/// (F06), Héros et groupes d'hommes de main (F03, F04).
class WarbandScreen extends ConsumerWidget {
  const WarbandScreen({super.key, required this.warbandId});

  final String warbandId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final editor = ref.watch(warbandEditorProvider(warbandId));
    return editor.when(
      loading: () => Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => Scaffold(
        appBar: AppBar(),
        body: Center(child: Text('$error')),
      ),
      data: (data) => _WarbandView(warbandId: warbandId, data: data),
    );
  }
}

class _WarbandView extends ConsumerWidget {
  const _WarbandView({required this.warbandId, required this.data});

  final String warbandId;
  final EditorState data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final engine = ref.watch(creationEngineProvider);
    final def = ref.watch(rulesCatalogProvider).requireValue.warband(data.state.typeId)!;
    final state = data.state;
    final violations = engine.validate(state);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(state.name),
        actions: [
          IconButton(
            tooltip: data.lastOperation == null ? Strings.undo : '${Strings.undo} : ${data.lastOperation}',
            icon: const Icon(Icons.undo),
            onPressed: data.history.isEmpty
                ? null
                : () async {
                    final label = data.lastOperation!;
                    await ref.read(warbandEditorProvider(warbandId).notifier).undo();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(content: Text(Strings.undone(label))));
                    }
                  },
          ),
          IconButton(
            tooltip: Strings.rename,
            icon: const Icon(Icons.edit),
            onPressed: () async {
              final name = await askText(context, title: Strings.rename, initial: state.name);
              if (name != null && name.isNotEmpty) {
                await ref
                    .read(warbandEditorProvider(warbandId).notifier)
                    .edit((s) => s.copyWith(name: name), '${Strings.rename} : $name');
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          // Résumé chiffré.
          Card(
            margin: const EdgeInsets.all(12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(def.name, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 24,
                    runSpacing: 8,
                    children: [
                      _Stat(Strings.treasury, '${Strings.co(engine.treasury(state))} / ${state.startingGold}'),
                      _Stat(Strings.rating, '${engine.rating(state)}'),
                      _Stat(Strings.models, '${engine.modelCount(state)} / ${engine.maxWarriors(state)}'),
                      _Stat(Strings.heroes, '${state.heroes.length} / 6'),
                    ],
                  ),
                ],
              ),
            ),
          ),
          // Validation en temps réel (F06).
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            color: violations.isEmpty ? theme.colorScheme.secondaryContainer : theme.colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: violations.isEmpty
                  ? const Row(children: [Icon(Icons.check_circle), SizedBox(width: 8), Text(Strings.validWarband)])
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final v in violations)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.error_outline, size: 18),
                                const SizedBox(width: 8),
                                Expanded(child: Text(v.message)),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
          ),
          // Saisie de l'expérience après une partie (F08).
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: FilledButton.tonalIcon(
              icon: const Icon(Icons.military_tech_outlined),
              label: const Text(Strings.recordExperience),
              onPressed: state.allWarriors.isEmpty
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(builder: (_) => ExperienceScreen(warbandId: warbandId)),
                    ),
            ),
          ),
          _Section(
            title: Strings.heroes,
            empty: Strings.noHero,
            warriors: state.heroes,
            warbandId: warbandId,
            def: def,
            data: data,
            buttonLabel: Strings.recruitHero,
            heroes: true,
          ),
          _Section(
            title: Strings.henchmen,
            empty: Strings.noHenchmen,
            warriors: state.henchmen,
            warbandId: warbandId,
            def: def,
            data: data,
            buttonLabel: Strings.recruitHenchmen,
            heroes: false,
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.labelSmall),
        Text(value, style: theme.textTheme.titleMedium),
      ],
    );
  }
}

class _Section extends ConsumerWidget {
  const _Section({
    required this.title,
    required this.empty,
    required this.warriors,
    required this.warbandId,
    required this.def,
    required this.data,
    required this.buttonLabel,
    required this.heroes,
  });

  final String title;
  final String empty;
  final List<WarriorState> warriors;
  final String warbandId;
  final WarbandDef def;
  final EditorState data;
  final String buttonLabel;
  final bool heroes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final engine = ref.watch(creationEngineProvider);
    final catalog = ref.watch(rulesCatalogProvider).requireValue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        if (warriors.isEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(empty)),
        for (final w in warriors)
          Builder(
            builder: (context) {
              final type = def.warrior(w.typeId)!;
              final items = w.equipment.map((i) => catalog.equipment[i.item]?.name ?? i.item).join(', ');
              final size = heroes ? '' : '${w.size} × ';
              final kind = [
                if (w.name.isNotEmpty || !heroes) '$size${type.name}',
                if (type.gainsXp) Strings.xp(w.totalXp),
              ].join(' · ');
              return ListTile(
                title: Text(w.name.isEmpty ? type.name : w.name),
                subtitle: Text([if (kind.isNotEmpty) kind, if (items.isNotEmpty) items].join('\n')),
                trailing: Text(Strings.co(engine.warriorCost(data.state, w))),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => WarriorScreen(warbandId: warbandId, warriorId: w.id),
                  ),
                ),
              );
            },
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: OutlinedButton.icon(
            icon: const Icon(Icons.person_add_alt),
            label: Text(buttonLabel),
            onPressed: () async {
              final label = await Navigator.push<String>(
                context,
                MaterialPageRoute(
                  builder: (_) => RecruitScreen(warbandId: warbandId, heroes: heroes),
                ),
              );
              if (label != null && context.mounted) showUndoSnack(context, ref, warbandId, label);
            },
          ),
        ),
      ],
    );
  }
}
