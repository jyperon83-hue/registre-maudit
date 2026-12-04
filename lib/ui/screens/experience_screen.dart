import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/rules/rules_providers.dart';
import '../../domain/engine/progression_actions.dart';
import '../../domain/models/warband/warband_state.dart';
import '../../l10n/strings.dart';
import '../state/warband_editor.dart';
import '../widgets/editor_actions.dart';

/// Saisie de l'expérience après une partie (F08).
///
/// Livre de règles : +1 XP pour chaque survivant, plus les XP du scénario. Le
/// joueur saisit le total gagné ; +1 de survie est proposé par défaut. Les
/// seuils de progression ne sont pas détectés (SPEC §2.3). Le rattachement à
/// une partie de campagne arrive avec le lot L4.
class ExperienceScreen extends ConsumerStatefulWidget {
  const ExperienceScreen({super.key, required this.warbandId});

  final String warbandId;

  @override
  ConsumerState<ExperienceScreen> createState() => _ExperienceScreenState();
}

class _ExperienceScreenState extends ConsumerState<ExperienceScreen> {
  /// XP saisis par guerrier (initialisés à l'XP de survie).
  final _gains = <String, int>{};
  DateTime _date = DateUtils.dateOnly(DateTime.now());

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(warbandEditorProvider(widget.warbandId)).requireValue.state;
    final def = ref.watch(rulesCatalogProvider).requireValue.warband(state.typeId)!;
    final engine = ref.watch(progressionEngineProvider);
    final theme = Theme.of(context);

    Widget line(WarriorState w) {
      final type = def.warrior(w.typeId)!;
      final title = [if (!state.isHero(w.id)) '${w.size} ×', w.name.isEmpty ? type.name : w.name].join(' ');
      if (!type.gainsXp) {
        return ListTile(enabled: false, title: Text(title), subtitle: const Text(Strings.noExperienceGain));
      }
      final gain = _gains.putIfAbsent(w.id, () => engine.survivalXp);
      return ListTile(
        title: Text(title),
        subtitle: Text('${Strings.xp(w.totalXp)} → ${Strings.xp(w.totalXp + gain)}'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Moins',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: gain > 0 ? () => setState(() => _gains[w.id] = gain - 1) : null,
            ),
            SizedBox(
              width: 32,
              child: Text('+$gain', textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
            ),
            IconButton(
              tooltip: 'Plus',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () => setState(() => _gains[w.id] = gain + 1),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text(Strings.recordExperience)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 88),
        children: [
          Padding(padding: const EdgeInsets.all(16), child: Text(Strings.experienceIntro)),
          ListTile(
            leading: const Icon(Icons.event),
            title: const Text(Strings.gameDate),
            subtitle: Text(Strings.date(_date)),
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (picked != null) setState(() => _date = picked);
            },
          ),
          const Divider(),
          for (final w in state.heroes) line(w),
          if (state.henchmen.isNotEmpty) const Divider(),
          for (final w in state.henchmen) line(w),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.check),
        label: const Text(Strings.save),
        onPressed: () async {
          // Seuls les guerriers encore présents comptent.
          final gains = {
            for (final e in _gains.entries)
              if (state.warrior(e.key) != null) e.key: e.value,
          };
          final done = await runProgression(
            context,
            ref,
            widget.warbandId,
            RecordExperience(gains: gains, date: _date),
            Strings.experienceSaved(Strings.date(_date)),
          );
          if (done && context.mounted) Navigator.pop(context);
        },
      ),
    );
  }
}
