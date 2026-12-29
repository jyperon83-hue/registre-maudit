// Saisies du commerce entre les parties (V2-3) : jet de rareté d'un objet
// rare, jet des recrues d'un groupe expérimenté. Le joueur lance ses propres
// dés et saisit le résultat ; l'application applique la règle
// (Livre de règles, « Trading », common/trading.json).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/engine/creation_actions.dart';
import '../../domain/engine/creation_engine.dart';
import '../../domain/models/rules/equipment.dart';
import '../../domain/models/warband/warband_state.dart';
import '../../l10n/strings.dart';

/// Saisie d'un achat rare : jet, Héros qui cherche, prix payé, quantité.
typedef RarePurchase = ({RarityRoll rarity, int? price, int count});

/// Demande le jet de rareté de [item] (Rare N). [listedPrice] : prix de
/// référence par objet, proposé par défaut ; [askCount] : quantité réglable
/// (achat pour la réserve). Renvoie `null` si le joueur renonce.
Future<RarePurchase?> askRarePurchase(
  BuildContext context, {
  required CreationEngine engine,
  required WarbandState state,
  required EquipmentItem item,
  required int? listedPrice,
  required String Function(WarriorState) heroName,
  bool askCount = false,
}) => showDialog<RarePurchase>(
  context: context,
  builder: (context) => _RareDialog(
    engine: engine,
    state: state,
    item: item,
    listedPrice: listedPrice,
    heroName: heroName,
    askCount: askCount,
  ),
);

class _RareDialog extends StatefulWidget {
  const _RareDialog({
    required this.engine,
    required this.state,
    required this.item,
    required this.listedPrice,
    required this.heroName,
    required this.askCount,
  });

  final CreationEngine engine;
  final WarbandState state;
  final EquipmentItem item;
  final int? listedPrice;
  final String Function(WarriorState) heroName;
  final bool askCount;

  @override
  State<_RareDialog> createState() => _RareDialogState();
}

class _RareDialogState extends State<_RareDialog> {
  final _roll = TextEditingController();
  late final _price = TextEditingController(text: widget.listedPrice?.toString() ?? '');
  String? _heroId;
  bool _exempt = false;
  int _count = 1;

  @override
  void dispose() {
    _roll.dispose();
    _price.dispose();
    super.dispose();
  }

  int? get _level => widget.item.rarity.level;

  @override
  Widget build(BuildContext context) {
    final level = _level;
    final roll = int.tryParse(_roll.text);
    final total = roll == null ? null : widget.engine.rarityTotal(widget.state, roll, _heroId);
    final price = int.tryParse(_price.text);
    final rollOk = level == null || _exempt || (total != null && total >= level);
    final priceOk = price != null && price >= 0;
    final theme = Theme.of(context);

    return AlertDialog(
      title: Text(widget.item.name),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (level != null) ...[
            Text(Strings.rarityRollIntro(widget.item.name, level)),
            if (widget.item.rarityNote case final note?)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(note, style: theme.textTheme.bodySmall),
              ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _exempt,
              title: const Text(Strings.exemptRarity),
              onChanged: (v) => setState(() => _exempt = v ?? false),
            ),
            if (!_exempt) ...[
              TextField(
                key: const Key('rarityRoll'),
                controller: _roll,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: Strings.rarityRoll),
                onChanged: (_) => setState(() {}),
              ),
              DropdownButtonFormField<String?>(
                initialValue: _heroId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: Strings.searchingHero),
                items: [
                  const DropdownMenuItem(child: Text(Strings.noSearchingHero)),
                  for (final h in widget.state.activeHeroes)
                    DropdownMenuItem(value: h.id, child: Text(widget.heroName(h))),
                ],
                onChanged: (v) => setState(() => _heroId = v),
              ),
              if (total != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    Strings.rarityTotal(total, level),
                    style: TextStyle(color: rollOk ? theme.colorScheme.primary : theme.colorScheme.error),
                  ),
                ),
            ],
          ],
          TextField(
            key: const Key('pricePaid'),
            controller: _price,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: Strings.pricePaid, helperText: Strings.pricePaidHint),
            onChanged: (_) => setState(() {}),
          ),
          if (widget.askCount)
            Row(
              children: [
                const Text(Strings.quantity),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.remove),
                  onPressed: _count > 1 ? () => setState(() => _count--) : null,
                ),
                Text('$_count'),
                IconButton(icon: const Icon(Icons.add), onPressed: () => setState(() => _count++)),
              ],
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text(Strings.cancel)),
        FilledButton(
          onPressed: rollOk && priceOk
              ? () => Navigator.pop(context, (
                  rarity: level == null || _exempt
                      ? const RarityRoll.exempt()
                      : RarityRoll(roll: roll!, heroId: _heroId),
                  price: price == widget.listedPrice ? null : price,
                  count: _count,
                ))
              : null,
          child: Text(priceOk ? '${Strings.buy} (${Strings.co(price * _count)})' : Strings.buy),
        ),
      ],
    );
  }
}

/// Demande le 2D6 des recrues d'un groupe qui a [xp] XP. Renvoie `null` si le
/// joueur renonce.
Future<int?> askRecruitRoll(BuildContext context, {required int xp}) => showDialog<int>(
  context: context,
  builder: (context) =>
      _NumberDialog(title: Strings.recruitRoll, intro: Strings.recruitRollIntro(xp), label: Strings.recruitRoll),
);

/// Saisie d'un montant d'or (revenu ou ajustement) et de son motif.
Future<({int amount, String label})?> askGold(BuildContext context, {required String title, bool signed = false}) =>
    showDialog<({int amount, String label})>(
      context: context,
      builder: (context) => _GoldDialog(title: title, signed: signed),
    );

class _NumberDialog extends StatefulWidget {
  const _NumberDialog({required this.title, required this.intro, required this.label});
  final String title;
  final String intro;
  final String label;

  @override
  State<_NumberDialog> createState() => _NumberDialogState();
}

class _NumberDialogState extends State<_NumberDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = int.tryParse(_controller.text);
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.intro),
          TextField(
            key: const Key('numberField'),
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: widget.label),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text(Strings.cancel)),
        FilledButton(
          onPressed: value == null ? null : () => Navigator.pop(context, value),
          child: const Text(Strings.confirm),
        ),
      ],
    );
  }
}

class _GoldDialog extends StatefulWidget {
  const _GoldDialog({required this.title, required this.signed});
  final String title;
  final bool signed;

  @override
  State<_GoldDialog> createState() => _GoldDialogState();
}

class _GoldDialogState extends State<_GoldDialog> {
  final _amount = TextEditingController();
  final _label = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final amount = int.tryParse(_amount.text);
    final valid = amount != null && amount != 0 && (widget.signed || amount > 0);
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('goldAmount'),
            controller: _amount,
            autofocus: true,
            keyboardType: TextInputType.numberWithOptions(signed: widget.signed),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(widget.signed ? r'^-?\d*' : r'^\d*'))],
            decoration: InputDecoration(
              labelText: Strings.amount,
              helperText: widget.signed ? Strings.adjustmentHint : null,
            ),
            onChanged: (_) => setState(() {}),
          ),
          TextField(
            key: const Key('goldLabel'),
            controller: _label,
            decoration: const InputDecoration(labelText: Strings.reason),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text(Strings.cancel)),
        FilledButton(
          onPressed: valid ? () => Navigator.pop(context, (amount: amount, label: _label.text.trim())) : null,
          child: const Text(Strings.confirm),
        ),
      ],
    );
  }
}
