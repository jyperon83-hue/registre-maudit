import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/rules/rules_providers.dart';
import '../../domain/engine/creation_actions.dart';
import '../../domain/engine/creation_engine.dart';
import '../../domain/engine/rule_violation.dart';
import '../../domain/models/rules/equipment.dart';
import '../../domain/models/warband/warband_state.dart';
import '../../l10n/strings.dart';
import '../state/warband_editor.dart';
import '../widgets/dialogs.dart';
import '../widgets/editor_actions.dart';

/// Acheter de l'équipement (F05) : uniquement la liste du type de guerrier,
/// par catégorie. Un objet impossible à acheter est grisé avec la raison.
/// Pour un groupe, le prix est multiplié par l'effectif.
class EquipmentScreen extends ConsumerWidget {
  const EquipmentScreen({super.key, required this.warbandId, required this.warriorId});

  final String warbandId;
  final String warriorId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(warbandEditorProvider(warbandId)).requireValue;
    final catalog = ref.watch(rulesCatalogProvider).requireValue;
    final engine = ref.watch(creationEngineProvider);
    final state = data.state;
    final w = state.warrior(warriorId);
    if (w == null) return Scaffold(appBar: AppBar());
    final def = catalog.warband(state.typeId)!;
    final type = def.warrior(w.typeId)!;
    final list = def.equipmentLists[type.equipmentList]!;

    // Objets de la liste, par catégorie.
    final byCategory = <EquipmentCategory, List<EquipmentEntry>>{};
    for (final entry in list.items) {
      final item = catalog.equipment[entry.item]!;
      byCategory.putIfAbsent(item.category, () => []).add(entry);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(w.name.isEmpty ? type.name : w.name),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(24),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('${Strings.treasury} : ${Strings.co(engine.treasury(state))}'),
          ),
        ),
      ),
      body: ListView(
        children: [
          for (final MapEntry(key: category, value: entries) in byCategory.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(category.label, style: Theme.of(context).textTheme.titleMedium),
            ),
            for (final entry in entries) ...[
              _ItemTile(
                warbandId: warbandId,
                warrior: w,
                state: state,
                item: catalog.equipment[entry.item]!,
                entry: entry,
                engine: engine,
                pair: false,
              ),
              if (entry.costBrace != null)
                _ItemTile(
                  warbandId: warbandId,
                  warrior: w,
                  state: state,
                  item: catalog.equipment[entry.item]!,
                  entry: entry,
                  engine: engine,
                  pair: true,
                ),
            ],
          ],
        ],
      ),
    );
  }
}

class _ItemTile extends ConsumerWidget {
  const _ItemTile({
    required this.warbandId,
    required this.warrior,
    required this.state,
    required this.item,
    required this.entry,
    required this.engine,
    required this.pair,
  });

  final String warbandId;
  final WarriorState warrior;
  final WarbandState state;
  final EquipmentItem item;
  final EquipmentEntry entry;
  final CreationEngine engine;
  final bool pair;

  /// Prix affiché : prix unitaire de la liste, et total pour un groupe.
  String _unitPrice() {
    if (pair) return Strings.co(entry.costBrace!);
    if (entry.costMultiplier != null) return '${entry.costMultiplier} × prix de l\'arme';
    return Strings.co(entry.cost!);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isMultiple = entry.costMultiplier != null;
    final label = pair ? '${item.name} (${Strings.pair})' : item.name;
    // Pour une arme en gromril, l'arme de base est choisie à l'achat : on
    // vérifie seulement la liste et les limites, sans arme de base.
    final probe = AddEquipment(
      warriorId: warrior.id,
      item: OwnedItem(item: item.id, pair: pair),
    );
    final result = engine.apply(state, probe);
    final blocked = switch (result) {
      Rejected(:final violations) =>
        violations.where((v) => !isMultiple || v.code != ViolationCode.invalidBaseItem).firstOrNull?.message,
      Accepted() => null,
    };
    final delta = result is Accepted ? engine.totalCost(result.state) - engine.totalCost(state) : null;
    final price = delta == 0
        ? Strings.free
        : warrior.size > 1 && delta != null
        ? '${_unitPrice()} × ${warrior.size} = ${Strings.co(delta)}'
        : _unitPrice();

    return ListTile(
      enabled: blocked == null,
      title: Text(label),
      subtitle: Text([item.rules.join(' · '), ?blocked, ?entry.note].where((s) => s.isNotEmpty).join('\n')),
      trailing: Text(price, textAlign: TextAlign.end),
      onTap: () => _buy(context, ref, label),
    );
  }

  Future<void> _buy(BuildContext context, WidgetRef ref, String label) async {
    var owned = OwnedItem(item: item.id, pair: pair);
    if (entry.costMultiplier != null) {
      final base = await _chooseBase(context, ref);
      if (base == null) return;
      owned = owned.copyWith(baseItem: base);
    }
    final result = engine.apply(state, AddEquipment(warriorId: warrior.id, item: owned));
    if (result is Rejected) {
      if (context.mounted) showRuleErrors(context, result.violations);
      return;
    }
    final cost = engine.totalCost((result as Accepted).state) - engine.totalCost(state);
    if (!context.mounted) return;
    // Acheter dépense de l'or : confirmation (SPEC §4), sauf objet gratuit.
    if (cost > 0) {
      final ok = await confirmAction(
        context,
        title: '${Strings.buy} $label ?',
        message: warrior.size > 1
            ? '${Strings.total} : ${Strings.co(cost)} pour ${warrior.size} figurines'
            : '${Strings.total} : ${Strings.co(cost)}',
        confirmLabel: Strings.buy,
      );
      if (!ok || !context.mounted) return;
    }
    await runAction(context, ref, warbandId, AddEquipment(warriorId: warrior.id, item: owned), 'Achat : $label');
  }

  /// Arme de base d'une arme au prix multiple (gromril) : armes de la même
  /// catégorie, à prix fixe, dans la même liste.
  Future<String?> _chooseBase(BuildContext context, WidgetRef ref) {
    final catalog = ref.read(rulesCatalogProvider).requireValue;
    final def = catalog.warband(state.typeId)!;
    final list = def.equipmentLists[def.warrior(warrior.typeId)!.equipmentList]!;
    final bases = list.items.where(
      (e) => e.cost != null && e.costMultiplier == null && catalog.equipment[e.item]!.category == item.category,
    );
    return showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text(Strings.chooseBase),
        children: [
          for (final base in bases)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, base.item),
              child: Text('${catalog.equipment[base.item]!.name} : ${Strings.co(entry.costMultiplier! * base.cost!)}'),
            ),
        ],
      ),
    );
  }
}
