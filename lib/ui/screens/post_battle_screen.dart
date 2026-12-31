// Après la partie (lot V2-4, SPEC §6.3) : blessures graves, expérience,
// exploration, vente de la malepierre, achats, succession du chef.
//
// Le joueur lance ses dés ; cet écran lui demande chaque résultat (jet
// principal, jets secondaires, choix) et passe au moteur d'après-partie
// (PostBattleEngine) les effets finaux. Tables : common/injuries.json,
// common/exploration.json, progression.json > leaderSuccession.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/rules/rules_providers.dart';
import '../../domain/engine/post_battle_engine.dart';
import '../../domain/models/campaign/campaign.dart';
import '../../domain/models/rules/post_battle_rules.dart';
import '../../domain/models/rules/rules_catalog.dart';
import '../../domain/models/rules/stat.dart';
import '../../domain/models/warband/advance.dart';
import '../../domain/models/warband/warband_state.dart';
import '../../l10n/strings.dart';
import '../state/campaigns.dart';
import '../state/shared.dart';
import '../state/warband_editor.dart';
import '../widgets/dialogs.dart';
import '../widgets/editor_actions.dart';
import '../widgets/share_flow.dart';
import 'experience_screen.dart';
import 'hire_sword_screen.dart';
import 'treasury_screen.dart';
import 'warband_screen.dart';

/// Assistant d'après-partie : une page par étape (retours de test). À la
/// clôture d'une partie ([closing]), la dernière page renvoie `true` par
/// « Terminer » ; quitter l'assistant autrement renvoie `null`.
class PostBattleScreen extends ConsumerStatefulWidget {
  const PostBattleScreen({super.key, required this.warbandId, this.closing = false});

  final String warbandId;
  final bool closing;

  @override
  ConsumerState<PostBattleScreen> createState() => _PostBattleScreenState();
}

class _PostBattleScreenState extends ConsumerState<PostBattleScreen> {
  final _dice = TextEditingController();
  int _sell = 1;

  /// Page affichée (0 à 5).
  int _step = 0;
  static const _titles = [
    Strings.stepInjuries,
    Strings.stepExperience,
    Strings.stepExploration,
    Strings.stepSale,
    Strings.stepPurchases,
    Strings.stepSuccession,
  ];

  String get warbandId => widget.warbandId;

  @override
  void dispose() {
    _dice.dispose();
    super.dispose();
  }

  /// Fin de l'assistant. Dans une campagne partagée (lot D), la bande part
  /// chez l'organisateur (ou y est notée rendue) ; un échec d'envoi n'empêche
  /// pas de finir : « Envoyer ma bande » reste sur l'écran de la partie.
  Future<void> _finish() async {
    final game = ref.read(openGameProvider(warbandId));
    if (game != null) {
      final error = await ref.read(sharedSyncProvider.notifier).report(warbandId, game);
      if (!mounted) return;
      if (error != null) showSnack(context, error);
    }
    Navigator.pop(context, true);
  }

  /// D6 saisis, ex. « 3 3 5 » ou « 335 ».
  static List<int> _parseDice(String text) => [for (final c in text.split('')) ?int.tryParse(c)];

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(warbandEditorProvider(warbandId)).requireValue;
    final catalog = ref.watch(rulesCatalogProvider).requireValue;
    final engine = ref.watch(postBattleEngineProvider);
    final game = ref.watch(openGameProvider(warbandId));
    final state = data.state;
    final def = catalog.warband(state.typeId)!;
    final theme = Theme.of(context);
    String name(WarriorState w) => w.name.isEmpty ? def.warrior(w.typeId)!.name : w.name;

    final dice = _parseDice(_dice.text);
    final explored = dice.isEmpty ? null : engine.explore(dice).outcome;
    final standing = engine.standingHeroes(state, game?.id);
    final winner = game?.winnerId == warbandId;
    final candidates = engine.successionCandidates(state);
    final ranking = engine.successionRanking(state);
    final succession = engine.successionException(state);
    final leaderType = def.heroes.firstWhere((h) => h.isLeader);
    final leaderAbsent = engine.creation.currentLeader(state) == null;
    final sell = _sell.clamp(1, state.wyrdstone < 1 ? 1 : state.wyrdstone);

