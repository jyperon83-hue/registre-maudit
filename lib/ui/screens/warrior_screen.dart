import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/ids.dart';
import '../../data/rules/rules_providers.dart';
import '../../domain/engine/creation_actions.dart';
import '../../domain/engine/creation_engine.dart';
import '../../domain/engine/progression_actions.dart';
import '../../domain/engine/progression_engine.dart';
import '../../domain/models/rules/rules_catalog.dart';
import '../../domain/models/rules/stat.dart';
import '../../domain/models/rules/warband_def.dart';
import '../../domain/models/warband/advance.dart';
import '../../domain/models/warband/warband_state.dart';
import '../../l10n/strings.dart';
import '../../domain/models/campaign/campaign.dart';
import '../state/campaigns.dart';
import '../state/warband_editor.dart';
import '../widgets/custom_item_dialog.dart';
import '../widgets/advance_text.dart';
import '../widgets/dialogs.dart';
import '../widgets/editor_actions.dart';
import '../widgets/trading_dialogs.dart';
import '../widgets/hired_sword_details.dart';
import '../widgets/item_rules.dart';
import 'equipment_screen.dart';
import 'progression_dialogs.dart';

/// Fiche guerrier (F07) : profil courant, XP, équipement, options,
/// compétences, sorts, règles spéciales, statut. Pour un groupe : effectif
/// (F04). Saisie de la progression (F08 à F11) et historique (F13).
///
/// Avec [frozen], la fiche montre le guerrier dans un instantané de la bande
/// (F16), en lecture seule.
class WarriorScreen extends ConsumerWidget {
  const WarriorScreen({super.key, required this.warbandId, required this.warriorId, this.frozen});

  final String warbandId;
  final String warriorId;

  /// État figé de la bande (instantané) : aucune modification possible.
  final WarbandState? frozen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final frozen = this.frozen;
    final readOnly = frozen != null;
    final state = frozen ?? ref.watch(warbandEditorProvider(warbandId)).requireValue.state;
    // Partie en cours où la bande est engagée : les saisies y sont rattachées.
    final game = readOnly ? null : ref.watch(openGameProvider(warbandId));
    final gameNumbers = {for (final g in ref.watch(allGamesProvider).value ?? const <CampaignGame>[]) g.id: g.number};
    final catalog = ref.watch(rulesCatalogProvider).requireValue;
    final engine = ref.watch(creationEngineProvider);
    final progression = ref.watch(progressionEngineProvider);
    final w = state.warrior(warriorId);
    // Le guerrier a pu disparaître (renvoyé, ou recrutement annulé).
    if (w == null) return Scaffold(appBar: AppBar());

    final def = catalog.warband(state.typeId)!;
    final type = def.warrior(w.typeId)!;
    // Un homme de main promu (« Le gars a du talent ») est rangé parmi les
    // Héros, avec son type d'origine.
    final isHero = state.isHero(w.id);
    // Franc-tireur (lot B) : fiche de common/hired_swords.json.
    final hired = state.isHiredSword(w.id);
    final hs = hired ? catalog.hiredSwords[w.typeId] : null;
    final skillLists = progression.allowedSkillLists(state, w);
    final spellList = progression.spellList(state, w);
    final theme = Theme.of(context);
    final title = w.name.isEmpty ? type.name : w.name;
    final modelCost = engine.modelCost(def, w);
    // Un guerrier retiré (mort ou renvoyé) ne se modifie plus : seule la
    // réintégration est possible.
    final editable = !readOnly && !w.isRetired;

    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(text, style: theme.textTheme.titleMedium),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (!readOnly) ...[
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
            // Annuler le recrutement rend l'or : impossible une fois des
            // figurines retirées (leur or est perdu) ou la campagne commencée
            // (V2-3).
            if (w.retiredCount == 0 && !state.started)
              IconButton(
                tooltip: Strings.dismiss,
                icon: const Icon(Icons.person_remove_outlined),
                onPressed: () => _dismiss(context, ref, engine, state, w, title),
              ),
          ],
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          ListTile(
            title: Text(type.name),
            subtitle: Text(
              [
                if (hired)
                  Strings.hiredSword
                else if (!isHero)
                  'Homme de main'
                else if (w.promotion != null)
                  Strings.promotedHero
                else
                  type.isLeader ? 'Héros · Chef' : 'Héros',
                '${Strings.status} : ${_statusLabel(w, isHero)}',
              ].join(' · '),
            ),
            trailing: Text(
              hired
                  ? Strings.co(engine.warriorCost(state, w))
                  : w.size > 1
                  ? '${Strings.co(modelCost)} × ${w.size}\n= ${Strings.co(modelCost * w.size)}'
                  : Strings.co(modelCost),
              textAlign: TextAlign.end,
            ),
          ),

