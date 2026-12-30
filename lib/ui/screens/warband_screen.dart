import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/db_providers.dart';
import '../../data/db/warband_repository.dart';
import '../../data/rules/rules_providers.dart';
import '../../domain/models/campaign/campaign.dart';
import '../../domain/models/rules/warband_def.dart';
import '../../domain/models/warband/advance.dart';
import '../../domain/models/warband/warband_state.dart';
import '../../l10n/strings.dart';
import '../state/settings.dart';
import '../state/warband_editor.dart';
import '../widgets/delete_warband.dart';
import '../widgets/dialogs.dart';
import '../widgets/editor_actions.dart';
import '../widgets/item_rules.dart';
import '../widgets/skill_hint.dart';
import 'experience_screen.dart';
import 'free_games_screen.dart';
import 'post_battle_screen.dart';
import 'treasury_screen.dart';
import 'progression_dialogs.dart';
import 'hire_sword_screen.dart';
import 'recruit_screen.dart';
import '../export/warband_pdf.dart';
import '../state/campaigns.dart';
import '../state/export.dart';
import '../widgets/backup_flow.dart';
import 'warband_history_screen.dart';
import 'warrior_screen.dart';

/// Feuille de bande : résumé, validation en temps réel (F06), Héros et
/// groupes d'hommes de main (F03, F04).
///
/// Avec [snapshot], la feuille montre la bande telle qu'elle était à ce
/// moment de la campagne (F16), en lecture seule.
class WarbandScreen extends ConsumerWidget {
  const WarbandScreen({super.key, required this.warbandId, this.snapshot, this.remote});

  final String warbandId;

  /// Instantané à consulter ; `null` pour l'état courant, modifiable.
  final WarbandSnapshot? snapshot;

  /// Lot D : bande d'un autre joueur d'une campagne partagée, en lecture
  /// seule.
  final StoredWarband? remote;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (remote case final r?) {
      return _WarbandView(
        warbandId: warbandId,
        data: EditorState(state: r.state),
        owner: r.owner ?? '',
      );
    }
    if (snapshot case final s?) {
      return _WarbandView(
        warbandId: warbandId,
        data: EditorState(state: s.state),
        snapshot: s,
      );
    }
    final editor = ref.watch(warbandEditorProvider(warbandId));
    // Les parties doivent être chargées pour rattacher les saisies à la partie
    // en cours.
    if (!ref.watch(allGamesProvider).hasValue) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return editor.when(
      loading: () => Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => Scaffold(
        appBar: AppBar(),
        body: Center(child: Text('$error')),
      ),
      data: (data) {
        // Dernière bande ouverte : raccourci « Reprendre » de l'accueil.
        Future.microtask(() {
          if (context.mounted) ref.read(settingsProvider.notifier).setLastWarband(warbandId);
        });
        return _WarbandView(warbandId: warbandId, data: data);
      },
    );
  }
}

class _WarbandView extends ConsumerWidget {
  const _WarbandView({required this.warbandId, required this.data, this.snapshot, this.owner});

  final String warbandId;
  final EditorState data;
  final WarbandSnapshot? snapshot;

  /// Lot D : propriétaire d'une bande reçue (lecture seule).
  final String? owner;