    Widget page(List<Widget> children) =>
        ListView(padding: const EdgeInsets.only(top: 8, bottom: 24), children: children);
    final pages = <Widget Function()>[
      () => page([
        if (widget.closing)
          Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 0), child: Text(Strings.closingIntro)),
        Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: Text(Strings.postBattleIntro)),
        // 1. Blessures graves.
        for (final w in state.activeHeroes)
          ListTile(
            title: Text(name(w)),
            subtitle: Text(_injuriesThisGame(w, game)),
            trailing: OutlinedButton(
              onPressed: () => _heroInjury(context, engine, state, w, name(w)),
              child: const Text(Strings.outOfAction),
            ),
          ),
        // Les Héros retirés pendant cette partie restent listés : la
        // blessure qui les a tués est visible.
        for (final w in state.heroes.where((h) => h.isRetired && _hasGameEntry(h, game)))
          ListTile(enabled: false, title: Text(name(w)), subtitle: Text(_injuriesThisGame(w, game))),
        for (final w in state.henchmen.where((h) => !h.isRetired))
          ListTile(
            title: Text('${w.activeSize} × ${name(w)}'),
            trailing: OutlinedButton(
              onPressed: () => _henchmen(context, engine, w, name(w)),
              child: const Text(Strings.outOfAction),
            ),
          ),
        // Livre de règles, « Hired Swords » : un franc-tireur hors de combat
        // lance 1D6 comme un homme de main.
        for (final w in state.activeHiredSwords)
          ListTile(
            title: Text(name(w)),
            subtitle: const Text(Strings.hiredSword),
            trailing: OutlinedButton(
              onPressed: () => _henchmen(context, engine, w, name(w)),
              child: const Text(Strings.outOfAction),
            ),
          ),
      ]),
      // Expérience : le formulaire de saisie, dans la page.
      () => ExperienceScreen(warbandId: warbandId, embedded: true, onSaved: () => setState(() => _step++)),
      () => page([
        // 3. Exploration.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Livre de règles : une exploration après chaque partie.
              if (engine.explored(state, game?.id))
                const Text(Strings.explorationDone)
              else ...[
                Text(Strings.explorationDiceCount(engine.explorationDice(standingHeroes: standing, winner: winner))),
                Text(catalog.exploration.dice.text, style: theme.textTheme.bodySmall),
                TextField(
                  key: const Key('explorationDice'),
                  controller: _dice,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[1-6 ]'))],
                  decoration: const InputDecoration(labelText: Strings.explorationDiceHint),
                  onChanged: (_) => setState(() {}),
                ),
                if (explored != null) ...[
                  const SizedBox(height: 8),
                  Text(Strings.explorationTotal(explored.total, explored.shards)),
                  if (explored.locations.isEmpty) const Text(Strings.noLocation),
                  for (final l in explored.locations)
                    Card(
                      child: ListTile(title: Text('${l.dice.join(' ')} : ${l.name}'), subtitle: Text(l.text)),
                    ),
                  FilledButton.tonal(
                    onPressed: () => _explore(context, engine, catalog, state, explored),
                    child: const Text(Strings.recordExploration),
                  ),
                ],
              ],
            ],
          ),
        ),
      ]),
      () => page([
        // 4. Vente de la malepierre.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(Strings.wyrdstoneStock(state.wyrdstone)),
              Text(catalog.exploration.wyrdstoneSale.text, style: theme.textTheme.bodySmall),
              if (state.wyrdstone == 0)
                const Text(Strings.noWyrdstone)
              else
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Moins',
                      icon: const Icon(Icons.remove),
                      onPressed: sell > 1 ? () => setState(() => _sell = sell - 1) : null,
                    ),
                    Text('$sell'),
                    IconButton(
                      tooltip: 'Plus',
                      icon: const Icon(Icons.add),
                      onPressed: sell < state.wyrdstone ? () => setState(() => _sell = sell + 1) : null,
                    ),
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: () => runStep(
                          context,
                          ref,
                          warbandId,
                          (s) => engine.sellWyrdstone(s, sell, date: DateTime.now(), gameId: game?.id),
                          Strings.sellWyrdstone(sell, engine.wyrdstonePrice(state, sell) ?? 0),
                        ),
                        child: Text(Strings.sellWyrdstone(sell, engine.wyrdstonePrice(state, sell) ?? 0)),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ]),
      () => page([
        // 5. Entretien des francs-tireurs (lot B), puis achats et
        // recrutement : écrans existants.
        if (state.hiredSwords.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Text(Strings.upkeepTitle, style: theme.textTheme.titleMedium),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Text(Strings.upkeepExplain, style: theme.textTheme.bodySmall),
          ),
          if (engine.upkeepDue(state, game?.id).isEmpty) const ListTile(title: Text(Strings.noUpkeepDue)),
          for (final w in engine.upkeepDue(state, game?.id))
            Builder(
              builder: (context) {
                final hs = catalog.hiredSwords[w.typeId]!;
                // Départ et paiement passent par une confirmation (SPEC §4).
                Future<void> release() async {
                  final ok = await confirmAction(
                    context,
                    title: '${Strings.releaseHiredSword} : ${name(w)} ?',
                    message: hs.leavesAfterBattle ? Strings.leavesAfterBattle : Strings.upkeepExplain,
                    confirmLabel: Strings.releaseHiredSword,
                  );
                  if (!ok || !context.mounted) return;
                  await runStep(
                    context,
                    ref,
                    warbandId,
                    (s) => engine.releaseHiredSword(s, w.id, date: DateTime.now(), gameId: game?.id),
                    '${Strings.releaseHiredSword} : ${name(w)}',
                  );
                }

                if (hs.leavesAfterBattle) {
                  return ListTile(
                    title: Text(name(w)),
                    subtitle: const Text(Strings.leavesAfterBattle),
                    trailing: FilledButton.tonal(onPressed: release, child: const Text(Strings.releaseHiredSword)),
                  );
                }
                final upkeep = engine.creation.upkeep(state, hs);
                return ListTile(
                  title: Text(name(w)),
                  subtitle: Text('${Strings.upkeepTitle} : ${Strings.upkeepLabel(upkeep, hs.upkeepNote)}'),
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      FilledButton.tonal(
                        onPressed: () async {
                          final ok = await confirmAction(
                            context,
                            title: '${Strings.upkeepTitle} : ${name(w)} ?',
                            message: '${Strings.total} : ${Strings.upkeepLabel(upkeep, hs.upkeepNote)}',
                            confirmLabel: Strings.payUpkeep,
                          );
                          if (!ok || !context.mounted) return;
                          await runStep(
                            context,
                            ref,
                            warbandId,
                            (s) => engine.payUpkeep(s, w.id, date: DateTime.now(), gameId: game?.id),
                            '${Strings.upkeepPaid} : ${name(w)}',
                          );
                        },
                        child: const Text(Strings.payUpkeep),
                      ),
                      IconButton(
                        tooltip: Strings.releaseHiredSword,
                        icon: const Icon(Icons.logout),
                        onPressed: release,
                      ),
                    ],
                  ),
                );
              },
            ),
          const Divider(),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.savings_outlined),
                label: const Text(Strings.openTreasury),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => TreasuryScreen(warbandId: warbandId)),
                ),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.handshake_outlined),
                label: const Text(Strings.hireSword),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => HireSwordScreen(warbandId: warbandId)),
                ),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.groups_outlined),
                label: const Text(Strings.openWarband),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => WarbandScreen(warbandId: warbandId)),
                ),
              ),
            ],
          ),
        ),
      ]),
      () => page([
        // 6. Succession du chef (progression.json > leaderSuccession).
        if (!leaderAbsent)
          const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text(Strings.leaderPresentText))
        else ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              [
                catalog.progression.leaderSuccession.text,
                ?succession?.text,
                if (engine.warbandCollapsed(state)) Strings.warbandCollapsed,
                if (engine.successionTie(state)) Strings.successionTie,
                if (ranking.isNotEmpty && leaderType.spellList != null)
                  (succession?.learnMagic ?? false)
                      ? Strings.successorMayLearnMagic(leaderType.name)
                      : Strings.successorSpells(leaderType.name),
              ].join('\n\n'),
            ),
          ),
          for (final w in ranking)
            ListTile(
              enabled: candidates.contains(w),
              title: Text(name(w)),
              subtitle: Text(
                [
                  Strings.ldXp(engine.progression.currentStat(state, w, Stat.ld) ?? 0, w.totalXp),
                  if (!candidates.contains(w)) Strings.notSuccessor,
                ].join('\n'),
              ),
              trailing: candidates.contains(w)
                  ? FilledButton.tonal(
                      onPressed: () => runStep(
                        context,
                        ref,
                        warbandId,
                        (s) => engine.designateLeader(s, w.id),
                        Strings.newLeader(name(w)),
                      ),
                      child: const Text(Strings.designateLeader),
                    )
                  : null,
            ),
        ],
      ]),
    ];
    final last = _step == pages.length - 1;

    return Scaffold(
      appBar: AppBar(
        title: Text('${Strings.postBattle} · ${state.name}'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(28),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(Strings.stepOf(_step + 1, pages.length, _titles[_step]), style: theme.textTheme.titleMedium),
          ),
        ),
      ),
      body: pages[_step](),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: _step == 0
                    ? const SizedBox()
                    : OutlinedButton(onPressed: () => setState(() => _step--), child: const Text(Strings.previous)),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: FilledButton(
                  onPressed: last ? _finish : () => setState(() => _step++),
                  child: Text(last ? Strings.finish : Strings.next),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static bool _hasGameEntry(WarriorState w, CampaignGame? game) =>
      game != null && w.advances.any((a) => a.gameId == game.id && (a is Injury || a is Retirement));

  /// Blessures saisies pour cette partie.
  String _injuriesThisGame(WarriorState w, CampaignGame? game) {
    final names = [
      for (final a in w.advances.whereType<Injury>())
        if (game == null || a.gameId == game.id) a.name,
    ];
    return names.isEmpty ? Strings.noInjuryYet : names.join(', ');
  }

  // ---------------------------------------------------------------------------
  // Blessures graves
  // ---------------------------------------------------------------------------

  Future<void> _heroInjury(
    BuildContext context,
    PostBattleEngine engine,
    WarbandState state,
    WarriorState w,
    String name,
  ) async {
    final table = engine.rules.injuries.heroes;
    final roll = await _askRoll(
      context,
      title: Strings.injuryRoll(name),
      min: 11,
      max: 66,
      d66: true,
      describe: (r) => engine.lookup(table, r)?.name,
    );
    if (roll == null || !context.mounted) return;
    final result = engine.lookup(table, roll)!;
    final resolver = _Resolver(context, engine, state);
    final effects = await resolver.walk(result.effects, result.name, result.text ?? '');
    if (effects == null || !context.mounted) return;
    final ok = await _confirmResults(context, [result.name, ...resolver.steps], effects, engine.rules);
    if (!ok || !context.mounted) return;
    final game = ref.read(openGameProvider(warbandId));
    await runStep(
      context,
      ref,
      warbandId,
      (s) => engine.applyHeroInjury(s, w.id, effects, result: result, date: DateTime.now(), gameId: game?.id),
      '${Strings.injury} : $name — ${result.name}',
    );
  }

  Future<void> _henchmen(BuildContext context, PostBattleEngine engine, WarriorState w, String name) async {
    final rolls = await showDialog<List<int>>(
      context: context,
      builder: (context) =>
          _HenchmenDialog(title: Strings.henchmenOutOfAction(name), max: w.activeSize, engine: engine),
    );
    if (rolls == null || !context.mounted) return;
    final game = ref.read(openGameProvider(warbandId));
    await runStep(
      context,
      ref,
      warbandId,
      (s) => engine.applyHenchmanInjuries(s, w.id, rolls, date: DateTime.now(), gameId: game?.id),
      '$name : ${Strings.henchmenDead(engine.henchmenDead(rolls))}',
    );
  }

  // ---------------------------------------------------------------------------
  // Exploration
  // ---------------------------------------------------------------------------

  Future<void> _explore(
    BuildContext context,
    PostBattleEngine engine,
    RulesCatalog catalog,
    WarbandState state,
    ExplorationOutcome outcome,
  ) async {
    final resolver = _Resolver(context, engine, state);
    final effects = <ResolvedEffect>[];
    for (final l in outcome.locations) {
      final found = await resolver.walk(l.effects, l.name, l.text);
      if (found == null || !context.mounted) return;
      effects.addAll(found);
    }
    if (!context.mounted) return;
    final ok = await _confirmResults(
      context,
      [Strings.explorationTotal(outcome.total, outcome.shards), ...resolver.steps],
      effects,
      catalog,
    );
    if (!ok || !context.mounted) return;
    final game = ref.read(openGameProvider(warbandId));
    final done = await runStep(
      context,
      ref,
      warbandId,
      (s) =>
          engine.applyExploration(s, shards: outcome.shards, effects: effects, date: DateTime.now(), gameId: game?.id),
      Strings.recordExploration,
    );
    final manual = engine.manualEffects(state, effects);
    if (done && manual.isNotEmpty && context.mounted) {
      await showMessage(
        context,
        title: Strings.manualEffectsTitle,
        message: manual.map((e) => '• ${describeEffect(e, catalog)}').join('\n'),
      );
    }
    // Exploration enregistrée : étape suivante (une seule par partie).
    if (done && mounted) {
      setState(() {
        _dice.clear();
        _step++;
      });
    }
  }

  /// Récapitulatif avant application.
  Future<bool> _confirmResults(
    BuildContext context,
    List<String> steps,
    List<ResolvedEffect> effects,
    RulesCatalog catalog,
  ) => confirmAction(
    context,
    title: Strings.resultsTitle,
    message: [
      ...steps,
      '',
      for (final e in effects) '• ${describeEffect(e, catalog)}',
      if (effects.isEmpty) '• Aucun effet.',
    ].join('\n'),
    confirmLabel: Strings.applyResults,
  );
}