          // Statut (F07, SPEC §2.5) : retirer de la bande (mort ou renvoyé),
          // ou réintégrer pour corriger une erreur.
          if (!readOnly && (!w.isRetired || w.retiredCount > 0))
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (!w.isRetired)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.heart_broken_outlined),
                      label: const Text(Strings.retire),
                      onPressed: () => _retire(context, ref, state, w, title, isHero, game),
                    ),
                  if (w.retiredCount > 0)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.restore),
                      label: const Text(Strings.reinstate),
                      onPressed: () => _reinstate(context, ref, w, title),
                    ),
                ],
              ),
            ),

          // Profil courant : profil de base + gains saisis (SPEC §5.4).
          header(Strings.profile),
          _ProfileTable(type: type, engine: progression, state: state, warrior: w),
          ListTile(
            title: const Text(Strings.experience),
            trailing: Text(Strings.xp(w.totalXp), style: theme.textTheme.titleMedium),
            subtitle: type.gainsXp ? null : const Text(Strings.noExperienceGain),
          ),

          // Saisie de la progression (F08 à F11) : le joueur saisit le
          // résultat de ses propres dés.
          if (type.gainsXp && editable) ...[
            header(Strings.progression),
            if (game != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(Strings.linkedToGame(game.number), style: theme.textTheme.bodySmall),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text(Strings.addXp),
                    onPressed: () => _addXp(context, ref, progression, w, game),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.trending_up),
                    label: const Text(Strings.statGain),
                    onPressed: () => _addStat(context, ref, progression, state, w, type, game),
                  ),
                  if (skillLists.isNotEmpty)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.school_outlined),
                      label: const Text(Strings.addSkill),
                      onPressed: () => _addSkill(context, ref, progression, catalog, def, state, w, skillLists, game),
                    ),
                  if (spellList != null)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text(Strings.addSpell),
                      onPressed: () => _addSpell(context, ref, progression, catalog, state, w, type, game),
                    ),
                  if (!isHero && type.canBecomeHero)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.star_outline),
                      label: const Text(Strings.ladsGotTalent),
                      onPressed: () => _promote(context, ref, progression, catalog, def, state, w, type, game),
                    ),
                ],
              ),
            ),
          ],

          if (!isHero && !hired) ...[
            header(Strings.groupSize),
            if (!editable)
              ListTile(
                title: Text('${w.activeSize}'),
                subtitle: w.retiredCount > 0 ? Text(Strings.retiredMembers(w.retiredCount)) : null,
              )
            else
              _GroupSize(warbandId: warbandId, warrior: w, type: type),
          ],

          // Fiche du franc-tireur : prix, équipement fourni, compétences,
          // règles, montures, bandes autorisées et source.
          if (hs != null) ...[
            header(Strings.hiredSword),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: HiredSwordDetails(catalog: catalog, hs: hs, showProfile: false),
            ),
          ],

          header(Strings.equipment),
          if (type.equipmentList == null && !hired)
            const ListTile(title: Text(Strings.noEquipmentAllowed))
          else ...[
            if (w.equipment.isEmpty) const ListTile(title: Text(Strings.noEquipment)),
            for (final (index, owned) in w.equipment.indexed)
              ListTile(
                title: Text(_itemLabel(catalog, owned)),
                // Règles spéciales, avec leur description au « ? ».
                subtitle: owned.isCustom
                    ? Text([Strings.customItem, ?owned.note].join(' · '))
                    : (catalog.equipment[owned.item]?.rules.isEmpty ?? true)
                    ? null
                    : ItemRules(catalog: catalog, item: catalog.equipment[owned.item]!),
                trailing: !editable
                    ? null
                    : IconButton(
                        tooltip: 'Retirer',
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: () => _removeItem(context, ref, engine, state, w, index, _itemLabel(catalog, owned)),
                      ),
              ),
            // Livre de règles, « Hired Swords » : pas d'achat d'équipement
            // pour un franc-tireur.
            if (editable && !hired)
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
            if (editable)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: const Text(Strings.addCustomItem),
                  onPressed: () => addCustomItem(context, ref, warbandId, warriorId: w.id),
                ),
              ),
          ],

          if (type.options case final opts?) ...[
            header('${Strings.options} : ${def.purchasableOptions[opts.list]!.name}'),
            for (final id in w.options)
              ListTile(
                title: Text(def.purchasableOptions[opts.list]!.items.firstWhere((o) => o.id == id).name),
                subtitle: Text(def.purchasableOptions[opts.list]!.items.firstWhere((o) => o.id == id).effect),
                // Campagne commencée : une option achetée ne se rend plus.
                trailing: !editable || state.started
                    ? null
                    : IconButton(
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
            if (editable)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text(Strings.addOption),
                  onPressed: () => _addOption(context, ref, engine, state, def, w, opts),
                ),
              ),
          ],

          if (isHero || hired) ...[
            header(Strings.skills),
            if (w.skills.isEmpty) const ListTile(title: Text(Strings.noSkill)),
            for (final skill in w.skills)
              ListTile(
                title: Text(skillName(catalog, def, skill.listId, skill.skillId)),
                subtitle: Text(
                  catalog
                          .skillList(def, skill.listId)
                          ?.skills
                          .where((s) => s.id == skill.skillId)
                          .firstOrNull
                          ?.effect ??
                      '',
                ),
              ),
            if (skillLists.isNotEmpty)
              ListTile(
                title: const Text(Strings.skillLists),
                subtitle: Text(skillLists.map((id) => catalog.skillList(def, id)?.name ?? id).join(', ')),
              ),
            if (spellList != null) ...[
              header('${Strings.spells} : ${spellList.name}'),
              if (w.spells.isEmpty) const ListTile(title: Text(Strings.noSpell)),
              // Sorts de départ (V2-1) : demandés à la première partie, mais
              // saisissables dès le recrutement.
              if (editable && progression.missingStartingSpells(state, w) > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: FilledButton.tonalIcon(
                    icon: const Icon(Icons.auto_awesome),
                    label: Text('${Strings.chooseStartingSpell} (${progression.missingStartingSpells(state, w)})'),
                    onPressed: () => chooseStartingSpell(
                      context,
                      ref,
                      warbandId: warbandId,
                      engine: progression,
                      catalog: catalog,
                      state: state,
                      warrior: w,
                      type: type,
                      game: game,
                    ),
                  ),
                ),
              for (final spell in w.spells)
                if (spellList.spells.where((s) => s.id == spell.spellId).firstOrNull case final known?)
                  ListTile(
                    title: Text(known.name),
                    subtitle: Text(
                      [
                        known.difficulty == null ? 'Automatique' : 'Difficulté ${known.difficulty}',
                        if (spell.starting) Strings.startingSpell,
                      ].join(' · '),
                    ),
                  ),
            ],
          ],

          if (type.specialRules.isNotEmpty && !hired) ...[
            header(Strings.specialRules),
            for (final rule in type.specialRules) ListTile(title: Text(rule.name), subtitle: Text(rule.effect)),
          ],
          if (type.notes case final notes? when !hired) ...[header(Strings.notes), ListTile(title: Text(notes))],

          // Historique de progression (F13), le plus récent d'abord. La
          // dernière opération s'annule depuis la feuille de bande.
          header(Strings.history),
          if (w.advances.isEmpty) const ListTile(title: Text(Strings.noHistory)),
          for (final advance in w.advances.reversed)
            ListTile(
              dense: true,
              leading: Text(Strings.date(advance.date)),
              title: Text(describeAdvance(catalog, def, type, advance)),
              subtitle: switch (gameNumbers[advance.gameId]) {
                final n? => Text(Strings.gameNumber(n)),
                null => null,
              },
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Saisie de la progression (F08 à F11)
  // ---------------------------------------------------------------------------

  /// Date et partie d'une saisie : celles de la partie en cours, sinon
  /// aujourd'hui, hors partie.
  static ({DateTime date, String? gameId}) _when(CampaignGame? game) =>
      (date: game?.date ?? DateTime.now(), gameId: game?.id);

  Future<void> _addXp(
    BuildContext context,
    WidgetRef ref,
    ProgressionEngine engine,
    WarriorState w,
    CampaignGame? game,
  ) async {
    final xp = await askXp(context, initial: engine.survivalXp);
    if (xp == null || !context.mounted) return;
    await runProgression(
      context,
      ref,
      warbandId,
      RecordExperience(gains: {w.id: xp}, date: _when(game).date, gameId: game?.id),
      '+${Strings.xp(xp)}',
    );
  }

  Future<void> _addStat(
    BuildContext context,
    WidgetRef ref,
    ProgressionEngine engine,
    WarbandState state,
    WarriorState w,
    WarriorDef type,
    CampaignGame? game,
  ) async {
    final chosen = await askStatGain(context, engine: engine, state: state, warrior: w, type: type);
    if (chosen == null || !context.mounted) return;
    final action = AddStatGain(
      warriorId: w.id,
      stat: chosen.stat,
      value: chosen.value,
      date: _when(game).date,
      gameId: game?.id,
    );
    await runProgression(context, ref, warbandId, action, '+${action.value} ${action.stat.label}');
  }

  Future<void> _addSkill(
    BuildContext context,
    WidgetRef ref,
    ProgressionEngine engine,
    RulesCatalog catalog,
    WarbandDef def,
    WarbandState state,
    WarriorState w,
    List<String> lists,
    CampaignGame? game,
  ) async {
    final choice = await pickSkill(context, catalog: catalog, def: def, warrior: w, lists: lists);
    if (choice == null || !context.mounted) return;
    final action = AddSkill(
      warriorId: w.id,
      listId: choice.listId,
      skillId: choice.skillId,
      date: _when(game).date,
      gameId: game?.id,
    );
    final name = skillName(catalog, def, choice.listId, choice.skillId);
    if (!await _confirmWarnings(context, engine.apply(state, action)) || !context.mounted) return;
    await runProgression(context, ref, warbandId, action, '${Strings.addSkill} : $name');
  }

  Future<void> _addSpell(
    BuildContext context,
    WidgetRef ref,
    ProgressionEngine engine,
    RulesCatalog catalog,
    WarbandState state,
    WarriorState w,
    WarriorDef type,
    CampaignGame? game,
  ) async {
    final spellId = await pickSpell(context, engine: engine, state: state, warrior: w);
    if (spellId == null || !context.mounted) return;
    await runProgression(
      context,
      ref,
      warbandId,
      AddSpell(warriorId: w.id, spellId: spellId, date: _when(game).date, gameId: game?.id),
      '${Strings.addSpell} : ${spellName(catalog, type, spellId)}',
    );
  }

  /// « Le gars a du talent » (F10) : ouvre ensuite la fiche du nouveau Héros.
  Future<void> _promote(
    BuildContext context,
    WidgetRef ref,
    ProgressionEngine engine,
    RulesCatalog catalog,
    WarbandDef def,
    WarbandState state,
    WarriorState w,
    WarriorDef type,
    CampaignGame? game,
  ) async {
    if (engine.promotionBlocker(state, w) case final reason?) {
      showRuleErrors(context, [reason]);
      return;
    }
    final rules = catalog.progression.ladsGotTalent;
    final choice = await askPromotion(
      context,
      catalog: catalog,
      def: def,
      offered: engine.talentSkillLists(def, type),
      count: rules.skillListsToChoose,
      immediateAdvance: rules.immediateHeroAdvance,
    );
    if (choice == null || !context.mounted) return;
    final id = newId();
    final done = await runProgression(
      context,
      ref,
      warbandId,
      PromoteHenchman(
        groupId: w.id,
        newId: id,
        name: choice.name,
        skillLists: choice.lists,
        date: _when(game).date,
        gameId: game?.id,
      ),
      '${Strings.ladsGotTalent} : ${choice.name.isEmpty ? type.name : choice.name}',
    );
    if (done && context.mounted) {
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (_) => WarriorScreen(warbandId: warbandId, warriorId: id),
        ),
      );
    }
  }

  /// Avertissements non bloquants : le joueur confirme ou renonce.
  static Future<bool> _confirmWarnings(BuildContext context, EngineResult result) async {
    if (result is! Accepted || result.warnings.isEmpty) return true;
    return confirmAction(
      context,
      title: 'Attention',
      message: result.warnings.join('\n'),
      confirmLabel: Strings.saveAnyway,
    );
  }

  static WarbandState _rename(WarbandState s, String id, String name) => s.copyWith(
    heroes: [for (final h in s.heroes) h.id == id ? h.copyWith(name: name) : h],
    henchmen: [for (final h in s.henchmen) h.id == id ? h.copyWith(name: name) : h],
    hiredSwords: [for (final h in s.hiredSwords) h.id == id ? h.copyWith(name: name) : h],
  );

  static String _itemLabel(RulesCatalog catalog, OwnedItem owned) => itemLabel(catalog, owned);

  /// Statut affiché : « Actif », « Mort », « Renvoyé », ou pour un groupe
  /// « 2 actifs · 1 retiré ».
  static String _statusLabel(WarriorState w, bool isHero) {
    final reasons = w.advances.whereType<Retirement>().map((a) => a.reason.label).toSet().join(', ');
    if (w.isRetired) return reasons;
    if (w.retiredCount == 0) return Strings.active;
    return '${Strings.activeMembers(w.activeSize)}, ${Strings.retiredMembers(w.retiredCount)} ($reasons)';
  }

  /// Retirer de la bande (F07) : motif et, pour un groupe, nombre de membres.
  /// Rattaché à la partie en cours, comme les autres saisies.
  Future<void> _retire(
    BuildContext context,
    WidgetRef ref,
    WarbandState state,
    WarriorState w,
    String title,
    bool isHero,
    CampaignGame? game,
  ) async {
    final choice = await showDialog<({RetirementReason reason, int count})>(
      context: context,
      builder: (_) => _RetireDialog(title: '${Strings.retire} : $title', maxCount: isHero ? 1 : w.activeSize),
    );
    if (choice == null || !context.mounted) return;
    final action = RetireWarrior(
      warriorId: w.id,
      count: choice.count,
      reason: choice.reason,
      date: _when(game).date,
      gameId: game?.id,
    );
    final label = '${choice.reason.label} : ${choice.count > 1 ? '${choice.count} × ' : ''}$title';
    await runProgression(context, ref, warbandId, action, label);
  }

  /// Réintégrer la dernière figurine retirée (correction d'une saisie).
  Future<void> _reinstate(BuildContext context, WidgetRef ref, WarriorState w, String title) async {
    final ok = await confirmAction(
      context,
      title: '${Strings.reinstate} $title ?',
      message: Strings.reinstateExplain,
      confirmLabel: Strings.reinstate,
    );
    if (!ok || !context.mounted) return;
    await runAction(context, ref, warbandId, ReinstateWarrior(w.id), '${Strings.reinstate} : $title');
  }

  /// Retirer un objet. Avant la campagne, son prix est rendu ; ensuite, il
  /// est vendu à moitié prix ou mis en réserve (V2-3, Livre de règles :
  /// « Selling »).
  Future<void> _removeItem(
    BuildContext context,
    WidgetRef ref,
    CreationEngine engine,
    WarbandState state,
    WarriorState w,
    int index,
    String label,
  ) async {
    if (!state.started) {
      await runAction(context, ref, warbandId, RemoveEquipment(warriorId: w.id, index: index), 'Retrait : $label');
      return;
    }
    // Objet libre : sans prix, il va en réserve ou est simplement retiré.
    if (w.equipment[index].isCustom) {
      final keep = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text(Strings.removeItemTitle),
          content: Text(label),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text(Strings.cancel)),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text(Strings.toStash)),
            FilledButton(onPressed: () => Navigator.pop(context, false), child: const Text(Strings.discard)),
          ],
        ),
      );
      if (keep == null || !context.mounted) return;
      await runAction(
        context,
        ref,
        warbandId,
        RemoveEquipment(warriorId: w.id, index: index, toStash: keep),
        keep ? '${Strings.toStash} : $label' : '${Strings.discard} : $label',
      );
      return;
    }
    final sale = -(engine.costOf(state, RemoveEquipment(warriorId: w.id, index: index)) ?? 0);
    final choice = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(Strings.removeItemTitle),
        content: Text('$label\n\n${Strings.stashKeep}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text(Strings.cancel)),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text(Strings.toStash)),
          FilledButton(onPressed: () => Navigator.pop(context, false), child: Text(Strings.sellFor(sale))),
        ],
      ),
    );
    if (choice == null || !context.mounted) return;
    await runAction(
      context,
      ref,
      warbandId,
      RemoveEquipment(warriorId: w.id, index: index, toStash: choice),
      choice ? '${Strings.toStash} : $label' : '${Strings.sell} : $label',
    );
  }

  /// Annuler le recrutement : confirmé, le coût est rendu au trésor.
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
                  Accepted(state: final next) => Strings.co(engine.treasury(state) - engine.treasury(next)),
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
    final price = next is Accepted ? engine.treasury(state) - engine.treasury(next.state) : 0;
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

