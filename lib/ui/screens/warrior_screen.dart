import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/rules/rules_providers.dart';
import '../../domain/engine/creation_actions.dart';
import '../../domain/engine/creation_engine.dart';
import '../../domain/models/rules/rules_catalog.dart';
import '../../domain/models/rules/stat.dart';
import '../../domain/models/rules/warband_def.dart';
import '../../domain/models/warband/warband_state.dart';
import '../../l10n/strings.dart';
import '../state/warband_editor.dart';
import '../widgets/dialogs.dart';
import '../widgets/editor_actions.dart';
import 'equipment_screen.dart';

/// Fiche guerrier (F07) : profil, XP, équipement, options, compétences, sorts,
/// règles spéciales, statut. Pour un groupe : effectif (F04).
class WarriorScreen extends ConsumerWidget {
  const WarriorScreen({super.key, required this.warbandId, required this.warriorId});

  final String warbandId;
  final String warriorId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(warbandEditorProvider(warbandId)).requireValue;
    final catalog = ref.watch(rulesCatalogProvider).requireValue;
    final engine = ref.watch(creationEngineProvider);
    final w = data.state.warrior(warriorId);
    // Le guerrier a pu disparaître (renvoyé, ou recrutement annulé).
    if (w == null) return Scaffold(appBar: AppBar());