/// Libellé d'un effet résolu, ex. « Blessure à la jambe : −1 M ».
String describeEffect(ResolvedEffect r, RulesCatalog catalog) {
  final e = r.effect;
  final n = r.amount;
  final what = switch (e.type) {
    EffectType.dead => 'mort',
    EffectType.stat => '${e.value} ${e.stat?.label ?? ''}',
    EffectType.missGames => 'manque ${n ?? e.games} partie(s)',
    EffectType.loseEquipment => 'tout l\'équipement est perdu',
    EffectType.captured => 'capturé',
    EffectType.xp =>
      '+${n ?? e.value} XP${e.who == 'heroes'
          ? ' (à répartir entre les Héros)'
          : e.who == 'leader'
          ? ' (chef)'
          : ''}',
    EffectType.gold => '+${n ?? e.roll} co',
    EffectType.shards => '+${n ?? e.roll} fragment(s) de malepierre',
    EffectType.item =>
      '${n ?? e.count ?? 1} × ${e.name ?? catalog.equipment[e.item]?.name ?? e.item}'
          '${e.item != null && catalog.equipment.containsKey(e.item) ? ' (réserve)' : ''}',
    EffectType.explorationBonus => '+${e.dice} dé(s) à la prochaine exploration',
    EffectType.note ||
    EffectType.multiple ||
    EffectType.roll ||
    EffectType.choice => r.text.isEmpty ? 'à noter' : r.text,
  };
  return '${r.source} : $what';
}