/// Profil courant (profil de base + gains saisis) et maximums raciaux. Une
/// caractéristique améliorée est en couleur ; au-delà du maximum racial, elle
/// est signalée (avertissement non bloquant, SPEC §2.3).
class _ProfileTable extends StatelessWidget {
  const _ProfileTable({required this.type, required this.engine, required this.state, required this.warrior});
  final WarriorDef type;
  final ProgressionEngine engine;
  final WarbandState state;
  final WarriorState warrior;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Gains et blessures graves (V2-4) : un profil amélioré est en couleur,
    // un profil diminué en rouge.
    final gains = warrior.statGains;
    final injuries = warrior.injuryModifiers;
    final over = engine.statsOverMaximum(state, warrior);
    final max = engine.racialMaximum(type);

    Widget cell(String text, {TextStyle? style}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(text, textAlign: TextAlign.center, style: style ?? theme.textTheme.bodyLarge),
    );

    String current(Stat s) {
      final value = engine.currentStat(state, warrior, s);
      if (value != null) return '$value';
      final gain = gains[s] ?? 0;
      return gain == 0 ? type.profile.display(s) : '${type.profile.display(s)}+$gain';
    }

    TextStyle? styleFor(Stat s) {
      if (over.contains(s)) {
        return theme.textTheme.bodyLarge!.copyWith(color: theme.colorScheme.error, fontWeight: FontWeight.bold);
      }
      final delta = (gains[s] ?? 0) + (injuries[s] ?? 0);
      if (delta < 0) {
        return theme.textTheme.bodyLarge!.copyWith(color: theme.colorScheme.error);
      }
      if ((gains[s] ?? 0) != 0) {
        return theme.textTheme.bodyLarge!.copyWith(color: theme.colorScheme.primary, fontWeight: FontWeight.bold);
      }
      return null;
    }