    final def = catalog.warband(data.state.typeId)!;
    final type = def.warrior(w.typeId)!;
    final theme = Theme.of(context);
    final title = w.name.isEmpty ? type.name : w.name;
    final modelCost = engine.modelCost(def, w);

    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(text, style: theme.textTheme.titleMedium),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: Strings.rename,
            icon: const Icon(Icons.edit),
            onPressed: () async {
              final name = await askText(context, title: Strings.rename, initial: w.name);
              if (name == null) return;
              await ref
                  .read(warbandEditorProvider(warbandId).notifier)
                  .edit((s) => _rename(s, w.id, name), '${Strings.rename} : ${name.isEmpty ? type.name : name}');
            },
          ),
          IconButton(
            tooltip: Strings.dismiss,
            icon: const Icon(Icons.person_remove_outlined),
            onPressed: () => _dismiss(context, ref, engine, data.state, w, title),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          ListTile(
            title: Text(type.name),
            subtitle: Text(
              [
                type.isHero ? (type.isLeader ? 'Héros · Chef' : 'Héros') : 'Homme de main',
                '${Strings.status} : ${Strings.active}',
              ].join(' · '),
            ),
            trailing: Text(
              w.size > 1
                  ? '${Strings.co(modelCost)} × ${w.size}\n= ${Strings.co(modelCost * w.size)}'
                  : Strings.co(modelCost),
              textAlign: TextAlign.end,
            ),
          ),

          // Profil (profil de base tant qu'aucune progression n'est saisie, lot L3).
          header(Strings.profile),
          _ProfileTable(type: type),
          ListTile(
            title: const Text(Strings.experience),
            trailing: Text('${w.totalXp} XP', style: theme.textTheme.titleMedium),
            subtitle: type.gainsXp ? null : const Text('Ne gagne pas d\'expérience'),
          ),

          if (!type.isHero) ...[header(Strings.groupSize), _GroupSize(warbandId: warbandId, warrior: w, type: type)],

          header(Strings.equipment),
          if (type.equipmentList == null)
            const ListTile(title: Text(Strings.noEquipmentAllowed))
          else ...[
            if (w.equipment.isEmpty) const ListTile(title: Text(Strings.noEquipment)),
            for (final (index, owned) in w.equipment.indexed)
              ListTile(
                title: Text(_itemLabel(catalog, owned)),
                trailing: IconButton(
                  tooltip: 'Retirer',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => runAction(
                    context,
                    ref,
                    warbandId,
                    RemoveEquipment(warriorId: w.id, index: index),
                    'Retrait : ${_itemLabel(catalog, owned)}',
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.shopping_cart_outlined),
                label: const Text(Strings.buyEquipment),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => EquipmentScreen(warbandId: warbandId, warriorId: w.id),
                  ),
                ),
              ),
            ),
          ],

          if (type.options case final opts?) ...[
            header('${Strings.options} : ${def.purchasableOptions[opts.list]!.name}'),
            for (final id in w.options)
              ListTile(
                title: Text(def.purchasableOptions[opts.list]!.items.firstWhere((o) => o.id == id).name),
                subtitle: Text(def.purchasableOptions[opts.list]!.items.firstWhere((o) => o.id == id).effect),
                trailing: IconButton(
                  tooltip: 'Retirer',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => runAction(
                    context,
                    ref,
                    warbandId,
                    RemoveOption(warriorId: w.id, optionId: id),
                    'Retrait : ${def.purchasableOptions[opts.list]!.items.firstWhere((o) => o.id == id).name}',
                  ),
                ),
              ),
            if (def.purchasableOptions[opts.list]!.pricingNote case final note?)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(note, style: theme.textTheme.bodySmall),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.add),
                label: const Text(Strings.addOption),
                onPressed: () => _addOption(context, ref, engine, data.state, def, w, opts),
              ),
            ),
          ],

          if (type.isHero) ...[
            header(Strings.skills),
            const ListTile(title: Text(Strings.noSkill)),
            if (type.skillLists.isNotEmpty)
              ListTile(
                title: const Text(Strings.skillLists),
                subtitle: Text(type.skillLists.map((id) => catalog.skillList(def, id)?.name ?? id).join(', ')),
              ),
            if (type.spellList case final spellList?) ...[
              header(Strings.spells),
              const ListTile(title: Text(Strings.noSpell)),
              ListTile(title: Text(catalog.spellLists[spellList]?.name ?? spellList)),
            ],
          ],

          if (type.specialRules.isNotEmpty) ...[
            header(Strings.specialRules),
            for (final rule in type.specialRules) ListTile(title: Text(rule.name), subtitle: Text(rule.effect)),
          ],
          if (type.notes case final notes?) ...[header(Strings.notes), ListTile(title: Text(notes))],
        ],
      ),
    );
  }

  static WarbandState _rename(WarbandState s, String id, String name) => s.copyWith(
    heroes: [for (final h in s.heroes) h.id == id ? h.copyWith(name: name) : h],
    henchmen: [for (final h in s.henchmen) h.id == id ? h.copyWith(name: name) : h],
  );

  static String _itemLabel(RulesCatalog catalog, OwnedItem owned) {
    final name = catalog.equipment[owned.item]?.name ?? owned.item;
    if (owned.pair) return '$name (${Strings.pair})';
    if (owned.baseItem case final base?) return '$name : ${catalog.equipment[base]?.name ?? base}';
    return name;
  }

  /// Renvoyer pendant la création : confirmé, le coût est rendu au trésor.
  Future<void> _dismiss(
    BuildContext context,
    WidgetRef ref,
    CreationEngine engine,
    WarbandState state,
    WarriorState w,
    String title,
  ) async {
    final refund = engine.warriorCost(state, w);
    final ok = await confirmAction(
      context,
      title: '${Strings.dismiss} $title ?',
      message: 'Son coût (${Strings.co(refund)}) est rendu au trésor.',
      confirmLabel: Strings.dismiss,
    );
    if (!ok || !context.mounted) return;
    final done = await runAction(context, ref, warbandId, RemoveWarrior(w.id), 'Renvoi : $title');
    if (done && context.mounted) Navigator.pop(context);
  }

  Future<void> _addOption(
    BuildContext context,
    WidgetRef ref,
    CreationEngine engine,
    WarbandState state,
    WarbandDef def,
    WarriorState w,
    WarriorOptions opts,
  ) async {
    final list = def.purchasableOptions[opts.list]!;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(list.name),
        children: [
          for (final option in list.items)
            Builder(
              builder: (context) {
                final result = engine.apply(state, AddOption(warriorId: w.id, optionId: option.id));
                final price = switch (result) {
                  Accepted(state: final next) => Strings.co(engine.totalCost(next) - engine.totalCost(state)),
                  Rejected(:final violations) => violations.first.message,
                };
                return ListTile(
                  enabled: result is Accepted,
                  title: Text(option.name),
                  subtitle: Text('${option.effect}\n$price'),
                  isThreeLine: true,
                  onTap: () => Navigator.pop(context, option.id),
                );
              },
            ),
        ],
      ),
    );
    if (choice == null || !context.mounted) return;
    final option = list.items.firstWhere((o) => o.id == choice);
    final next = engine.apply(state, AddOption(warriorId: w.id, optionId: choice));
    final price = next is Accepted ? engine.totalCost(next.state) - engine.totalCost(state) : 0;
    final ok = await confirmAction(
      context,
      title: '${Strings.buy} ${option.name} ?',
      message: '${Strings.total} : ${Strings.co(price)}',
      confirmLabel: Strings.buy,
    );
    if (ok && context.mounted) {
      await runAction(context, ref, warbandId, AddOption(warriorId: w.id, optionId: choice), 'Achat : ${option.name}');
    }
  }
}