/// Demande au joueur les jets secondaires et les choix d'une liste
/// d'effets, et renvoie les effets finaux. [steps] garde la trace des
/// résultats lus, pour le récapitulatif.
class _Resolver {
  _Resolver(this.context, this.engine, this.state);

  final BuildContext context;
  final PostBattleEngine engine;
  final WarbandState state;
  final steps = <String>[];

  Future<List<ResolvedEffect>?> walk(List<TableEffect> effects, String source, String text) async {
    final out = <ResolvedEffect>[];
    for (final e in effects) {
      if (!context.mounted) return null;
      switch (e.type) {
        case EffectType.roll:
          final range = engine.rollRange(e.roll!);
          final roll = await _askRoll(
            context,
            title: Strings.rollFor(e.roll!, source),
            min: range.min,
            max: range.max,
            d66: e.roll == 'D66',
            describe: (r) => engine.lookup(e.results, r)?.name,
          );
          if (roll == null) return null;
          final result = engine.lookup(e.results, roll)!;
          steps.add('${e.roll} = $roll : ${result.name}');
          final sub = await walk(result.effects, result.name, result.text ?? '');
          if (sub == null) return null;
          out.addAll(sub);
        case EffectType.choice:
          final options = [
            for (final o in e.options)
              if ((o.onlyFor == null || o.onlyFor!.contains(state.typeId)) &&
                  !(o.notFor?.contains(state.typeId) ?? false))
                o,
          ];
          if (!context.mounted) return null;
          final option = await showDialog<TableOption>(
            context: context,
            builder: (context) => SimpleDialog(
              title: Text(source),
              children: [
                if (text.isNotEmpty)
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8), child: Text(text)),
                for (final o in options)
                  ListTile(
                    title: Text(o.name),
                    subtitle: o.text == null ? null : Text(o.text!),
                    onTap: () => Navigator.pop(context, o),
                  ),
              ],
            ),
          );
          if (option == null) return null;
          steps.add('$source : ${option.name}');
          final sub = await walk(option.effects, option.name, option.text ?? '');
          if (sub == null) return null;
          out.addAll(sub);
        case EffectType.multiple:
          // Blessures multiples : D6 blessures de plus, en relançant les
          // résultats indiqués (common/injuries.json).
          final range = engine.rollRange(e.roll!);
          final count = await _askRoll(context, title: Strings.multipleCount(e.roll!), min: range.min, max: range.max);
          if (count == null) return null;
          steps.add('$source : $count blessure(s)');
          for (var i = 0; i < count; i++) {
            TableResult? result;
            while (result == null) {
              if (!context.mounted) return null;
              final roll = await _askRoll(
                context,
                title: '${Strings.injury} ${i + 1}/$count : D66',
                min: 11,
                max: 66,
                d66: true,
                describe: (r) => engine.lookup(engine.rules.injuries.heroes, r)?.name,
              );
              if (roll == null) return null;
              final r = engine.lookup(engine.rules.injuries.heroes, roll)!;
              if (e.reroll.contains(r.id)) {
                if (context.mounted) await showMessage(context, title: r.name, message: Strings.rerollResult);
                continue;
              }
              result = r;
              steps.add('D66 = $roll : ${r.name}');
            }
            final sub = await walk(result.effects, result.name, result.text ?? '');
            if (sub == null) return null;
            out.addAll(sub);
          }
        default:
          final expr = engine.amountExpr(e);
          int? amount;
          if (expr != null && engine.needsRoll(expr)) {
            final range = engine.rollRange(expr);
            final roll = await _askRoll(context, title: Strings.rollFor(expr, source), min: range.min, max: range.max);
            if (roll == null) return null;
            amount = engine.valueOf(expr, roll);
            steps.add('$expr = $roll');
          }
          out.add(ResolvedEffect(e, amount: amount, source: source, text: text));
      }
    }
    return out;
  }
}

