// Dialogues de saisie de la progression (F08 à F11).
//
// Le joueur saisit le résultat de ses propres dés : ces dialogues ne lancent
// rien et ne proposent aucun résultat de table (SPEC §2.3).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/engine/creation_engine.dart';
import '../../domain/engine/progression_actions.dart';
import '../../domain/engine/progression_engine.dart';
import '../../domain/models/rules/rules_catalog.dart';
import '../../domain/models/rules/stat.dart';
import '../../domain/models/rules/warband_def.dart';
import '../../domain/models/campaign/campaign.dart';
import '../../domain/models/warband/warband_state.dart';
import '../../l10n/strings.dart';
import '../widgets/advance_text.dart';
import '../widgets/editor_actions.dart';

/// Sélecteur de nombre (− valeur +).
class _Stepper extends StatelessWidget {
  const _Stepper({required this.value, required this.min, required this.onChanged});
  final int value;
  final int min;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      IconButton(
        tooltip: 'Moins',
        icon: const Icon(Icons.remove_circle_outline),
        onPressed: value > min ? () => onChanged(value - 1) : null,
      ),
      Text('+$value', style: Theme.of(context).textTheme.headlineSmall),
      IconButton(tooltip: 'Plus', icon: const Icon(Icons.add_circle_outline), onPressed: () => onChanged(value + 1)),
    ],
  );
}

/// XP gagnés par un seul guerrier ou groupe (F08). Renvoie le nombre saisi.
Future<int?> askXp(BuildContext context, {required int initial}) => showDialog<int>(
  context: context,
  builder: (_) => _XpDialog(initial: initial),
);

class _XpDialog extends StatefulWidget {
  const _XpDialog({required this.initial});
  final int initial;

  @override
  State<_XpDialog> createState() => _XpDialogState();
}

class _XpDialogState extends State<_XpDialog> {
  late int _xp = widget.initial;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(Strings.xpGained),
    content: _Stepper(value: _xp, min: 1, onChanged: (v) => setState(() => _xp = v)),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text(Strings.cancel)),
      FilledButton(onPressed: () => Navigator.pop(context, _xp), child: const Text(Strings.save)),
    ],
  );
}

/// Gain de caractéristique (F09) : le joueur choisit la caractéristique et
/// la valeur obtenues sur la table. Les avertissements (maximum racial…) sont
/// affichés sans empêcher l'enregistrement. Renvoie l'action à appliquer.
Future<AddStatGain?> askStatGain(
  BuildContext context, {
  required ProgressionEngine engine,
  required WarbandState state,
  required WarriorState warrior,
  required WarriorDef type,
}) => showDialog<AddStatGain>(
  context: context,
  builder: (_) => _StatGainDialog(engine: engine, state: state, warrior: warrior, type: type),
);

class _StatGainDialog extends StatefulWidget {
  const _StatGainDialog({required this.engine, required this.state, required this.warrior, required this.type});
  final ProgressionEngine engine;
  final WarbandState state;
  final WarriorState warrior;
  final WarriorDef type;

  @override
  State<_StatGainDialog> createState() => _StatGainDialogState();
}

class _StatGainDialogState extends State<_StatGainDialog> {
  Stat? _stat;
  int _value = 1;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stat = _stat;
    final action = stat == null
        ? null
        : AddStatGain(warriorId: widget.warrior.id, stat: stat, value: _value, date: DateTime.now());
    final result = action == null ? null : widget.engine.apply(widget.state, action);
    final warnings = result is Accepted ? result.warnings : const [];
    final errors = result is Rejected ? result.violations : const [];
    final max = widget.engine.racialMaximum(widget.type);

    String preview(Stat s) {
      final current = widget.engine.currentStat(widget.state, widget.warrior, s);
      if (current == null) return '${s.label} : ${widget.type.profile.display(s)} +$_value';
      final limit = max == null ? '' : ' (max ${max[s]})';
      return '${s.label} : $current → ${current + _value}$limit';
    }

    return AlertDialog(
      title: const Text(Strings.statGain),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final s in Stat.values)
                  ChoiceChip(label: Text(s.label), selected: s == stat, onSelected: (_) => setState(() => _stat = s)),
              ],
            ),
            const SizedBox(height: 12),
            const Text(Strings.gain),
            _Stepper(value: _value, min: 1, onChanged: (v) => setState(() => _value = v)),
            if (stat != null) Text(preview(stat), style: theme.textTheme.titleMedium),
            for (final w in warnings)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.warning_amber, color: theme.colorScheme.tertiary),
                    const SizedBox(width: 8),
                    Expanded(child: Text(w.message)),
                  ],
                ),
              ),
            for (final e in errors)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(e.message, style: TextStyle(color: theme.colorScheme.error)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text(Strings.cancel)),
        FilledButton(
          onPressed: result is Accepted ? () => Navigator.pop(context, action) : null,
          child: Text(warnings.isEmpty ? Strings.save : Strings.saveAnyway),
        ),
      ],
    );
  }
}