class _ProfileTable extends StatelessWidget {
  const _ProfileTable({required this.type});
  final WarriorDef type;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    TableRow row(List<String> cells, {bool bold = false}) => TableRow(
      children: [
        for (final c in cells)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              c,
              textAlign: TextAlign.center,
              style: bold ? theme.textTheme.labelLarge : theme.textTheme.bodyLarge,
            ),
          ),
      ],
    );
    final profile = type.profile;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Table(
        children: [
          row(['', for (final s in Stat.values) s.label], bold: true),
          row(['', for (final s in Stat.values) profile.display(s)]),
          for (final c in profile.components.entries) row([c.key, for (final s in Stat.values) '${c.value[s] ?? '-'}']),
        ],
      ),
    );
  }
}

/// Ajouter ou retirer des membres d'un groupe (F04). Ajouter dépense de l'or :
/// confirmation demandée.
class _GroupSize extends ConsumerWidget {
  const _GroupSize({required this.warbandId, required this.warrior, required this.type});

  final String warbandId;
  final WarriorState warrior;
  final WarriorDef type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final engine = ref.watch(creationEngineProvider);
    final state = ref.watch(warbandEditorProvider(warbandId)).requireValue.state;
    final grow = SetGroupSize(warriorId: warrior.id, size: warrior.size + 1);
    final canGrow = engine.apply(state, grow) is Accepted;
    final canShrink = warrior.size > type.groupMin;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: 'Retirer un membre',
          iconSize: 32,
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: canShrink
              ? () => runAction(
                  context,
                  ref,
                  warbandId,
                  SetGroupSize(warriorId: warrior.id, size: warrior.size - 1),
                  'Effectif : ${warrior.size - 1} × ${type.name}',
                )
              : null,
        ),
        Text('${warrior.size}', style: Theme.of(context).textTheme.headlineSmall),
        IconButton(
          tooltip: 'Ajouter un membre',
          iconSize: 32,
          icon: const Icon(Icons.add_circle_outline),
          onPressed: canGrow
              ? () async {
                  final cost = engine.modelCost(
                    ref.read(rulesCatalogProvider).requireValue.warband(state.typeId)!,
                    warrior,
                  );
                  final ok = await confirmAction(
                    context,
                    title: 'Ajouter un membre ?',
                    message: '${type.name} : ${Strings.co(cost)}',
                    confirmLabel: Strings.recruit,
                  );
                  if (ok && context.mounted) {
                    await runAction(context, ref, warbandId, grow, 'Effectif : ${warrior.size + 1} × ${type.name}');
                  }
                }
              : null,
        ),
      ],
    );
  }
}
