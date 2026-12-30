// Trésor et réserve d'une bande (V2-3, SPEC §6.3) : journal d'or, revenus et
// ajustements, réserve d'équipement, achats au comptoir.
// Sources : Livre de règles, « Trading » (vente à moitié prix, réserve,
// rareté) ; common/trading.json.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/rules/rules_providers.dart';
import '../../domain/engine/creation_actions.dart';
import '../../domain/engine/creation_engine.dart';
import '../../domain/models/rules/equipment.dart';
import '../../domain/models/rules/rules_catalog.dart';
import '../../domain/models/warband/warband_state.dart';
import '../../l10n/strings.dart';
import '../state/warband_editor.dart';
import '../widgets/custom_item_dialog.dart';
import '../widgets/item_rules.dart';
import '../widgets/dialogs.dart';
import '../widgets/editor_actions.dart';
import '../widgets/trading_dialogs.dart';

String _itemName(RulesCatalog catalog, OwnedItem item) => itemLabel(catalog, item);

String _warriorName(RulesCatalog catalog, WarbandState state, WarriorState w) =>
    w.name.isEmpty ? catalog.warband(state.typeId)!.warrior(w.typeId)!.name : w.name;

class TreasuryScreen extends ConsumerWidget {
  const TreasuryScreen({super.key, required this.warbandId});

  final String warbandId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(warbandEditorProvider(warbandId)).requireValue;
    final catalog = ref.watch(rulesCatalogProvider).requireValue;
    final engine = ref.watch(creationEngineProvider);
    final state = data.state;
    final theme = Theme.of(context);

    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(text, style: theme.textTheme.titleLarge),
    );

    return Scaffold(
      appBar: AppBar(title: const Text(Strings.treasuryAndStash)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Card(
            margin: const EdgeInsets.all(12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(Strings.treasury, style: theme.textTheme.labelMedium),
                  Text(Strings.co(engine.treasury(state)), style: theme.textTheme.headlineMedium),
                  if (state.wyrdstone > 0) Text(Strings.wyrdstoneStock(state.wyrdstone)),
                  if (!state.started) ...[
                    const SizedBox(height: 8),
                    const Text(Strings.notStartedYet),
                    const SizedBox(height: 4),
                    Text(Strings.startCampaignHint, style: theme.textTheme.bodySmall),
                    const SizedBox(height: 8),
                    FilledButton.tonal(
                      onPressed: () async {
                        final ok = await confirmAction(
                          context,
                          title: '${Strings.startCampaign} ?',
                          message: Strings.startCampaignConfirm,
                          confirmLabel: Strings.startCampaign,
                        );
                        if (ok && context.mounted) {
                          await runAction(context, ref, warbandId, const StartWarband(), Strings.startCampaign);
                        }
                      },
                      child: const Text(Strings.startCampaign),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.add),
                  label: const Text(Strings.addIncome),
                  onPressed: () => _addGold(context, ref, GoldKind.income),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.tune),
                  label: const Text(Strings.addAdjustment),
                  onPressed: () => _addGold(context, ref, GoldKind.adjustment),
                ),
              ],
            ),
          ),
          if (state.started) ...[
            header(Strings.stash),
            if (state.stash.isEmpty)
              const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text(Strings.emptyStash)),
            for (final (index, s) in state.stash.indexed)
              ListTile(
                title: Text(_itemName(catalog, s.item)),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.item.isCustom
                          ? [Strings.customItem, ?s.item.note].join(' · ')
                          : 'Prix de base : ${Strings.co(s.baseCost)}',
                    ),
                    if (catalog.equipment[s.item.item] case final item? when item.rules.isNotEmpty)
                      ItemRules(catalog: catalog, item: item),
                  ],
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (choice) => switch (choice) {
                    'sell' => runAction(
                      context,
                      ref,
                      warbandId,
                      SellFromStash(index),
                      '${Strings.sell} : ${_itemName(catalog, s.item)}',
                    ),
                    'discard' => runAction(
                      context,
                      ref,
                      warbandId,
                      DiscardFromStash(index),
                      '${Strings.discard} : ${_itemName(catalog, s.item)}',
                    ),
                    _ => _give(context, ref, engine, catalog, state, index),
                  },
                  itemBuilder: (_) => [
                    if (s.item.isCustom)
                      const PopupMenuItem(value: 'discard', child: Text(Strings.discard))
                    else
                      PopupMenuItem(value: 'sell', child: Text(Strings.sellFor(engine.salePrice(s.baseCost)))),
                    const PopupMenuItem(value: 'give', child: Text(Strings.giveTo)),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.storefront_outlined),
                label: const Text(Strings.buyAtTradingPost),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => TradingPostScreen(warbandId: warbandId)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.auto_awesome_outlined),
                label: const Text(Strings.addCustomItem),
                onPressed: () => addCustomItem(context, ref, warbandId),
              ),
            ),
          ],
          header(Strings.goldJournal),
          if (state.gold.isEmpty)
            const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text(Strings.noGoldEntry)),
          for (final e in state.gold.reversed)
            ListTile(
              dense: true,
              title: Text(e.label.isEmpty ? e.kind.label : '${e.kind.label} : ${e.label}'),
              subtitle: Text(Strings.date(e.date)),
              trailing: Text(
                e.kind == GoldKind.start ? Strings.co(e.amount) : '${e.amount > 0 ? '+' : ''}${Strings.co(e.amount)}',
                style: TextStyle(
                  color: e.kind == GoldKind.start
                      ? null
                      : e.amount >= 0
                      ? theme.colorScheme.primary
                      : theme.colorScheme.error,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _addGold(BuildContext context, WidgetRef ref, GoldKind kind) async {
    final income = kind == GoldKind.income;
    final input = await askGold(context, title: income ? Strings.addIncome : Strings.addAdjustment, signed: !income);
    if (input == null || !context.mounted) return;
    await runAction(
      context,
      ref,
      warbandId,
      AddGold(kind: kind, amount: input.amount, label: input.label),
      '${kind.label} : ${input.amount > 0 ? '+' : ''}${Strings.co(input.amount)}',
    );
  }

  /// Donner un objet de la réserve : guerriers qui peuvent le porter (sa
  /// liste d'équipement), un exemplaire par figurine active.
  Future<void> _give(
    BuildContext context,
    WidgetRef ref,
    CreationEngine engine,
    RulesCatalog catalog,
    WarbandState state,
    int index,
  ) async {
    final item = _itemName(catalog, state.stash[index].item);
    final id = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('${Strings.giveTo.replaceAll('…', '')} : $item'),
        children: [
          for (final w in state.activeWarriors)
            Builder(
              builder: (context) {
                final result = engine.apply(state, EquipFromStash(warriorId: w.id, index: index));
                final reason = switch (result) {
                  Rejected(:final violations) => violations.first.message,
                  Accepted() => null,
                };
                return ListTile(
                  enabled: reason == null,
                  title: Text(_warriorName(catalog, state, w)),
                  subtitle: reason == null ? null : Text(reason),
                  onTap: () => Navigator.pop(context, w.id),
                );
              },
            ),
        ],
      ),
    );
    if (id == null || !context.mounted) return;
    await runAction(
      context,
      ref,
      warbandId,
      EquipFromStash(warriorId: id, index: index),
      '$item → ${_warriorName(catalog, state, state.warrior(id)!)}',
    );
  }
}