    final profile = type.profile;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Table(
            children: [
              TableRow(
                children: [
                  cell(''),
                  for (final s in Stat.values) cell(s.label, style: theme.textTheme.labelLarge),
                ],
              ),
              TableRow(
                children: [
                  cell(''),
                  for (final s in Stat.values) cell(current(s), style: styleFor(s)),
                ],
              ),
              for (final c in profile.components.entries)
                TableRow(children: [cell(c.key), for (final s in Stat.values) cell('${c.value[s] ?? '-'}')]),
              if (max != null)
                TableRow(
                  children: [
                    cell(Strings.racialMax, style: theme.textTheme.labelSmall),
                    for (final s in Stat.values) cell('${max[s]}', style: theme.textTheme.labelSmall),
                  ],
                ),
            ],
          ),
          if (over.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Au-delà du maximum racial : ${over.map((s) => s.label).join(', ')}.',
                style: theme.textTheme.bodySmall!.copyWith(color: theme.colorScheme.error),
              ),
            ),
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
    // Ajouter ou retirer un membre change le nombre de figurines achetées ;
    // l'effectif affiché est celui des membres actifs (les retirés restent
    // payés).
    final active = warrior.activeSize;
    // Campagne commencée (V2-3) : un groupe expérimenté demande le jet des
    // recrues ; la sonde l'ignore. Les membres ne se renvoient plus contre
    // remboursement (les retirer de la bande : mort ou renvoyé).
    final needsRoll = state.started && warrior.totalXp > 0;
    final probe = SetGroupSize(warriorId: warrior.id, size: warrior.size + 1, recruitRoll: needsRoll ? 1 << 20 : null);
    final cost = engine.costOf(state, probe);
    final canGrow = cost != null;
    final canShrink = active > type.groupMin && !state.started;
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
                  'Effectif : ${active - 1} × ${type.name}',
                )
              : null,
        ),
        Column(
          children: [
            Text('$active', style: Theme.of(context).textTheme.headlineSmall),
            if (warrior.retiredCount > 0)
              Text(Strings.retiredMembers(warrior.retiredCount), style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        IconButton(
          tooltip: 'Ajouter un membre',
          iconSize: 32,
          icon: const Icon(Icons.add_circle_outline),
          onPressed: canGrow
              ? () async {
                  int? roll;
                  if (needsRoll) {
                    roll = await askRecruitRoll(context, xp: warrior.totalXp);
                    if (roll == null || !context.mounted) return;
                  }
                  final ok = await confirmAction(
                    context,
                    title: 'Ajouter un membre ?',
                    message: '${type.name} : ${Strings.co(cost)}',
                    confirmLabel: Strings.recruit,
                  );
                  if (ok && context.mounted) {
                    await runAction(
                      context,
                      ref,
                      warbandId,
                      SetGroupSize(warriorId: warrior.id, size: warrior.size + 1, recruitRoll: roll),
                      'Effectif : ${active + 1} × ${type.name}',
                    );
                  }
                }
              : null,
        ),
      ],
    );
  }
}

