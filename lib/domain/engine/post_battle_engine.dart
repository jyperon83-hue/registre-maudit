// Moteur d'après-partie (lot V2-4, SPEC §6.3), en Dart pur.
//
// Le joueur lance ses propres dés et saisit les résultats ; le moteur lit les
// tables (common/injuries.json, common/exploration.json, progression.json >
// leaderSuccession) et applique leurs effets à l'état de la bande. Aucun dé
// n'est lancé ici.
//
// Les jets secondaires et les choix d'une table (« roll », « choice »,
// « multiple ») sont résolus par l'appelant, qui demande au joueur chaque
// résultat ; le moteur reçoit les effets finaux ([ResolvedEffect]) et refuse
// un effet encore à résoudre.

import '../models/rules/post_battle_rules.dart';
import '../models/rules/rules_catalog.dart';
import '../models/rules/stat.dart';
import '../models/warband/advance.dart';
import '../models/warband/warband_state.dart';
import 'creation_engine.dart';
import 'progression_engine.dart';
import 'rule_violation.dart';

/// Effet de table une fois ses dés saisis : [amount] est la valeur de son
/// expression (`D6x10`, `D3`…), [source] le résultat qui l'a produit (ex.
/// « Blessure à la jambe »).
class ResolvedEffect {
  const ResolvedEffect(this.effect, {this.amount, required this.source, this.text = ''});
  final TableEffect effect;
  final int? amount;
  final String source;

  /// Texte du résultat, gardé dans le journal du guerrier.
  final String text;
}

/// Résultat d'une exploration (Livre de règles, « Exploration ») : total des
/// dés, fragments trouvés, lieux révélés par les multiples.
class ExplorationOutcome {
  const ExplorationOutcome({required this.total, required this.shards, required this.locations});
  final int total;
  final int shards;
  final List<ExplorationLocation> locations;
}

class PostBattleEngine {
  PostBattleEngine(this.rules) : creation = CreationEngine(rules), progression = ProgressionEngine(rules);

  final RulesCatalog rules;
  final CreationEngine creation;
  final ProgressionEngine progression;

  static final _dice = RegExp(r'^([0-9]*)D(3|6|66)(?:x([0-9]+))?(?:\+([0-9]+))?$');

  // ---------------------------------------------------------------------------
  // Tables et dés
  // ---------------------------------------------------------------------------

  /// Ligne de [table] pour le jet [roll], `null` si aucune.
  TableResult? lookup(List<TableResult> table, int roll) =>
      table.where((r) => roll >= r.from && roll <= r.to).firstOrNull;

  /// Vrai si [expr] demande un jet (ex. `D6x10`), faux pour une valeur fixe
  /// (ex. `50`).
  bool needsRoll(String expr) => expr.contains('D');

  /// Plage du résultat brut des dés de [expr] (somme des dés, avant
  /// multiplicateur et bonus). D66 : 11 à 66.
  ({int min, int max}) rollRange(String expr) {
    final m = _dice.firstMatch(expr);
    if (m == null) return (min: 0, max: 0);
    if (m[2] == '66') return (min: 11, max: 66);
    final count = m[1]!.isEmpty ? 1 : int.parse(m[1]!);
    return (min: count, max: count * int.parse(m[2]!));
  }

  /// Valeur de [expr] : un nombre fixe, ou le résultat brut [entered] des dés
  /// × multiplicateur + bonus. `null` si [entered] est impossible.
  int? valueOf(String expr, int? entered) {
    if (int.tryParse(expr) case final fixed?) return fixed;
    final m = _dice.firstMatch(expr);
    if (m == null || entered == null) return null;
    final range = rollRange(expr);
    if (entered < range.min || entered > range.max) return null;
    if (m[2] == '66' && (entered % 10 == 0 || entered % 10 > 6)) return null;
    return entered * (m[3] == null ? 1 : int.parse(m[3]!)) + (m[4] == null ? 0 : int.parse(m[4]!));
  }

