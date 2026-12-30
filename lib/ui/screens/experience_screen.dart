import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/rules/rules_providers.dart';
import '../../domain/engine/progression_actions.dart';
import '../../domain/models/warband/advance.dart';
import '../../domain/models/warband/warband_state.dart';
import '../../l10n/strings.dart';
import '../state/campaigns.dart';
import '../state/warband_editor.dart';
import '../widgets/editor_actions.dart';

/// Saisie de l'expérience après une partie (F08).
///
/// Livre de règles : +1 XP pour chaque survivant, plus les XP du scénario. Le
/// joueur saisit le total gagné ; +1 de survie est proposé par défaut. Les
/// seuils de progression ne sont pas détectés (SPEC §2.3). Si la bande est
/// engagée dans une partie de campagne en cours, la saisie y est rattachée,
/// à la date de la partie (F08, F15).
class ExperienceScreen extends ConsumerStatefulWidget {
  const ExperienceScreen({super.key, required this.warbandId, this.embedded = false, this.onSaved});

  final String warbandId;

  /// Dans une page de l'assistant d'après-partie : sans barre de titre, le
  /// bouton d'enregistrement en bas de la liste, [onSaved] au lieu de fermer.
  final bool embedded;
  final VoidCallback? onSaved;

  @override
  ConsumerState<ExperienceScreen> createState() => _ExperienceScreenState();
}

class _ExperienceScreenState extends ConsumerState<ExperienceScreen> {
  /// XP saisis par guerrier (initialisés à l'XP de survie).
  final _gains = <String, int>{};
  DateTime _date = DateUtils.dateOnly(DateTime.now());

  @override
  Widget build(BuildContext context) {
    final editor = ref.watch(warbandEditorProvider(widget.warbandId));
    if (!editor.hasValue || !ref.watch(allGamesProvider).hasValue) {
      if (widget.embedded) return const Center(child: CircularProgressIndicator());
      return Scaffold(
        appBar: AppBar(title: const Text(Strings.recordExperience)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final state = editor.requireValue.state;
    final def = ref.watch(rulesCatalogProvider).requireValue.warband(state.typeId)!;
    final engine = ref.watch(progressionEngineProvider);
    final game = ref.watch(openGameProvider(widget.warbandId));
    final date = game?.date ?? _date;
    final alreadyEntered =
        game != null &&
        [
          ...state.allWarriors,
          ...state.hiredSwords,
        ].any((w) => w.advances.any((a) => a is ExperienceGain && a.gameId == game.id));
    final theme = Theme.of(context);

    Widget line(WarriorState w) {
      final type = def.warrior(w.typeId)!;
      final title = [
        if (!state.advancesAsHero(w.id)) '${w.activeSize} ×',
        w.name.isEmpty ? type.name : w.name,
      ].join(' ');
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

    Future<void> save() async {
      // Seuls les guerriers encore présents comptent.
      final gains = {
        for (final e in _gains.entries)
          if (state.warrior(e.key) != null) e.key: e.value,
      };
      final done = await runProgression(
        context,
        ref,
        widget.warbandId,
        RecordExperience(gains: gains, date: date, gameId: game?.id),
        game == null ? Strings.experienceSaved(Strings.date(date)) : Strings.experienceForGame(game.number),
      );
      if (!done || !context.mounted) return;
      if (widget.embedded) {
        setState(_gains.clear);
        widget.onSaved?.call();
      } else {
        Navigator.pop(context);
      }
    }

    final list = ListView(
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        Padding(padding: const EdgeInsets.all(16), child: Text(Strings.experienceIntro)),
        if (game != null)
          ListTile(
            leading: const Icon(Icons.flag_outlined),
            title: Text(Strings.gameNumber(game.number)),
            subtitle: Text(Strings.date(game.date)),
          )
        else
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
        // Saisie déjà faite pour cette partie : la rappeler, pour éviter
        // un doublon.
        if (game != null && alreadyEntered)
          const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 0), child: Text(Strings.xpAlreadyEntered)),
        const Divider(),
        // Les guerriers morts ou renvoyés ne gagnent plus d'expérience.
        for (final w in state.activeHeroes) line(w),
        if (state.henchmen.any((w) => !w.isRetired)) const Divider(),
        for (final w in state.henchmen.where((w) => !w.isRetired)) line(w),
        // Francs-tireurs (lot B) : expérience comme les hommes de main.
        if (state.activeHiredSwords.isNotEmpty) const Divider(),
        for (final w in state.activeHiredSwords) line(w),
        if (widget.embedded)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: FilledButton.icon(icon: const Icon(Icons.check), label: const Text(Strings.save), onPressed: save),
          ),
      ],
    );
    if (widget.embedded) return list;
    return Scaffold(
      appBar: AppBar(title: const Text(Strings.recordExperience)),
      body: list,
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.check),
        label: const Text(Strings.save),
        onPressed: save,
      ),
    );
  }
}