  /// Campagne de l'instantané, ou campagne actuelle de la bande, pour
  /// l'en-tête du PDF.
  String? _campaignName(WidgetRef ref, WarbandSnapshot? snapshot) {
    final id =
        snapshot?.campaignId ??
        ref.read(warbandListProvider).value?.where((w) => w.id == warbandId).firstOrNull?.campaignId;
    final campaigns = ref.read(campaignListProvider).value ?? const [];
    return campaigns.where((c) => c.campaign.id == id).firstOrNull?.campaign.name;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final engine = ref.watch(creationEngineProvider);
    final def = ref.watch(rulesCatalogProvider).requireValue.warband(data.state.typeId)!;
    final state = data.state;
    final violations = engine.validate(state);
    final theme = Theme.of(context);
    final snapshot = this.snapshot;
    final readOnly = snapshot != null || owner != null;
    final game = readOnly ? null : ref.watch(openGameProvider(warbandId));

    return Scaffold(
      appBar: AppBar(
        title: Text(state.name),
        actions: [
          if (!readOnly) ...[
            IconButton(
              tooltip: Strings.warbandHistory,
              icon: const Icon(Icons.history),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => WarbandHistoryScreen(warbandId: warbandId)),
              ),
            ),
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
          // Partage (F18, F19, simplifié en V2-1) : un bouton, deux choix. Un
          // instantané se partage en PDF seulement : le fichier de bande porte
          // sur son état courant.
          IconButton(
            tooltip: Strings.share,
            icon: const Icon(Icons.share),
            onPressed: () async {
              final choice = await showModalBottomSheet<String>(
                context: context,
                builder: (context) => SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListTile(title: Text(Strings.shareTitle, style: Theme.of(context).textTheme.titleMedium)),
                      ListTile(
                        leading: const Icon(Icons.picture_as_pdf_outlined),
                        title: const Text(Strings.exportPdf),
                        subtitle: const Text(Strings.exportPdfHint),
                        onTap: () => Navigator.pop(context, 'pdf'),
                      ),
                      if (!readOnly)
                        ListTile(
                          leading: const Icon(Icons.file_present_outlined),
                          title: const Text(Strings.exportWarband),
                          subtitle: const Text(Strings.exportWarbandHint),
                          onTap: () => Navigator.pop(context, 'backup'),
                        ),
                    ],
                  ),
                ),
              );
              if (choice == null || !context.mounted) return;
              await runExport(context, () async {
                final export = ref.read(exportActionsProvider);
                if (choice == 'backup') return export.exportWarband(warbandId);
                await export.sharePdf(
                  WarbandSheet(
                    state: state,
                    date: snapshot?.date ?? DateTime.now(),
                    rating: snapshot?.rating,
                    gameNumber: snapshot?.gameNumber,
                    campaignName: _campaignName(ref, snapshot),
                  ),
                );
              });
            },
          ),
          // Retours de test : suppression aussi depuis la feuille (en plus de
          // l'appui long sur la liste des bandes).
          if (!readOnly)
            PopupMenuButton<String>(
              key: const Key('warbandMenu'),
              onSelected: (_) {
                final stored = ref.read(warbandListProvider).value?.where((w) => w.id == warbandId).firstOrNull;
                confirmDeleteWarband(
                  context,
                  ref,
                  warbandId: warbandId,
                  name: state.name,
                  campaignId: stored?.campaignId,
                  beforeDelete: () => Navigator.pop(context),
                );
              },
              itemBuilder: (_) => const [PopupMenuItem(value: 'delete', child: Text(Strings.deleteWarband))],
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (owner case final owner?)
            Card(
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              color: theme.colorScheme.secondaryContainer,
              child: ListTile(leading: const Icon(Icons.wifi_tethering), title: Text(Strings.ownedBy(owner))),
            ),
          if (snapshot != null)
            Card(
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              color: theme.colorScheme.tertiaryContainer,
              child: ListTile(
                leading: const Icon(Icons.lock_clock),
                title: Text(Strings.snapshotTitle(snapshot.gameNumber)),
                subtitle: Text('${Strings.date(snapshot.date)} · ${Strings.readOnly}'),
              ),
            ),
          if (game != null)
            Card(
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              color: theme.colorScheme.tertiaryContainer,
              child: ListTile(
                leading: const Icon(Icons.flag),
                title: Text('${Strings.gameNumber(game.number)} ${Strings.inProgress}'),
                subtitle: Text(Strings.linkedToGame(game.number)),
              ),
            ),
          // Après la partie (V2-4), pendant la partie en cours.
          if (game != null)
            Card(
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: ListTile(
                leading: const Icon(Icons.healing_outlined),
                title: const Text(Strings.postBattle),
                subtitle: const Text(Strings.openPostBattle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => PostBattleScreen(warbandId: warbandId)),
                ),
              ),
            ),
          // Sorts de départ à tirer avant la première partie du lanceur
          // (V2-1, SPEC §6.3).
          if (game != null)
            for (final w in state.activeHeroes)
              if (ref.watch(progressionEngineProvider).missingStartingSpells(state, w) case final n when n > 0)
                Card(
                  margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  color: theme.colorScheme.secondaryContainer,
                  child: ListTile(
                    leading: const Icon(Icons.auto_awesome),
                    title: Text(
                      Strings.startingSpellsToChoose(w.name.isEmpty ? def.warrior(w.typeId)!.name : w.name, n),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => chooseStartingSpell(
                      context,
                      ref,
                      warbandId: warbandId,
                      engine: ref.read(progressionEngineProvider),
                      catalog: ref.read(rulesCatalogProvider).requireValue,
                      state: state,
                      warrior: w,
                      type: def.warrior(w.typeId)!,
                      game: game,
                    ),
                  ),
                ),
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
                      // Campagne commencée (V2-3) : le trésor vient du journal
                      // d'or, le budget de départ ne compte plus.
                      _Stat(
                        Strings.treasury,
                        state.started
                            ? Strings.co(engine.treasury(state))
                            : '${Strings.co(engine.treasury(state))} / ${state.startingGold}',
                      ),
                      _Stat(Strings.rating, '${snapshot?.rating ?? engine.rating(state)}'),
                      _Stat(Strings.models, '${engine.modelCount(state)} / ${engine.maxWarriors(state)}'),
                      _Stat(Strings.heroes, '${state.activeHeroes.length} / 6'),
                      // Après-partie (V2-4) : malepierre gardée et objets en
                      // réserve, visibles sans ouvrir le trésor.
                      if (state.wyrdstone > 0) _Stat(Strings.wyrdstone, Strings.shards(state.wyrdstone)),
                      if (state.stash.isNotEmpty) _Stat(Strings.stash, Strings.stashCount(state.stash.length)),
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
          if (!readOnly)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: FilledButton.tonalIcon(
                icon: const Icon(Icons.military_tech_outlined),
                label: const Text(Strings.recordExperience),
                onPressed: state.activeWarriors.isEmpty
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(builder: (_) => ExperienceScreen(warbandId: warbandId)),
                      ),
              ),
            ),
          // Parties libres (V2-1) : notées, sans effet sur la bande.
          if (!readOnly)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.sports_esports_outlined),
                label: Text(Strings.freeGamesCount(ref.watch(freeGamesProvider(warbandId)).value?.length ?? 0)),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => FreeGamesScreen(warbandId: warbandId, warbandName: state.name),
                  ),
                ),
              ),
            ),
          // Trésor et réserve (V2-3).
          if (!readOnly)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.savings_outlined),
                label: Text(
                  state.stash.isEmpty
                      ? Strings.treasuryAndStash
                      : '${Strings.treasuryAndStash} (${state.stash.length})',
                ),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => TreasuryScreen(warbandId: warbandId)),
                ),
              ),
            ),
          _Section(
            title: Strings.heroes,
            empty: Strings.noHero,
            warriors: state.activeHeroes,
            warbandId: warbandId,
            def: def,
            data: data,
            buttonLabel: Strings.recruitHero,
            heroes: true,
            frozen: readOnly ? state : null,
          ),
          _Section(
            title: Strings.henchmen,
            empty: Strings.noHenchmen,
            warriors: state.henchmen.where((w) => !w.isRetired).toList(),
            warbandId: warbandId,
            def: def,
            data: data,
            buttonLabel: Strings.recruitHenchmen,
            heroes: false,
            frozen: readOnly ? state : null,
          ),
          // Francs-tireurs (lot B) : hors des limites de la bande.
          _Section(
            title: Strings.hiredSwords,
            empty: Strings.noHiredSword,
            warriors: state.activeHiredSwords,
            warbandId: warbandId,
            def: def,
            data: data,
            buttonLabel: Strings.hireSword,
            heroes: null,
            hire: true,
            frozen: readOnly ? state : null,
          ),
          // Morts et renvoyés (F07) : leur fiche reste consultable.
          if ([...state.allWarriors, ...state.hiredSwords].any((w) => w.isRetired))
            _Section(
              title: Strings.retiredSection,
              empty: '',
              warriors: [...state.allWarriors, ...state.hiredSwords].where((w) => w.isRetired).toList(),
              warbandId: warbandId,
              def: def,
              data: data,
              buttonLabel: null,
              heroes: null,
              frozen: readOnly ? state : null,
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
    this.hire = false,
    this.frozen,
  });

  final String title;
  final String empty;
  final List<WarriorState> warriors;
  final String warbandId;
  final WarbandDef def;
  final EditorState data;

  /// `null` : pas de bouton de recrutement (section des retirés).
  final String? buttonLabel;

  /// `null` : section mêlant Héros et groupes (retirés), ou francs-tireurs.
  final bool? heroes;

  /// Section des francs-tireurs : le bouton ouvre l'écran d'engagement.
  final bool hire;

  /// État figé (instantané) : lecture seule.
  final WarbandState? frozen;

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
              final hired = data.state.isHiredSword(w.id);
              final group = !data.state.isHero(w.id) && !hired;
              // Un groupe compte ses membres actifs ; ses retirés sont
              // signalés à part (leur coût reste dans le total).
              final size = !group ? '' : '${w.isRetired ? w.size : w.activeSize} × ';
              final kind = [
                if (w.name.isNotEmpty || group) '$size${type.name}',
                if (hired) Strings.hiredSword,
                if (type.gainsXp) Strings.xp(w.totalXp),
                if (w.retiredCount > 0 && !w.isRetired) Strings.retiredMembers(w.retiredCount),
                if (w.isRetired) _retiredLabel(w),
              ].join(' · ');
              return ListTile(
                title: Text(w.name.isEmpty ? type.name : w.name),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (kind.isNotEmpty) Text(kind),
                    // Équipement, avec ses règles spéciales au « ? ».
                    if (w.equipment.isNotEmpty)
                      Wrap(spacing: 12, children: [for (final i in w.equipment) ownedItemHint(catalog, i)]),
                    // Compétences, avec leur effet au « ? » (retours de test).
                    if (w.skills.isNotEmpty)
                      Wrap(
                        spacing: 12,
                        children: [
                          for (final skill in w.skills)
                            if (findSkill(catalog, def, skill.listId, skill.skillId) case final known?)
                              SkillHint(name: known.name, effect: [known.effect, ?known.restriction].join('\n')),
                        ],
                      ),
                  ],
                ),
                trailing: Text(Strings.co(engine.warriorCost(data.state, w))),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => WarriorScreen(warbandId: warbandId, warriorId: w.id, frozen: frozen),
                  ),
                ),
              );
            },
          ),
        if (frozen == null && buttonLabel != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.person_add_alt),
              label: Text(buttonLabel!),
              onPressed: () async {
                final label = await Navigator.push<String>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => hire
                        ? HireSwordScreen(warbandId: warbandId)
                        : RecruitScreen(warbandId: warbandId, heroes: heroes!),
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

/// Motif(s) du retrait d'un guerrier, ex. « Mort » ou « Mort, Renvoyé ».
String _retiredLabel(WarriorState w) =>
    w.advances.whereType<Retirement>().map((a) => a.reason.label).toSet().join(', ');