  /// Expression de la quantité d'un effet (or, fragments, XP, parties
  /// manquées, nombre d'objets), `null` s'il n'en a pas.
  String? amountExpr(TableEffect e) => switch (e.type) {
    EffectType.gold || EffectType.shards => e.roll,
    EffectType.xp => e.value,
    EffectType.missGames => e.games,
    EffectType.item => e.count,
    _ => null,
  };

  /// Quantité d'un effet résolu : saisie, ou valeur fixe de l'expression.
  int? _amount(ResolvedEffect r) {
    if (r.amount != null) return r.amount;
    final expr = amountExpr(r.effect);
    return expr == null || needsRoll(expr) ? null : valueOf(expr, null);
  }

  // ---------------------------------------------------------------------------
  // Blessures graves
  // ---------------------------------------------------------------------------

  /// Applique à un Héros hors de combat les effets de sa blessure grave
  /// (Livre de règles, « Serious injuries », table D66). [result] est la ligne
  /// tirée : si elle ne laisse aucune blessure (ex. « Rétablissement
  /// complet »), elle est notée au journal sans effet, pour savoir que le
  /// Héros a été mis hors de combat pendant cette partie ([standingHeroes]).
  EngineResult applyHeroInjury(
    WarbandState state,
    String warriorId,
    List<ResolvedEffect> effects, {
    TableResult? result,
    required DateTime date,
    String? gameId,
  }) {
    final w = state.warrior(warriorId);
    if (w == null) return _reject(ViolationCode.unknownWarrior, 'Guerrier introuvable : « $warriorId ».');
    if (!state.isHero(w.id)) {
      return _reject(ViolationCode.notAHero, 'Seuls les Héros tirent sur la table des blessures graves.');
    }
    if (w.isRetired) return _reject(ViolationCode.warriorRetired, 'Ce Héros a déjà quitté la bande.');
    final applied = _applyEffects(state, effects, warrior: w, date: date, gameId: gameId);
    if (result == null || applied is! Accepted) return applied;
    final hurt = applied.state.warrior(w.id)!;
    if (hurt.advances.skip(w.advances.length).any((a) => a is Injury)) return applied;
    final mark = Advance.injury(date: date, gameId: gameId, name: result.name, text: result.text ?? '');
    return Accepted(_replace(applied.state, hurt.copyWith(advances: [...hurt.advances, mark])));
  }

  /// Hommes de main hors de combat : un D6 chacun, retiré définitivement sur
  /// 1 à `deadMax` (common/injuries.json > henchmen). Renvoie le nouvel état ;
  /// les morts sont des retraits du journal du groupe.
  EngineResult applyHenchmanInjuries(
    WarbandState state,
    String warriorId,
    List<int> rolls, {
    required DateTime date,
    String? gameId,
  }) {
    final w = state.warrior(warriorId);
    if (w == null) return _reject(ViolationCode.unknownWarrior, 'Groupe introuvable : « $warriorId ».');
    if (state.isHero(w.id)) return _reject(ViolationCode.wrongWarriorKind, 'Ce guerrier est un Héros.');
    if (rolls.isEmpty || rolls.length > w.activeSize) {
      return _reject(ViolationCode.tooManyRolls, 'Un jet par membre hors de combat (${w.activeSize} au plus).');
    }
    if (rolls.any((r) => r < 1 || r > 6)) return _reject(ViolationCode.invalidRoll, 'Un D6 va de 1 à 6.');
    final dead = henchmenDead(rolls);
    if (dead == 0) return Accepted(state);
    return Accepted(
      _replace(
        state,
        w.copyWith(
          advances: [
            ...w.advances,
            Advance.retirement(date: date, gameId: gameId, count: dead, reason: RetirementReason.dead),
          ],
        ),
      ),
    );
  }

  /// Nombre d'hommes de main perdus pour ces jets.
  int henchmenDead(List<int> rolls) => rolls.where((r) => r <= rules.injuries.henchmen.deadMax).length;

  // ---------------------------------------------------------------------------
  // Exploration et vente de la malepierre
  // ---------------------------------------------------------------------------