/// Comptoir commercial : tout le catalogue, pour la réserve (Livre de
/// règles : « The chart lists all the equipment available »). Un objet rare
/// demande le jet de rareté ; le prix payé est modifiable.
class TradingPostScreen extends ConsumerWidget {
  const TradingPostScreen({super.key, required this.warbandId});

  final String warbandId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(warbandEditorProvider(warbandId)).requireValue.state;
    final engine = ref.watch(creationEngineProvider);
    final byCategory = <EquipmentCategory, List<EquipmentItem>>{};
    for (final item in engine.tradingPostItems(state)) {
      byCategory.putIfAbsent(item.category, () => []).add(item);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text(Strings.tradingPost),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(24),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(Strings.treasuryNow(engine.treasury(state))),
          ),
        ),
      ),
      body: ListView(
        children: [
          for (final MapEntry(key: category, value: items) in byCategory.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(category.label, style: Theme.of(context).textTheme.titleMedium),
            ),
            for (final item in items) ...[
              _tile(context, ref, engine, state, item, pair: false),
              if (item.costBrace != null) _tile(context, ref, engine, state, item, pair: true),
            ],
          ],
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    WidgetRef ref,
    CreationEngine engine,
    WarbandState state,
    EquipmentItem item, {
    required bool pair,
  }) {
    final listed = pair ? item.costBrace : item.cost;
    final label = pair ? '${item.name} (${Strings.pair})' : item.name;
    return ListTile(
      title: Text(label),
      subtitle: Text(
        [item.rarity.toString(), ?item.rarityNote].join('\n'),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(listed == null ? '—' : Strings.co(listed)),
      onTap: () async {
        final purchase = await askRarePurchase(
          context,
          engine: engine,
          state: state,
          item: item,
          listedPrice: listed,
          askCount: true,
          heroName: (h) => _warriorName(ref.read(rulesCatalogProvider).requireValue, state, h),
        );
        if (purchase == null || !context.mounted) return;
        await runAction(
          context,
          ref,
          warbandId,
          BuyToStash(
            item: OwnedItem(item: item.id, pair: pair),
            count: purchase.count,
            rarity: purchase.rarity,
            price: purchase.price,
          ),
          '${Strings.buy} : ${purchase.count > 1 ? '${purchase.count} × ' : ''}$label',
        );
      },
    );
  }
}