/// Demande un résultat de dés entre [min] et [max]. Un D66 se saisit en
/// deux champs, un par dé (dizaines puis unités, chacun de 1 à 6) : un
/// résultat impossible comme 17 ne peut pas être tapé. [describe] donne le
/// nom du résultat dans la table, affiché avant la validation.
/// Livre de règles : un D66 se lance avec deux D6, le premier pour les dizaines.
Future<int?> _askRoll(
  BuildContext context, {
  required String title,
  required int min,
  required int max,
  bool d66 = false,
  String? Function(int roll)? describe,
}) => showDialog<int>(
  context: context,
  builder: (context) => _RollDialog(title: title, min: min, max: max, d66: d66, describe: describe),
);

class _RollDialog extends StatefulWidget {
  const _RollDialog({required this.title, required this.min, required this.max, required this.d66, this.describe});
  final String title;
  final int min;
  final int max;
  final bool d66;
  final String? Function(int roll)? describe;

  @override
  State<_RollDialog> createState() => _RollDialogState();
}

class _RollDialogState extends State<_RollDialog> {
  final _controller = TextEditingController();
  final _tens = TextEditingController();
  final _units = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    _tens.dispose();
    _units.dispose();
    super.dispose();
  }

  /// Un dé de D66 : un chiffre de 1 à 6.
  static int? _die(TextEditingController c) {
    final v = int.tryParse(c.text);
    return v != null && v >= 1 && v <= 6 ? v : null;
  }

  /// Le résultat saisi, ou null s'il est incomplet ou hors limites.
  int? get _value {
    if (widget.d66) {
      final t = _die(_tens), u = _die(_units);
      return t == null || u == null ? null : t * 10 + u;
    }
    final v = int.tryParse(_controller.text);
    return v != null && v >= widget.min && v <= widget.max ? v : null;
  }

  Widget _dieField(Key key, TextEditingController c, String label, {bool autofocus = false}) => TextField(
    key: key,
    controller: c,
    autofocus: autofocus,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[1-6]')), LengthLimitingTextInputFormatter(1)],
    decoration: InputDecoration(labelText: label, helperText: Strings.d66DieRange),
    onChanged: (_) => setState(() {}),
  );

  @override
  Widget build(BuildContext context) {
    final value = _value;
    final name = value == null ? null : widget.describe?.call(value);
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.d66) ...[
            _dieField(const Key('d66Tens'), _tens, Strings.d66Tens, autofocus: true),
            _dieField(const Key('d66Units'), _units, Strings.d66Units),
          ] else
            TextField(
              key: const Key('rollField'),
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(labelText: Strings.rollRange(widget.min, widget.max)),
              onChanged: (_) => setState(() {}),
            ),
          if (value != null && (widget.d66 || name != null))
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(Strings.d66Result(value, name), key: const Key('rollResult')),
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

/// D6 des hommes de main hors de combat d'un groupe.
class _HenchmenDialog extends StatefulWidget {
  const _HenchmenDialog({required this.title, required this.max, required this.engine});
  final String title;
  final int max;
  final PostBattleEngine engine;

  @override
  State<_HenchmenDialog> createState() => _HenchmenDialogState();
}

class _HenchmenDialogState extends State<_HenchmenDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rolls = _PostBattleScreenState._parseDice(_controller.text);
    final valid = rolls.isNotEmpty && rolls.length <= widget.max;
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.engine.rules.injuries.henchmen.text),
          TextField(
            key: const Key('henchmenRolls'),
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[1-6 ]'))],
            decoration: const InputDecoration(labelText: Strings.henchmenRollsHint),
            onChanged: (_) => setState(() {}),
          ),
          if (valid)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(Strings.henchmenDead(widget.engine.henchmenDead(rolls))),
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text(Strings.cancel)),
        FilledButton(
          onPressed: valid ? () => Navigator.pop(context, rolls) : null,
          child: const Text(Strings.applyResults),
        ),
      ],
    );
  }
}