  /// Nombre de Héros encore debout à la fin de la partie [gameId] : ni partis,
  /// ni mis hors de combat (blessure grave notée pour cette partie). Livre de
  /// règles, « Exploration » : un Héros hors de combat ne lance pas de dé.
  int standingHeroes(WarbandState state, String? gameId) => state.activeHeroes
      .where((h) => gameId == null || !h.advances.any((a) => a is Injury && a.gameId == gameId))
      .length;

  /// Nombre de dés d'exploration (common/exploration.json > dice) : un par
  /// Héros encore debout, un de plus pour le vainqueur, au plus `max`.
  int explorationDice({required int standingHeroes, required bool winner}) {
    final d = rules.exploration.dice;
    final n = standingHeroes * d.perSurvivingHero + (winner ? d.winnerBonus : 0);
    return n > d.max ? d.max : n;
  }

  /// Lit les dés d'exploration saisis : fragments selon le total, un lieu par
  /// multiple (doubles, triples…).
  ({ExplorationOutcome? outcome, List<RuleViolation> violations}) explore(List<int> dice) {
    if (dice.isEmpty || dice.any((d) => d < 1 || d > 6)) {
      return (
        outcome: null,
        violations: [const RuleViolation(ViolationCode.invalidRoll, 'Saisissez des D6 de 1 à 6.')],
      );
    }
    final total = dice.fold(0, (a, b) => a + b);
    final shards = rules.exploration.shards
        .firstWhere((b) => total >= b.min && (b.max == null || total <= b.max!))
        .shards;
    final counts = <int, int>{};
    for (final d in dice) {
      counts[d] = (counts[d] ?? 0) + 1;
    }
    final locations = [
      for (final MapEntry(key: value, value: n) in counts.entries)
        if (n >= 2)
          ?rules.exploration.locations.where((l) => l.dice.length == n && l.dice.every((d) => d == value)).firstOrNull,
    ];
    return (outcome: ExplorationOutcome(total: total, shards: shards, locations: locations), violations: const []);
  }

  /// Enregistre l'exploration : [shards] fragments trouvés et les effets
  /// résolus des lieux (or, fragments, objets du catalogue mis en réserve, XP
  /// du chef). Les autres effets sont à appliquer par le joueur
  /// ([manualEffects]).
  EngineResult applyExploration(
    WarbandState state, {
    required int shards,
    List<ResolvedEffect> effects = const [],
    required DateTime date,
    String? gameId,
  }) {
    if (shards < 0) return _reject(ViolationCode.invalidRoll, 'Nombre de fragments invalide.');
    // Livre de règles : la bande explore une fois après chaque partie. La
    // ligne « exploration » du journal d'or (0 co) la marque.
    if (explored(state, gameId)) {
      return _reject(ViolationCode.alreadyExplored, 'L\'exploration de cette partie est déjà enregistrée.');
    }
    return _applyEffects(
      state.copyWith(
        wyrdstone: state.wyrdstone + shards,
        gold: [
          ...state.gold,
          GoldEntry(
            date: date,
            gameId: gameId,
            kind: GoldKind.exploration,
            amount: 0,
            label: shards == 0 ? 'Aucun fragment' : '$shards fragment(s) de malepierre',
          ),
        ],
      ),
      effects,
      date: date,
      gameId: gameId,
    );
  }

  /// Vrai si l'exploration de la partie [gameId] est déjà enregistrée.
  bool explored(WarbandState state, String? gameId) =>
      gameId != null && state.gold.any((e) => e.kind == GoldKind.exploration && e.gameId == gameId);

  /// Effets qu'aucune règle automatique n'applique (lieux d'exploration) :
  /// le joueur les reporte lui-même.
  List<ResolvedEffect> manualEffects(WarbandState state, List<ResolvedEffect> effects) =>
      effects.where((e) => !_isAutomatic(state, e.effect, warrior: null)).toList();