/// Choix d'une compétence (F11) dans les listes autorisées du Héros.
/// Renvoie (liste, compétence).
Future<({String listId, String skillId})?> pickSkill(
  BuildContext context, {
  required RulesCatalog catalog,
  required WarbandDef def,
  required WarriorState warrior,
  required List<String> lists,
}) => Navigator.push(
  context,
  MaterialPageRoute(
    builder: (context) => Scaffold(
      appBar: AppBar(title: const Text(Strings.addSkill)),
      body: ListView(
        children: [
          for (final listId in lists)
            if (catalog.skillList(def, listId) case final list?) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text(list.name, style: Theme.of(context).textTheme.titleMedium),
              ),
              for (final skill in list.skills)
                Builder(
                  builder: (context) {
                    final owned = warrior.skills.any((s) => s.skillId == skill.id);
                    return ListTile(
                      enabled: !owned,
                      title: Text(skill.name),
                      subtitle: Text([skill.effect, ?skill.restriction, if (owned) Strings.owned].join('\n')),
                      onTap: () => Navigator.pop(context, (listId: listId, skillId: skill.id)),
                    );
                  },
                ),
            ],
        ],
      ),
    ),
  ),
);

/// Choix d'un sort (F11) : le joueur lance son D6 sur la table et choisit le
/// résultat. Renvoie l'id du sort.
Future<String?> pickSpell(
  BuildContext context, {
  required ProgressionEngine engine,
  required WarbandState state,
  required WarriorState warrior,
  String? title,
}) {
  final list = engine.spellList(state, warrior)!;
  return showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(title == null ? list.name : '$title : ${list.name}'),
      children: [
        const Padding(padding: EdgeInsets.symmetric(horizontal: 24), child: Text(Strings.spellRollHint)),
        for (final spell in list.spells)
          Builder(
            builder: (context) {
              final owned = warrior.spells.any((s) => s.spellId == spell.id);
              return ListTile(
                enabled: !owned,
                leading: Text('${spell.d6}', style: Theme.of(context).textTheme.titleLarge),
                title: Text(spell.name),
                subtitle: Text(
                  [
                    spell.difficulty == null ? 'Automatique' : 'Difficulté ${spell.difficulty}',
                    if (owned) Strings.owned,
                  ].join(' · '),
                ),
                onTap: () => Navigator.pop(context, spell.id),
              );
            },
          ),
      ],
    ),
  );
}

/// « Le gars a du talent » (F10) : nom du nouveau Héros et choix de ses
/// listes de compétences.
Future<({String name, List<String> lists})?> askPromotion(
  BuildContext context, {
  required RulesCatalog catalog,
  required WarbandDef def,
  required List<String> offered,
  required int count,
  required bool immediateAdvance,
}) => showDialog(
  context: context,
  builder: (_) =>
      _PromotionDialog(catalog: catalog, def: def, offered: offered, count: count, immediateAdvance: immediateAdvance),
);

class _PromotionDialog extends StatefulWidget {
  const _PromotionDialog({
    required this.catalog,
    required this.def,
    required this.offered,
    required this.count,
    required this.immediateAdvance,
  });
  final RulesCatalog catalog;
  final WarbandDef def;
  final List<String> offered;
  final int count;
  final bool immediateAdvance;

  @override
  State<_PromotionDialog> createState() => _PromotionDialogState();
}

class _PromotionDialogState extends State<_PromotionDialog> {
  final _name = TextEditingController();
  final _lists = <String>[];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final full = _lists.length >= widget.count;
    return AlertDialog(
      title: const Text(Strings.ladsGotTalent),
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
            const SizedBox(height: 16),
            Text(Strings.chooseLists(widget.count)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final id in widget.offered)
                  FilterChip(
                    label: Text(widget.catalog.skillList(widget.def, id)?.name ?? id),
                    selected: _lists.contains(id),
                    onSelected: _lists.contains(id) || !full
                        ? (on) => setState(() => on ? _lists.add(id) : _lists.remove(id))
                        : null,
                  ),
              ],
            ),
            // progression.json > ladsGotTalent.immediateHeroAdvance.
            if (widget.immediateAdvance) ...[
              const SizedBox(height: 16),
              const Text(
                'Le nouveau Héros fait aussitôt un jet sur la table de progression des Héros : '
                'saisissez le résultat sur sa fiche.',
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text(Strings.cancel)),
        FilledButton(
          onPressed: full ? () => Navigator.pop(context, (name: _name.text.trim(), lists: [..._lists])) : null,
          child: const Text(Strings.promote),
        ),
      ],
    );
  }
}

/// Sort de départ (V2-1) : le joueur lance son D6 et choisit le sort obtenu.
/// Enregistré sans XP, rattaché à la partie en cours s'il y en a une.
Future<void> chooseStartingSpell(
  BuildContext context,
  WidgetRef ref, {
  required String warbandId,
  required ProgressionEngine engine,
  required RulesCatalog catalog,
  required WarbandState state,
  required WarriorState warrior,
  required WarriorDef type,
  CampaignGame? game,
}) async {
  final spellId = await pickSpell(
    context,
    engine: engine,
    state: state,
    warrior: warrior,
    title: Strings.startingSpell,
  );
  if (spellId == null || !context.mounted) return;
  await runProgression(
    context,
    ref,
    warbandId,
    AddStartingSpell(warriorId: warrior.id, spellId: spellId, date: game?.date ?? DateTime.now(), gameId: game?.id),
    '${Strings.startingSpell} : ${spellName(catalog, type, spellId)}',
  );
}