/// Choix du motif (mort ou renvoyé) et, pour un groupe, du nombre de membres
/// retirés. Le joueur a lancé ses propres dés de blessures graves.
class _RetireDialog extends StatefulWidget {
  const _RetireDialog({required this.title, required this.maxCount});
  final String title;
  final int maxCount;

  @override
  State<_RetireDialog> createState() => _RetireDialogState();
}

class _RetireDialogState extends State<_RetireDialog> {
  var _reason = RetirementReason.dead;
  var _count = 1;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(Strings.retireReason, style: Theme.of(context).textTheme.labelLarge),
        RadioGroup<RetirementReason>(
          groupValue: _reason,
          onChanged: (r) => setState(() => _reason = r!),
          child: Column(
            children: [
              for (final r in RetirementReason.values)
                RadioListTile<RetirementReason>(value: r, title: Text(r.label), contentPadding: EdgeInsets.zero),
            ],
          ),
        ),
        if (widget.maxCount > 1) ...[
          Text(Strings.retireCount, style: Theme.of(context).textTheme.labelLarge),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Moins',
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: _count > 1 ? () => setState(() => _count--) : null,
              ),
              Text('$_count / ${widget.maxCount}', style: Theme.of(context).textTheme.titleMedium),
              IconButton(
                tooltip: 'Plus',
                icon: const Icon(Icons.add_circle_outline),
                onPressed: _count < widget.maxCount ? () => setState(() => _count++) : null,
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Text(Strings.retireExplain, style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text(Strings.cancel)),
      FilledButton(
        onPressed: () => Navigator.pop(context, (reason: _reason, count: _count)),
        child: const Text(Strings.retire),
      ),
    ],
  );
}