  /// Prix de vente de [count] fragments (common/exploration.json >
  /// wyrdstoneSale) selon l'effectif actif de la bande ; `null` si [count]
  /// est invalide.
  int? wyrdstonePrice(WarbandState state, int count) {
    if (count < 1) return null;
    final sale = rules.exploration.wyrdstoneSale;
    final models = creation.modelCount(state);
    final bracket = sale.warriorBrackets.indexWhere((b) => models >= b.min && (b.max == null || models <= b.max!));
    if (bracket < 0) return null;
    final row = count <= sale.rows.length ? sale.rows[count - 1] : (sale.rows.last.orMore ? sale.rows.last : null);
    return row?.gold[bracket];
  }

  /// Vend [count] fragments de la réserve de malepierre : le prix entre au
  /// journal d'or (une vente par après-partie, Livre de règles).
  EngineResult sellWyrdstone(WarbandState state, int count, {required DateTime date, String? gameId}) {
    if (count > state.wyrdstone) {
      return _reject(
        ViolationCode.notEnoughWyrdstone,
        'La bande n\'a que ${state.wyrdstone} fragment(s) de malepierre.',
      );
    }
    final price = wyrdstonePrice(state, count);
    if (price == null) return _reject(ViolationCode.invalidRoll, 'Nombre de fragments invalide.');
    return Accepted(
      state.copyWith(
        wyrdstone: state.wyrdstone - count,
        gold: [
          ...state.gold,
          GoldEntry(
            date: date,
            gameId: gameId,
            kind: GoldKind.income,
            amount: price,
            label: 'Vente de $count fragment(s) de malepierre',
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Francs-tireurs : entretien (lot B)
  // ---------------------------------------------------------------------------

  /// Livre de règles, « Hired Swords » : l'entretien est payé après chaque
  /// bataille, la première comprise. Francs-tireurs actifs dont l'entretien
  /// de la partie [gameId] n'est pas encore payé ; ceux engagés après cette
  /// partie n'y ont pas combattu et ne paient pas.
  List<WarriorState> upkeepDue(WarbandState state, String? gameId) => state.activeHiredSwords
      .where((w) => !upkeepPaid(state, w.id, gameId) && !_hiredDuring(state, w.id, gameId))
      .toList();

  bool _hiredDuring(WarbandState state, String warriorId, String? gameId) =>
      gameId != null &&
      state.gold.any((e) => e.kind == GoldKind.recruitment && e.warriorId == warriorId && e.gameId == gameId);

  /// Vrai si l'entretien de [warriorId] est déjà inscrit pour la partie.
  bool upkeepPaid(WarbandState state, String warriorId, String? gameId) =>
      gameId != null &&
      state.gold.any((e) => e.kind == GoldKind.upkeep && e.warriorId == warriorId && e.gameId == gameId);

  /// Paie l'entretien d'un franc-tireur (montant de sa fiche selon la bande,
  /// `CreationEngine.upkeep`). Refusé si le trésor ne suffit pas : il faut
  /// alors le laisser partir ([releaseHiredSword]). Un entretien qui ne se
  /// paie pas en or (malepierre, trésor) est inscrit pour 0 co, le joueur le
  /// règle lui-même.
  EngineResult payUpkeep(WarbandState state, String warriorId, {required DateTime date, String? gameId}) {
    final w = state.warrior(warriorId);
    if (w == null) return _reject(ViolationCode.unknownWarrior, 'Guerrier introuvable : « $warriorId ».');
    final hs = rules.hiredSwords[w.typeId];
    if (!state.isHiredSword(w.id) || hs == null) {
      return _reject(ViolationCode.notAHiredSword, 'Ce guerrier n\'est pas un franc-tireur.');
    }
    if (w.isRetired) return _reject(ViolationCode.warriorRetired, '${_name(state, w)} a déjà quitté la bande.');
    if (upkeepPaid(state, w.id, gameId)) {
      return _reject(ViolationCode.upkeepAlreadyPaid, 'L\'entretien de ${_name(state, w)} est déjà payé.');
    }
    final amount = creation.upkeep(state, hs) ?? 0;
    final gold = creation.treasury(state);
    if (amount > gold) {
      return _reject(
        ViolationCode.negativeTreasury,
        '${_name(state, w)} : entretien de $amount co, le trésor n\'a que $gold co. S\'il n\'est pas payé, il part.',
      );
    }
    final note = amount == 0 && hs.upkeepNote != null ? ' (${hs.upkeepNote})' : '';
    return Accepted(
      state.copyWith(
        gold: [
          ...state.gold,
          GoldEntry(
            date: date,
            gameId: gameId,
            kind: GoldKind.upkeep,
            amount: -amount,
            label: '${_name(state, w)}$note',
            warriorId: w.id,
          ),
        ],
      ),
    );
  }

  /// Le franc-tireur quitte la bande : entretien non payé (son expérience
  /// est perdue avec lui) ou engagé pour une seule bataille
  /// (`leavesAfterBattle`).
  EngineResult releaseHiredSword(WarbandState state, String warriorId, {required DateTime date, String? gameId}) {
    final w = state.warrior(warriorId);
    if (w == null) return _reject(ViolationCode.unknownWarrior, 'Guerrier introuvable : « $warriorId ».');
    if (!state.isHiredSword(w.id)) {
      return _reject(ViolationCode.notAHiredSword, 'Ce guerrier n\'est pas un franc-tireur.');
    }
    if (w.isRetired) return _reject(ViolationCode.warriorRetired, '${_name(state, w)} a déjà quitté la bande.');
    return Accepted(
      _replace(
        state,
        w.copyWith(
          advances: [
            ...w.advances,
            Advance.retirement(date: date, gameId: gameId, reason: RetirementReason.dismissed),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Succession du chef
  // ---------------------------------------------------------------------------

  /// Exception de la bande à la règle de succession, s'il y en a une.
  SuccessionException? successionException(WarbandState state) => creation.succession.exception(state);

  int _ld(WarbandState state, WarriorState w) => progression.currentStat(state, w, Stat.ld) ?? 0;

  /// Vrai si la bande s'effondre faute de successeur (ex. Morts-vivants sans
  /// Nécromancien) : chef absent, exception `collapsesWithoutSuccessor` et
  /// aucun Héros actif du type imposé.
  bool warbandCollapsed(WarbandState state) {
    if (creation.currentLeader(state) != null) return false;
    final ex = successionException(state);
    if (ex == null || !ex.collapsesWithoutSuccessor) return false;
    return !state.activeHeroes.any((h) => h.typeId == ex.successor);
  }

  /// Héros qui peuvent prendre la tête, classés selon progression.json >
  /// leaderSuccession (Livre de règles, Death of a leader) : meilleur
  /// Commandement, puis le plus d'XP. Exceptions de bande : type imposé
  /// en priorité (`successor`), types exclus (`neverLeader`), pas de
  /// successeur (`noSuccessor`) ou bande effondrée. Vide si la bande a un
  /// chef.
  List<WarriorState> successionRanking(WarbandState state) {
    if (creation.currentLeader(state) != null) return const [];
    final ex = successionException(state);
    if (ex != null && ex.noSuccessor) return const [];
    if (warbandCollapsed(state)) return const [];
    var heroes = state.activeHeroes.where((h) => !(ex?.neverLeader.contains(h.typeId) ?? false)).toList();
    final forced = ex?.successor;
    if (forced != null && heroes.any((h) => h.typeId == forced)) {
      heroes = heroes.where((h) => h.typeId == forced).toList();
    }
    return heroes..sort((a, b) {
      final byLd = _ld(state, b).compareTo(_ld(state, a));
      return byLd != 0 ? byLd : b.totalXp.compareTo(a.totalXp);
    });
  }

  /// Successeurs possibles : le premier du classement et ceux à égalité avec
  /// lui (même Commandement et même XP). Plusieurs : le joueur les départage
  /// au D6 (`tieRoll`), puis désigne le gagnant.
  List<WarriorState> successionCandidates(WarbandState state) {
    final ranking = successionRanking(state);
    if (ranking.isEmpty) return const [];
    final first = ranking.first;
    return [
      for (final w in ranking)
        if (_ld(state, w) == _ld(state, first) && w.totalXp == first.totalXp) w,
    ];
  }

  /// Vrai si plusieurs Héros sont à égalité (Cd et XP) : le joueur les
  /// départage au D6.
  bool successionTie(WarbandState state) => successionCandidates(state).length > 1;

  /// Désigne [warriorId] chef de la bande, quand le chef est retiré. Seul un
  /// des [successionCandidates] est accepté.
  EngineResult designateLeader(WarbandState state, String warriorId) {
    if (creation.currentLeader(state) != null) {
      return _reject(ViolationCode.leaderPresent, 'La bande a déjà un chef.');
    }
    final ex = successionException(state);
    if ((ex != null && ex.noSuccessor) || warbandCollapsed(state)) {
      return _reject(ViolationCode.wrongSuccessor, ex!.text);
    }
    final candidates = successionCandidates(state);
    if (candidates.any((w) => w.id == warriorId)) return Accepted(state.copyWith(leaderId: warriorId));
    final w = state.warrior(warriorId);
    if (w != null && (ex?.neverLeader.contains(w.typeId) ?? false)) {
      return _reject(ViolationCode.wrongSuccessor, ex!.text);
    }
    if (w != null &&
        ex?.successor != null &&
        w.typeId != ex!.successor &&
        state.activeHeroes.any((h) => h.typeId == ex.successor)) {
      return _reject(ViolationCode.wrongSuccessor, ex.text);
    }
    if (candidates.isEmpty) {
      return _reject(ViolationCode.wrongSuccessor, 'Aucun Héros ne peut prendre la tête de la bande.');
    }
    return _reject(
      ViolationCode.wrongSuccessor,
      'Le Héros au meilleur Commandement (puis le plus d\'XP) prend la tête de la bande : '
      '${candidates.map((c) => _name(state, c)).join(' ou ')}.',
    );
  }

  String _name(WarbandState state, WarriorState w) =>
      w.name.isNotEmpty ? w.name : rules.warband(state.typeId)!.warrior(w.typeId)!.name;

  // ---------------------------------------------------------------------------
  // Application des effets
  // ---------------------------------------------------------------------------

  /// Vrai si le moteur applique lui-même cet effet.
  bool _isAutomatic(WarbandState state, TableEffect e, {required WarriorState? warrior}) => switch (e.type) {
    EffectType.gold || EffectType.shards => true,
    // Objet du catalogue, ou objet libre (hors catalogue) : mis en réserve.
    EffectType.item => true,
    EffectType.xp => warrior != null || (e.who == 'leader' && creation.currentLeader(state) != null),
    EffectType.dead ||
    EffectType.stat ||
    EffectType.missGames ||
    EffectType.loseEquipment ||
    EffectType.captured ||
    EffectType.note => warrior != null,
    EffectType.multiple || EffectType.roll || EffectType.choice || EffectType.explorationBonus => false,
  };

  EngineResult _applyEffects(
    WarbandState state,
    List<ResolvedEffect> effects, {
    WarriorState? warrior,
    required DateTime date,
    String? gameId,
  }) {
    // L'or et l'équipement perdu ne se comptent qu'au journal d'or (V2-3).
    if (!state.started) {
      return _reject(ViolationCode.warbandNotStarted, 'La campagne de la bande n\'a pas commencé (écran Trésor).');
    }
    for (final r in effects) {
      final e = r.effect;
      if (e.type == EffectType.multiple || e.type == EffectType.roll || e.type == EffectType.choice) {
        return _reject(ViolationCode.unresolvedEffect, '« ${r.source} » : jet ou choix à saisir d\'abord.');
      }
      final needsAmount = switch (e.type) {
        EffectType.gold || EffectType.shards => true,
        EffectType.xp => true,
        _ => false,
      };
      if (needsAmount && _amount(r) == null) {
        return _reject(ViolationCode.unresolvedEffect, '« ${r.source} » : saisissez le résultat des dés.');
      }
    }

    var s = state;
    var w = warrior;
    final journal = <Advance>[];
    Advance injury(ResolvedEffect r, {Stat? stat, int value = 0, String? text}) =>
        Advance.injury(date: date, gameId: gameId, name: r.source, stat: stat, value: value, text: text ?? r.text);
    GoldEntry income(int amount, String label) =>
        GoldEntry(date: date, gameId: gameId, kind: GoldKind.income, amount: amount, label: label);

    for (final effect in effects) {
      final r = ResolvedEffect(effect.effect, amount: _amount(effect), source: effect.source, text: effect.text);
      final e = r.effect;
      switch (e.type) {
        case EffectType.gold:
          s = s.copyWith(gold: [...s.gold, income(r.amount!, r.source)]);
        case EffectType.shards:
          s = s.copyWith(wyrdstone: s.wyrdstone + r.amount!);
        case EffectType.item:
          // Objet trouvé, mis en réserve : objet du catalogue au prix de base
          // du comptoir (arme en gromril : multiple du prix de l'arme de base,
          // Livre de règles « 4 x Price »), sinon objet libre au nom de la
          // trouvaille, sans prix (retours de test du 30/12/2026).
          final count = r.amount ?? int.tryParse(e.count ?? '1') ?? 1;
          final cat = e.item == null ? null : rules.equipment[e.item];
          final OwnedItem item;
          final int base;
          if (cat == null) {
            item = OwnedItem(item: OwnedItem.customId, name: e.name ?? r.source, note: r.text.isEmpty ? null : r.text);
            base = 0;
          } else if (e.baseItem != null && cat.costMultiplier != null) {
            item = OwnedItem(item: cat.id, baseItem: e.baseItem);
            base = cat.costMultiplier! * (rules.equipment[e.baseItem]?.cost ?? 0);
          } else {
            item = OwnedItem(item: cat.id, pair: e.pair);
            base = (e.pair ? cat.costBrace : cat.cost) ?? 0;
          }
          s = s.copyWith(
            stash: [
              ...s.stash,
              for (var i = 0; i < count; i++) StashedItem(item: item, baseCost: base),
            ],
          );
        case EffectType.xp:
          final target = w ?? (e.who == 'leader' ? creation.currentLeader(s) : null);
          if (target == null) break;
          final gain = Advance.experience(date: date, gameId: gameId, xp: r.amount!);
          if (w != null) {
            journal.add(gain);
          } else {
            s = _replace(s, target.copyWith(advances: [...target.advances, gain]));
          }
        case EffectType.dead:
          if (w == null) break;
          journal.add(injury(r));
          journal.add(Advance.retirement(date: date, gameId: gameId, reason: RetirementReason.dead));
        case EffectType.stat:
          if (w == null) break;
          journal.add(injury(r, stat: e.stat, value: int.tryParse(e.value ?? '') ?? 0));
        case EffectType.missGames:
          if (w == null) break;
          final games = r.amount ?? int.tryParse(e.games ?? '') ?? 1;
          journal.add(injury(r, text: [if (r.text.isNotEmpty) r.text, 'Manque $games partie(s).'].join(' ')));
        case EffectType.loseEquipment:
          if (w == null) break;
          // Livre de règles : armes, armures et équipement perdus (sans
          // remboursement, la campagne a commencé).
          w = w.copyWith(equipment: const []);
          journal.add(injury(r));
        case EffectType.captured || EffectType.note:
          if (w == null) break;
          journal.add(injury(r));
        case EffectType.multiple || EffectType.roll || EffectType.choice || EffectType.explorationBonus:
          break;
      }
    }
    if (w != null) {
      final current = s.warrior(w.id)!;
      s = _replace(s, w.copyWith(advances: [...current.advances, ...journal]));
    }
    return Accepted(s);
  }

  static WarbandState _replace(WarbandState state, WarriorState w) => state.copyWith(
    heroes: [for (final h in state.heroes) h.id == w.id ? w : h],
    henchmen: [for (final h in state.henchmen) h.id == w.id ? w : h],
    hiredSwords: [for (final h in state.hiredSwords) h.id == w.id ? w : h],
  );

  static Rejected _reject(ViolationCode code, String message) => Rejected([RuleViolation(code, message)]);
}
