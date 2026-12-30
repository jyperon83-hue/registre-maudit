// Moteur de création de bande (lot L1), en Dart pur.
//
// Il prend un état de bande et une action, et renvoie un nouvel état ou la
// liste des règles enfreintes. Il calcule aussi coûts, trésor et valeur de
// bande, et la validation complète d'une bande (F06).
//
// Sources des règles : Livre de règles Mordheim (révision 2005), « Création
// d'une bande » et « Équipement », résumés dans docs/SPEC.md §2.1 et §2.2.
// Les valeurs propres à chaque bande viennent des fichiers JSON.

import '../models/rules/equipment.dart';
import '../models/rules/hired_sword.dart';
import '../models/rules/rules_catalog.dart';
import '../models/rules/warband_def.dart';
import '../models/warband/advance.dart';
import '../models/warband/warband_state.dart';
import 'creation_actions.dart';
import 'rule_violation.dart';
import 'succession.dart';

/// Résultat d'une action : nouvel état ou refus motivé.
sealed class EngineResult {
  const EngineResult();
}

final class Accepted extends EngineResult {
  const Accepted(this.state, {this.warnings = const []});
  final WarbandState state;

  /// Avertissements non bloquants (ex. maximum racial dépassé, SPEC §2.3) :
  /// l'action est acceptée, mais le joueur doit en être informé.
  final List<RuleViolation> warnings;
}

final class Rejected extends EngineResult {
  const Rejected(this.violations);
  final List<RuleViolation> violations;
}

/// Date et partie de campagne d'une saisie.
typedef _At = ({DateTime date, String? gameId});

class CreationEngine {
  CreationEngine(this.rules) : succession = Succession(rules);

  final RulesCatalog rules;

  /// Succession du chef (progression.json > leaderSuccession).
  final Succession succession;

  /// Livre de règles : 6 Héros au maximum, chef compris.
  static const maxHeroes = 6;

  /// Livre de règles : 2 armes de corps à corps au plus, en plus de la dague
  /// gratuite.
  static const maxMeleeWeapons = 2;

  /// Livre de règles : 2 armes de tir différentes au plus ; une paire de
  /// pistolets compte pour une arme.
  static const maxMissileWeapons = 2;

  static const _missileCategories = {EquipmentCategory.missile, EquipmentCategory.blackpowder};

  // ---------------------------------------------------------------------------
  // Création et actions
  // ---------------------------------------------------------------------------

  /// Nouvelle bande vide (F02). Le budget proposé est celui de la bande
  /// ([WarbandDef.startingGold]) ; [startingGold] permet de le modifier.
  EngineResult createWarband({required String typeId, required String name, int? startingGold}) {
    final def = rules.warband(typeId);
    if (def == null) {
      return Rejected([RuleViolation(ViolationCode.unknownWarbandType, 'Type de bande inconnu : « $typeId ».')]);
    }
    final gold = startingGold ?? def.startingGold;
    if (gold < 0) {
      return const Rejected([
        RuleViolation(ViolationCode.invalidStartingGold, 'Le budget de départ ne peut pas être négatif.'),
      ]);
    }
    return Accepted(WarbandState(typeId: typeId, name: name, startingGold: gold));
  }

  /// Applique [action] à [state].
  ///
  /// L'action est refusée si elle introduit une règle enfreinte qui ne l'était
  /// pas déjà (limite, budget, équipement…). Les manques encore admis pendant
  /// la création (pas de chef, trop peu de figurines) ne bloquent pas : ils
  /// sont signalés par [validate].
  ///
  /// Une fois la bande commencée ([WarbandState.started]), chaque dépense ou
  /// vente s'inscrit dans le journal d'or, daté de [date] (maintenant par
  /// défaut) et rattaché à la partie [gameId] (V2-3).
  EngineResult apply(WarbandState state, CreationAction action, {DateTime? date, String? gameId}) {
    final def = _def(state);
    final at = (date: date ?? DateTime.now(), gameId: gameId);
    var candidate = _build(def, state, action, at);
    if (candidate is Rejected) return candidate;
    if (state.started) candidate = _settle(def, state, (candidate as Accepted).state, action, at);
    if (candidate is Rejected) return candidate;
    final next = (candidate as Accepted).state;

    final before = limitViolations(state).map((v) => v.key).toSet();
    final introduced = limitViolations(next)
        .where((v) => !before.contains(v.key))
        // Retirer quelque chose reste toujours possible, même si une
        // contrainte de la bande est alors enfreinte (ex. renvoyer le
        // Dresseur d'ours) : la validation la signale.
        .where((v) => !(_isReduction(state, action) && v.code == ViolationCode.constraint))
        .toList();
    return introduced.isEmpty ? Accepted(next) : Rejected(introduced);
  }

  /// Action qui retire des figurines, des objets ou des options.
  static bool _isReduction(WarbandState state, CreationAction action) => switch (action) {
    RemoveWarrior() || RemoveEquipment() || RemoveOption() || SellFromStash() || DiscardFromStash() => true,
    SetGroupSize(:final warriorId, :final size) => size < (state.warrior(warriorId)?.size ?? 0),
    _ => false,
  };

  /// Construit l'état résultant de l'action, après les contrôles de structure
  /// (ids, types). Les règles de jeu sont contrôlées ensuite, sur l'état obtenu.
  EngineResult _build(WarbandDef def, WarbandState state, CreationAction action, _At at) {
    GoldEntry entry(GoldKind kind, int amount, String label) =>
        GoldEntry(date: at.date, gameId: at.gameId, kind: kind, amount: amount, label: label);
    switch (action) {
      case StartWarband():
        if (state.started) return _rejectStarted('La campagne de la bande a déjà commencé.');
        // Le trésor restant ouvre le journal d'or (les revenus déjà saisis y
        // sont déjà inscrits).
        final rest = state.startingGold - totalCost(state);
        return Accepted(state.copyWith(gold: [...state.gold, entry(GoldKind.start, rest, '')]));

      case AddGold(:final kind, :final amount, :final label):
        if (amount == 0 || !(kind == GoldKind.income || kind == GoldKind.adjustment)) {
          return const Rejected([RuleViolation(ViolationCode.invalidGold, 'Montant ou motif invalide.')]);
        }
        return Accepted(state.copyWith(gold: [...state.gold, entry(kind, amount, label)]));

      case BuyToStash(:final item, :final count, :final rarity, :final price):
        if (!state.started) return _notStarted;
        final cat = rules.equipment[item.item];
        if (cat == null || count < 1) {
          return Rejected([RuleViolation(ViolationCode.noSuchItem, 'Objet ou quantité invalide : « ${item.item} ».')]);
        }
        if (_rarityProblem(state, cat, rarity) case final r?) return r;
        // Comptoir commercial : prix de référence (la paire pour des
        // pistolets) ; un objet sans prix fixe demande le prix payé.
        final listed = item.pair ? cat.costBrace : cat.cost;
        if (listed == null && price == null) {
          return Rejected([
            RuleViolation(
              ViolationCode.priceRequired,
              '« ${cat.name} » n\'a pas de prix fixe : saisissez le prix payé.',
            ),
          ]);
        }
        final base = listed ?? price!;
        return Accepted(
          state.copyWith(
            stash: [
              ...state.stash,
              for (var i = 0; i < count; i++) StashedItem(item: item, baseCost: base),
            ],
            gold: [
              ...state.gold,
              entry(
                GoldKind.purchase,
                -(price ?? base) * count,
                '${count > 1 ? '$count × ' : ''}${cat.name} (réserve)',
              ),
            ],
          ),
        );

      case SellFromStash(:final index):
        if (!state.started) return _notStarted;
        if (index < 0 || index >= state.stash.length) return _noStashItem;
        final s = state.stash[index];
        if (s.item.isCustom) {
          return const Rejected([
            RuleViolation(
              ViolationCode.invalidCustomItem,
              'Un objet libre n\'a pas de prix : retirez-le, et notez sa vente en ajustement d\'or.',
            ),
          ]);
        }
        return Accepted(
          state.copyWith(
            stash: [...state.stash]..removeAt(index),
            gold: [...state.gold, entry(GoldKind.sale, _half(s.baseCost), '${_itemName(s.item)} (réserve)')],
          ),
        );

      case EquipFromStash(:final warriorId, :final index):
        if (!state.started) return _notStarted;
        final w = state.warrior(warriorId);
        if (w == null) return _unknownWarrior(warriorId);
        if (_retired(def, w) case final r?) return r;
        if (_hiredSwordEquipment(def, state, w) case final r?) return r;
        if (index < 0 || index >= state.stash.length) return _noStashItem;
        // Les nouveaux membres d'un groupe sont équipés comme les autres
        // (Livre de règles) : un exemplaire par figurine active.
        final wanted = state.stash[index].item;
        // Un objet libre (artefact) se donne seul, même à un groupe.
        final needed = wanted.isCustom ? 1 : w.activeSize;
        final matching = [
          index,
          for (var i = 0; i < state.stash.length; i++)
            if (i != index && state.stash[i].item == wanted) i,
        ].take(needed).toSet();
        if (matching.length < needed) {
          return Rejected([
            RuleViolation(
              ViolationCode.notEnoughStashItems,
              '${_label(w, def.warrior(w.typeId)!)} : il faut ${w.activeSize} « ${_itemName(wanted)} » dans la '
              'réserve (un par figurine), il y en a ${matching.length}.',
              subject: w.id,
            ),
          ]);
        }
        return Accepted(
          _replace(
            state.copyWith(
              stash: [
                for (final (i, s) in state.stash.indexed)
                  if (!matching.contains(i)) s,
              ],
            ),
            w.copyWith(equipment: [...w.equipment, wanted]),
          ),
        );

      case RecruitHero(:final id, :final typeId, :final name):
        final type = def.warrior(typeId);
        if (type == null) return _unknownType(typeId);
        if (!type.isHero) return _wrongKind(type, expectedHero: true);
        if (state.warrior(id) != null) return _duplicateId(id);
        // Livre de règles (Death of a leader) : on ne recrute pas de nouveau
        // chef une fois la bande commencée, sauf exception de la bande
        // (ex. Vampire des Morts-vivants, Prêtre skink des Hommes-lézards).
        if (type.isLeader && !succession.canRecruitLeader(state, typeId, currentGame: at.gameId)) {
          final rule = succession.exception(state)?.newLeader;
          return Rejected([
            RuleViolation(
              ViolationCode.newLeaderForbidden,
              rule?.type == typeId
                  ? '${type.name} : il ne peut être recruté qu\'après ${rule!.afterGames} partie(s) jouée(s) depuis '
                        'la mort du chef, et s\'il n\'y en a pas déjà un.'
                  : 'On ne peut pas recruter de nouveau chef (${type.name}) : un Héros prend la tête de la bande '
                        'après la partie.',
            ),
          ]);
        }
        return Accepted(
          state.copyWith(
            heroes: [
              ...state.heroes,
              WarriorState(id: id, typeId: typeId, name: name, startingXp: type.startingXp),
            ],
          ),
        );

      case HireSword(:final id, :final typeId, :final name, :final price):
        final hs = rules.hiredSwords[typeId];
        if (hs == null) return _unknownType(typeId);
        if (state.warrior(id) != null) return _duplicateId(id);
        // Fiche du franc-tireur : bandes qui peuvent l'engager.
        if (!hs.hiredBy.allows(def)) {
          return Rejected([
            RuleViolation(
              ViolationCode.hiredSwordNotAllowed,
              '${hs.name} ne peut pas être engagé par cette bande (${hs.hiredBy.text})',
              subject: hs.id,
            ),
          ]);
        }
        if (price != null && price < 0) {
          return const Rejected([RuleViolation(ViolationCode.invalidValue, 'Le prix ne peut pas être négatif.')]);
        }
        return Accepted(
          state.copyWith(
            hiredSwords: [
              ...state.hiredSwords,
              WarriorState(
                id: id,
                typeId: typeId,
                name: name,
                startingXp: hs.startingXp,
                hirePrice: price ?? hireCost(state, hs),
              ),
            ],
          ),
        );

      case RecruitHenchmen(:final id, :final typeId, :final size, :final name):
        final type = def.warrior(typeId);
        if (type == null) return _unknownType(typeId);
        if (type.isHero) return _wrongKind(type, expectedHero: false);
        if (state.warrior(id) != null) return _duplicateId(id);
        return Accepted(
          state.copyWith(
            henchmen: [
              ...state.henchmen,
              WarriorState(id: id, typeId: typeId, name: name, size: size, startingXp: type.startingXp),
            ],
          ),
        );

      case SetGroupSize(:final warriorId, :final size):
        final w = state.warrior(warriorId);
        if (w == null) return _unknownWarrior(warriorId);
        // Un homme de main promu Héros (« Le gars a du talent ») n'est plus un
        // groupe : il est rangé parmi les Héros.
        if (state.isHero(w.id) || state.isHiredSword(w.id)) {
          return _wrongKind(def.warrior(w.typeId)!, expectedHero: false);
        }
        // Les membres retirés restent achetés : on ne peut rendre que l'or
        // des membres encore actifs.
        if (size < w.retiredCount) {
          return Rejected([
            RuleViolation(
              ViolationCode.warriorRetired,
              '${_label(w, def.warrior(w.typeId)!)} : ${w.retiredCount} membre(s) retiré(s), leur or ne peut pas être rendu.',
              subject: w.id,
            ),
          ]);
        }
        return Accepted(_replace(state, w.copyWith(size: size)));

      case RemoveWarrior(:final warriorId):
        final w = state.warrior(warriorId);
        if (w == null) return _unknownWarrior(warriorId);
        // L'or des figurines mortes ou renvoyées est perdu (SPEC §2.5).
        if (w.retiredCount > 0) {
          return Rejected([
            RuleViolation(
              ViolationCode.warriorRetired,
              '${_label(w, def.warrior(w.typeId)!)} a des figurines retirées de la bande : son recrutement ne peut '
              'plus être annulé. Réintégrez-les d\'abord s\'il s\'agit d\'une erreur.',
              subject: w.id,
            ),
          ]);
        }
        return Accepted(
          state.copyWith(
            heroes: state.heroes.where((w) => w.id != warriorId).toList(),
            henchmen: state.henchmen.where((w) => w.id != warriorId).toList(),
            hiredSwords: state.hiredSwords.where((w) => w.id != warriorId).toList(),
          ),
        );

      case ReinstateWarrior(:final warriorId):
        final w = state.warrior(warriorId);
        if (w == null) return _unknownWarrior(warriorId);
        final last = w.advances.lastIndexWhere((a) => a is Retirement);
        if (last < 0) {
          return Rejected([
            RuleViolation(
              ViolationCode.notRetired,
              '${_label(w, def.warrior(w.typeId)!)} n\'a aucune figurine retirée.',
              subject: w.id,
            ),
          ]);
        }
        return Accepted(_replace(state, w.copyWith(advances: [...w.advances]..removeAt(last))));

      case AddEquipment(:final warriorId, :final item):
        final w = state.warrior(warriorId);
        if (w == null) return _unknownWarrior(warriorId);
        if (_retired(def, w) case final r?) return r;
        if (_hiredSwordEquipment(def, state, w) case final r?) return r;
        return Accepted(_replace(state, w.copyWith(equipment: [...w.equipment, item])));

      case RemoveEquipment(:final warriorId, :final index):
        final w = state.warrior(warriorId);
        if (w == null) return _unknownWarrior(warriorId);
        // L'équipement d'un guerrier retiré est perdu avec lui : le retirer
        // rendrait son or.
        if (_retired(def, w) case final r?) return r;
        if (index < 0 || index >= w.equipment.length) {
          return Rejected([
            RuleViolation(ViolationCode.noSuchItem, 'Objet introuvable dans l\'équipement.', subject: w.id),
          ]);
        }
        return Accepted(_replace(state, w.copyWith(equipment: [...w.equipment]..removeAt(index))));

      case AddCustomItem(:final warriorId, :final name, :final note):
        if (name.trim().isEmpty) {
          return const Rejected([RuleViolation(ViolationCode.invalidCustomItem, 'Donnez un nom à l\'objet.')]);
        }
        final item = OwnedItem(
          item: OwnedItem.customId,
          name: name.trim(),
          note: note.trim().isEmpty ? null : note.trim(),
        );
        if (warriorId == null) {
          if (!state.started) return _notStarted;
          return Accepted(
            state.copyWith(
              stash: [
                ...state.stash,
                StashedItem(item: item, baseCost: 0),
              ],
            ),
          );
        }
        final w = state.warrior(warriorId);
        if (w == null) return _unknownWarrior(warriorId);
        if (_retired(def, w) case final r?) return r;
        return Accepted(_replace(state, w.copyWith(equipment: [...w.equipment, item])));

      case DiscardFromStash(:final index):
        if (index < 0 || index >= state.stash.length) return _noStashItem;
        if (!state.stash[index].item.isCustom) {
          return const Rejected([
            RuleViolation(ViolationCode.invalidCustomItem, 'Seul un objet libre se retire sans être vendu.'),
          ]);
        }
        return Accepted(state.copyWith(stash: [...state.stash]..removeAt(index)));

      case AddOption(:final warriorId, :final optionId):
        final w = state.warrior(warriorId);
        if (w == null) return _unknownWarrior(warriorId);
        if (_retired(def, w) case final r?) return r;
        if (_hiredSwordEquipment(def, state, w) case final r?) return r;
        return Accepted(_replace(state, w.copyWith(options: [...w.options, optionId])));

      case RemoveOption(:final warriorId, :final optionId):
        final w = state.warrior(warriorId);
        if (w == null) return _unknownWarrior(warriorId);
        if (_retired(def, w) case final r?) return r;
        return Accepted(_replace(state, w.copyWith(options: w.options.where((o) => o != optionId).toList())));
    }
  }

  // ---------------------------------------------------------------------------
  // Bande commencée : journal d'or (V2-3)
  // ---------------------------------------------------------------------------

  /// Inscrit dans le journal d'or le prix d'une action de création appliquée
  /// à une bande commencée, ou la refuse si elle n'est plus possible.
  /// Sources : Livre de règles, « Trading » (rareté, vente à moitié prix) et
  /// « New recruits and existing Henchmen groups » ; voir common/trading.json.
  EngineResult _settle(WarbandDef def, WarbandState before, WarbandState next, CreationAction action, _At at) {
    Accepted pay(GoldKind kind, int amount, String label) => Accepted(
      next.copyWith(
        gold: [
          ...next.gold,
          GoldEntry(date: at.date, gameId: at.gameId, kind: kind, amount: amount, label: label),
        ],
      ),
    );
    String label(WarriorState w) => _label(w, def.warrior(w.typeId)!);

    switch (action) {
      case RecruitHero(:final id) || RecruitHenchmen(:final id):
        final w = next.warrior(id)!;
        return pay(GoldKind.recruitment, -warriorCost(next, w), label(w));

      case HireSword(:final id):
        // Livre de règles, « Hired Swords » : le prix d'engagement est payé
        // à l'embauche, l'entretien après chaque bataille.
        // L'id du franc-tireur dans la ligne : engagé après une partie, il
        // ne paie pas l'entretien de cette partie (PostBattleEngine.upkeepDue).
        final w = next.warrior(id)!;
        return Accepted(
          next.copyWith(
            gold: [
              ...next.gold,
              GoldEntry(
                date: at.date,
                gameId: at.gameId,
                kind: GoldKind.recruitment,
                amount: -(w.hirePrice ?? 0),
                label: label(w),
                warriorId: w.id,
              ),
            ],
          ),
        );

      case SetGroupSize(:final warriorId, :final size, :final recruitRoll):
        final old = before.warrior(warriorId)!;
        final added = size - old.size;
        if (added < 0) {
          return _rejectStarted(
            '${label(old)} : la campagne a commencé, l\'or des membres n\'est plus rendu. Retirez-les de la bande '
            '(mort ou renvoyé).',
          );
        }
        if (added == 0) return Accepted(next);
        // Livre de règles : 2D6 = expérience totale des recrues disponibles ;
        // chacune a l'expérience du groupe et coûte 2 co de plus par point.
        final xp = old.totalXp;
        if (xp > 0) {
          if (recruitRoll == null) {
            return Rejected([
              RuleViolation(
                ViolationCode.recruitRollMissing,
                '${label(old)} a $xp XP : saisissez le jet de 2D6 des recrues disponibles.',
                subject: old.id,
              ),
            ]);
          }
          if (added * xp > recruitRoll) {
            return Rejected([
              RuleViolation(
                ViolationCode.recruitRollTooLow,
                'Jet de $recruitRoll : ${added * xp} XP de recrues demandés ($added × $xp XP).',
                subject: old.id,
              ),
            ]);
          }
        }
        final perModel = modelCost(def, old) + rules.trading.newHenchmen.goldPerXp * xp;
        return pay(GoldKind.recruitment, -perModel * added, '${label(old)} : $added recrue(s)');

      case RemoveWarrior(:final warriorId):
        return _rejectStarted(
          '${label(before.warrior(warriorId)!)} : la campagne a commencé, son or n\'est plus rendu. Retirez-le de la '
          'bande (mort ou renvoyé).',
        );

      case AddEquipment(:final warriorId, :final item, :final rarity, :final price):
        final old = before.warrior(warriorId)!;
        final cat = rules.equipment[item.item];
        if (cat != null) {
          if (_rarityProblem(before, cat, rarity) case final r?) return r;
        }
        final w = next.warrior(warriorId)!;
        // Livre de règles : un groupe achète l'objet pour chacun de ses
        // membres (actifs).
        final perModel = price ?? (modelCost(def, w) - modelCost(def, old));
        return pay(GoldKind.purchase, -perModel * w.activeSize, '${_itemName(item)} — ${label(w)}');

      case RemoveEquipment(:final warriorId, :final index, :final toStash):
        final old = before.warrior(warriorId)!;
        final removed = old.equipment[index];
        // Objet libre : sans prix, il est mis en réserve ou simplement retiré.
        if (removed.isCustom) {
          return Accepted(
            toStash
                ? next.copyWith(
                    stash: [
                      ...next.stash,
                      StashedItem(item: removed, baseCost: 0),
                    ],
                  )
                : next,
          );
        }
        final basic = modelCost(def, old) - modelCost(def, next.warrior(warriorId)!);
        if (toStash) {
          // Livre de règles : l'équipement peut être gardé en réserve.
          return Accepted(
            next.copyWith(
              stash: [
                ...next.stash,
                for (var i = 0; i < old.activeSize; i++) StashedItem(item: removed, baseCost: basic),
              ],
            ),
          );
        }
        return pay(GoldKind.sale, _half(basic) * old.activeSize, '${_itemName(removed)} — ${label(old)}');

      case AddOption(:final warriorId, :final optionId):
        final old = before.warrior(warriorId)!;
        final w = next.warrior(warriorId)!;
        final perModel = modelCost(def, w) - modelCost(def, old);
        final name = def.purchasableOptions.values.expand((l) => l.items).where((o) => o.id == optionId).firstOrNull;
        return pay(GoldKind.purchase, -perModel * w.activeSize, '${name?.name ?? optionId} — ${label(w)}');

      case RemoveOption(:final warriorId):
        return _rejectStarted(
          '${label(before.warrior(warriorId)!)} : la campagne a commencé, une option achetée ne se rend plus.',
        );

      case ReinstateWarrior() ||
          StartWarband() ||
          AddGold() ||
          BuyToStash() ||
          SellFromStash() ||
          EquipFromStash() ||
          AddCustomItem() ||
          DiscardFromStash():
        return Accepted(next);
    }
  }

  /// Jet de rareté d'un objet rare (Livre de règles, « Availability ») :
  /// 2D6 ≥ N, modifié par les compétences du Héros qui cherche
  /// (common/trading.json, `rareItems.modifiers`). Les objets communs, ou de
  /// rareté non renseignée, s'achètent librement.
  Rejected? _rarityProblem(WarbandState state, EquipmentItem item, RarityRoll? rarity) {
    final level = item.rarity.level;
    if (level == null || (rarity?.exempt ?? false)) return null;
    if (rarity == null) {
      return Rejected([
        RuleViolation(
          ViolationCode.rarityRollMissing,
          '« ${item.name} » est Rare $level : saisissez le jet de rareté (2D6).',
          subject: item.id,
        ),
      ]);
    }
    var total = rarity.roll!;
    if (rarity.heroId case final id?) {
      if (!state.activeHeroes.any((h) => h.id == id)) return _unknownWarrior(id);
      final hero = state.warrior(id)!;
      for (final m in rules.trading.rareItems.modifiers) {
        if (hero.skills.any((s) => s.skillId == m.skill)) total += m.value;
      }
    }
    if (total < level) {
      return Rejected([
        RuleViolation(
          ViolationCode.rarityRollTooLow,
          '« ${item.name} » (Rare $level) : jet de $total, insuffisant.',
          subject: item.id,
        ),
      ]);
    }
    return null;
  }

  /// Or que coûte [action] (négatif : or reçu), `null` si elle est refusée :
  /// différence de trésor, donc juste avant comme après le début de la
  /// campagne (membres actifs, vente à moitié prix…).
  int? costOf(WarbandState state, CreationAction action) => switch (apply(state, action)) {
    Accepted(state: final next) => treasury(state) - treasury(next),
    Rejected() => null,
  };

  /// Jet de rareté total (2D6 + modificateurs du Héros), pour l'affichage.
  int rarityTotal(WarbandState state, int roll, String? heroId) {
    final hero = heroId == null ? null : state.warrior(heroId);
    return rules.trading.rareItems.modifiers.fold(
      roll,
      (t, m) => hero != null && hero.skills.any((s) => s.skillId == m.skill) ? t + m.value : t,
    );
  }

  /// Prix de revente (Livre de règles : moitié du prix de base, arrondie à
  /// l'inférieur, voir docs/REMARQUES.md).
  int _half(int cost) {
    final f = rules.trading.selling.fraction;
    return cost * f.numerator ~/ f.denominator;
  }

  /// Prix de revente d'un objet de prix de base [cost].
  int salePrice(int cost) => _half(cost);

  /// Prix de base, par figurine, de l'objet à la position [index] de
  /// l'équipement de [w] (ce que la revente rapporte à moitié).
  int itemBaseCost(WarbandState state, WarriorState w, int index) {
    final def = _def(state);
    return modelCost(def, w) - modelCost(def, w.copyWith(equipment: [...w.equipment]..removeAt(index)));
  }

  String _itemName(OwnedItem item) {
    final name = item.name ?? rules.equipment[item.item]?.name ?? item.item;
    return item.pair ? 'Paire de ${name.toLowerCase()}' : name;
  }

  static Rejected _rejectStarted(String message) => Rejected([RuleViolation(ViolationCode.warbandStarted, message)]);

  static const _notStarted = Rejected([
    RuleViolation(
      ViolationCode.warbandNotStarted,
      'La réserve et le comptoir s\'utilisent une fois la campagne de la bande commencée.',
    ),
  ]);

  static const _noStashItem = Rejected([
    RuleViolation(ViolationCode.noSuchStashItem, 'Objet introuvable dans la réserve.'),
  ]);

  // ---------------------------------------------------------------------------
  // Validation (F06)
  // ---------------------------------------------------------------------------

  /// Toutes les règles enfreintes par la bande, avec un message clair pour
  /// chacune. Liste vide : la bande est jouable.
  List<RuleViolation> validate(WarbandState state) {
    final def = _def(state);
    final out = limitViolations(state);

    // Livre de règles : une bande a exactement un chef.
    final leader = def.heroes.firstWhere((h) => h.isLeader);
    if (currentLeader(state) == null) {
      if (state.heroes.any((h) => h.typeId == leader.id)) {
        // Chef mort ou renvoyé : un successeur se désigne après la partie
        // (V2-4, progression.json > leaderSuccession).
        final ex = succession.exception(state);
        out.add(
          RuleViolation(
            ViolationCode.leaderRetired,
            ex != null && (ex.noSuccessor || ex.collapsesWithoutSuccessor)
                ? 'Le chef de la bande (${leader.name}) est retiré. ${ex.text}'
                : 'Le chef de la bande (${leader.name}) est retiré : désignez son successeur (après la partie).',
          ),
        );
      } else {
        out.add(RuleViolation(ViolationCode.missingLeader, 'La bande doit avoir un chef : ${leader.name}.'));
      }
    }

    // Livre de règles : 3 figurines au minimum.
    final models = modelCount(state);
    if (models < def.minWarriors) {
      out.add(
        RuleViolation(
          ViolationCode.tooFewWarriors,
          'La bande doit compter au moins ${def.minWarriors} figurines (actuellement $models).',
        ),
      );
    }

    // Minimum par type (le chef est déjà traité ci-dessus).
    for (final type in def.allWarriors.where((t) => !t.isLeader && t.min > 0)) {
      final count = _typeCount(state, type);
      if (count < type.min) {
        out.add(
          RuleViolation(
            ViolationCode.typeMinimum,
            '${type.name} : au moins ${type.min} (actuellement $count).',
            subject: type.id,
          ),
        );
      }
    }

    // Options obligatoires (ex. un Mutant a au moins une mutation).
    for (final w in state.activeWarriors) {
      final type = def.warrior(w.typeId)!;
      final opts = type.options;
      if (opts != null && w.options.length < opts.min) {
        out.add(
          RuleViolation(
            ViolationCode.optionsBelowMinimum,
            '${_label(w, type)} : au moins ${opts.min} option(s) parmi ${def.purchasableOptions[opts.list]!.name}.',
            subject: w.id,
          ),
        );
      }
    }
    return out;
  }

  /// Règles qu'une action ne doit jamais faire enfreindre : limites,
  /// contraintes, budget et équipement. Les figurines retirées (mortes ou
  /// renvoyées) ne comptent dans aucune limite ; leur coût reste dépensé.
  List<RuleViolation> limitViolations(WarbandState state) {
    final def = _def(state);
    final out = <RuleViolation>[];

    // Livre de règles : 6 Héros au maximum, chef compris. Un franc-tireur qui
    // remplace un Héros (`countsAsHero`) en fait partie.
    final heroes = state.activeHeroes.length + _heroLikeHiredSwords(state).length;
    if (heroes > maxHeroes) {
      out.add(
        RuleViolation(ViolationCode.tooManyHeroes, '$maxHeroes Héros au maximum, chef compris (actuellement $heroes).'),
      );
    }

    // Effectif maximum de la bande, éventuellement augmenté (ex. Char de la peste).
    final max = maxWarriors(state);
    final models = modelCount(state);
    if (models > max) {
      out.add(
        RuleViolation(
          ViolationCode.tooManyWarriors,
          'La bande ne peut pas dépasser $max figurines (actuellement $models).',
        ),
      );
    }

    // Limites par type (0-1, 0-2…). Pour les hommes de main, on compte les
    // figurines.
    for (final type in def.allWarriors) {
      final count = _typeCount(state, type);
      if (type.max != null && count > type.max!) {
        out.add(
          RuleViolation(
            ViolationCode.typeMaximum,
            '${type.name} : ${type.max} au maximum (actuellement $count).',
            subject: type.id,
          ),
        );
      }
    }

    for (final w in state.henchmen.where((w) => !w.isRetired)) {
      final type = def.warrior(w.typeId)!;
      // Livre de règles : groupes de 1 à 5 (bornes propres à chaque type),
      // membres actifs seulement.
      final gMax = type.groupMax;
      final size = w.activeSize;
      if (size < type.groupMin || (gMax != null && size > gMax)) {
        final range = gMax == null ? 'au moins ${type.groupMin}' : 'de ${type.groupMin} à $gMax';
        out.add(
          RuleViolation(
            ViolationCode.groupSize,
            '${_label(w, type)} : un groupe compte $range figurine(s) (demandé : $size).',
            subject: w.id,
          ),
        );
      }
    }

    out.addAll(_constraintViolations(def, state));
    out.addAll(_hiredSwordViolations(def, state));

    // L'équipement d'un guerrier retiré ne compte plus.
    for (final w in state.activeWarriors) {
      out.addAll(_equipmentViolations(def, w));
      out.addAll(_optionViolations(def, w));
    }

    // Le trésor ne doit jamais être négatif (F06).
    final gold = treasury(state);
    if (gold < 0) {
      out.add(RuleViolation(ViolationCode.negativeTreasury, 'Budget dépassé de ${-gold} co.'));
    }
    return out;
  }

  /// Contraintes propres aux bandes (`constraints` dans les données).
  List<RuleViolation> _constraintViolations(WarbandDef def, WarbandState state) {
    final out = <RuleViolation>[];
    for (final type in [...def.heroes, ...def.henchmen]) {
      final count = _typeCount(state, type);
      if (count == 0) continue;
      for (final c in type.constraints) {
        final ok = switch (c.type) {
          ConstraintType.requires => _typeCount(state, def.warrior(c.unit!)!) > 0,
          ConstraintType.maxNotMoreThan =>
            count <=
                [
                  for (final u in c.units ?? [c.unit!]) _typeCount(state, def.warrior(u)!),
                ].fold(0, (a, b) => a + b),
          // Par race (ex. Ostlanders) ou par type de guerrier (lot C, ex. 0-4 Hommes d'armes par Chevalier).
          ConstraintType.maxPerUnits =>
            count <=
                c.ratio! *
                    (c.races != null
                        ? _raceCount(def, state, c.races!)
                        : [
                            for (final u in c.units ?? [c.unit!]) _typeCount(state, def.warrior(u)!),
                          ].fold(0, (a, b) => a + b)),
        };
        if (!ok) out.add(RuleViolation(ViolationCode.constraint, '${type.name} : ${c.text}.', subject: type.id));
      }
    }
    return out;
  }

  /// Équipement d'un guerrier (F05, Livre de règles : équipement).
  List<RuleViolation> _equipmentViolations(WarbandDef def, WarriorState w) {
    if (w.equipment.isEmpty) return const [];
    final type = def.warrior(w.typeId)!;
    final label = _label(w, type);
    RuleViolation v(ViolationCode code, String message) => RuleViolation(code, '$label : $message', subject: w.id);

    final listId = type.equipmentList;
    if (listId == null) {
      return w.equipment.every((o) => o.isCustom)
          ? const []
          : [v(ViolationCode.noEquipmentAllowed, 'ne peut porter aucun équipement.')];
    }
    final list = def.equipmentLists[listId]!;

    final out = <RuleViolation>[];
    var melee = 0;
    var freeDaggerSeen = false;
    final missile = <String>[];
    for (final owned in w.equipment) {
      // Objet libre (artefact, objet de quête) : hors liste et hors limites.
      if (owned.isCustom) continue;
      final item = rules.equipment[owned.item];
      final entry = list.items.where((e) => e.item == owned.item).firstOrNull;
      final name = item?.name ?? owned.item;
      if (item == null || entry == null) {
        out.add(
          v(ViolationCode.itemNotInList, '« $name » ne fait pas partie de sa liste d\'équipement (${list.name}).'),
        );
        continue;
      }
      if (entry.restrictedTo != null && !entry.restrictedTo!.contains(type.id)) {
        out.add(v(ViolationCode.itemRestricted, '« $name » est réservé à d\'autres guerriers de la bande.'));
      }
      final restriction = type.equipmentRestriction;
      if (restriction != null &&
          (restriction.excludeItems.contains(item.id) || restriction.excludeCategories.contains(item.category))) {
        out.add(v(ViolationCode.itemExcluded, 'ne peut pas utiliser « $name » (${item.category.label}).'));
      }
      if (owned.pair && entry.costBrace == null) {
        out.add(v(ViolationCode.pairNotAvailable, '« $name » ne s\'achète pas par paire.'));
      }
      if (_baseItemProblem(list, entry, item, owned) case final problem?) {
        out.add(v(ViolationCode.invalidBaseItem, problem));
      }

      if (item.category == EquipmentCategory.melee) {
        // La première dague est gratuite et ne compte pas dans les 2 armes.
        if (entry.firstFree && !freeDaggerSeen) {
          freeDaggerSeen = true;
        } else {
          melee++;
        }
      } else if (_missileCategories.contains(item.category)) {
        missile.add(item.id);
      }
    }

    if (melee > maxMeleeWeapons) {
      out.add(
        v(
          ViolationCode.tooManyMeleeWeapons,
          '$maxMeleeWeapons armes de corps à corps au maximum, en plus de la dague gratuite (actuellement $melee).',
        ),
      );
    }
    if (missile.length > maxMissileWeapons) {
      out.add(
        v(
          ViolationCode.tooManyMissileWeapons,
          '$maxMissileWeapons armes de tir au maximum (actuellement ${missile.length}).',
        ),
      );
    }
    if (missile.toSet().length < missile.length) {
      out.add(
        v(
          ViolationCode.duplicateMissileWeapon,
          'les armes de tir doivent être différentes (une paire de pistolets compte pour une arme).',
        ),
      );
    }
    return out;
  }

  /// Objet au prix multiple (arme en gromril) : il faut une arme de base de la
  /// même liste et de la même catégorie, à prix fixe.
  String? _baseItemProblem(EquipmentList list, EquipmentEntry entry, EquipmentItem item, OwnedItem owned) {
    if (entry.costMultiplier == null) {
      return owned.baseItem == null ? null : '« ${item.name} » ne se décline pas à partir d\'une autre arme.';
    }
    final base = list.items.where((e) => e.item == owned.baseItem).firstOrNull;
    final baseItem = rules.equipment[owned.baseItem];
    if (base == null || baseItem == null || base.cost == null || baseItem.category != item.category) {
      return '« ${item.name} » doit préciser une arme de base de sa liste (${item.category.label}).';
    }
    return null;
  }

  List<RuleViolation> _optionViolations(WarbandDef def, WarriorState w) {
    if (w.options.isEmpty) return const [];
    final type = def.warrior(w.typeId)!;
    final label = _label(w, type);
    final opts = type.options;
    if (opts == null) {
      return [
        RuleViolation(ViolationCode.optionsNotAllowed, '$label : aucune option payante possible.', subject: w.id),
      ];
    }
    final list = def.purchasableOptions[opts.list]!;
    final out = <RuleViolation>[];
    for (final id in w.options.toSet()) {
      if (!list.items.any((o) => o.id == id)) {
        out.add(
          RuleViolation(ViolationCode.unknownOption, '$label : option inconnue « $id » (${list.name}).', subject: w.id),
        );
      }
    }
    if (w.options.toSet().length < w.options.length) {
      out.add(
        RuleViolation(
          ViolationCode.duplicateOption,
          '$label : la même option ne peut être prise qu\'une fois.',
          subject: w.id,
        ),
      );
    }
    return out;
  }

  // ---------------------------------------------------------------------------
  // Calculs : coûts, trésor, effectif, valeur de bande
  // ---------------------------------------------------------------------------

  /// Coût d'une figurine : recrutement, équipement et options.
  /// Les objets ou options invalides ne coûtent rien (ils sont signalés par la
  /// validation).
  int modelCost(WarbandDef def, WarriorState w) {
    final type = def.warrior(w.typeId)!;
    final list = type.equipmentList == null ? null : def.equipmentLists[type.equipmentList];
    var total = type.cost;
    var freeDaggerUsed = false;
    for (final owned in w.equipment) {
      final entry = list?.items.where((e) => e.item == owned.item).firstOrNull;
      if (entry == null) continue;
      // Données de bande : le premier exemplaire marqué `firstFree` (dague)
      // est gratuit.
      if (entry.firstFree && !freeDaggerUsed && !owned.pair) {
        freeDaggerUsed = true;
        continue;
      }
      total += _entryCost(list!, entry, owned);
    }
    total += _optionsCost(def, type, w.options);
    return total;
  }

  int _entryCost(EquipmentList list, EquipmentEntry entry, OwnedItem owned) {
    if (owned.pair) return entry.costBrace ?? 0;
    if (entry.costMultiplier != null) {
      // Données de bande : prix = multiple du prix de l'arme de base (gromril).
      final base = list.items.where((e) => e.item == owned.baseItem).firstOrNull;
      return entry.costMultiplier! * (base?.cost ?? 0);
    }
    return entry.cost ?? 0;
  }

  /// Options payantes : la première au prix indiqué, chaque suivante au
  /// double (`first_normal_then_double`, Livre de règles : mutations).
  int _optionsCost(WarbandDef def, WarriorDef type, List<String> chosen) {
    final opts = type.options;
    if (opts == null) return 0;
    final list = def.purchasableOptions[opts.list]!;
    var total = 0;
    var first = true;
    for (final id in chosen) {
      final option = list.items.where((o) => o.id == id).firstOrNull;
      if (option == null) continue;
      total += switch (list.pricing) {
        OptionPricing.firstNormalThenDouble => first ? option.cost : option.cost * 2,
        // Amélioration à prix fixe (ex. Sang d'Orque noir, Orques noirs, Nemesis Crown).
        OptionPricing.flat => option.cost,
      };
      first = false;
    }
    return total;
  }

  /// Coût d'un Héros, ou d'un groupe entier (coût d'une figurine × taille),
  /// figurines retirées comprises : leur or reste dépensé (SPEC §2.5).
  /// Franc-tireur : prix d'engagement payé.
  int warriorCost(WarbandState state, WarriorState w) =>
      state.isHiredSword(w.id) ? w.hirePrice ?? 0 : modelCost(_def(state), w) * w.size;

  /// Total dépensé pour la bande.
  int totalCost(WarbandState state) =>
      [...state.allWarriors, ...state.hiredSwords].fold(0, (sum, w) => sum + warriorCost(state, w));

  /// Prix d'engagement d'un franc-tireur pour cette bande : celui de sa fiche,
  /// ou d'une variante qui s'applique (ex. Mendiant : 15 co pour une bande
  /// maléfique) ; 0 s'il ne se paie pas en or.
  int hireCost(WarbandState state, HiredSwordDef hs) {
    for (final v in hs.costVariants) {
      if (v.hireCost != null && _variantApplies(state, v)) return v.hireCost!;
    }
    return hs.hireCost ?? 0;
  }

  /// Entretien d'un franc-tireur après une bataille, selon la bande (ex.
  /// Tueur de trolls : 20 co au lieu de 10 dans une bande avec des Elfes) ;
  /// `null` s'il n'en paie pas en or.
  int? upkeep(WarbandState state, HiredSwordDef hs) {
    for (final v in hs.costVariants) {
      if (v.upkeep != null && _variantApplies(state, v)) return v.upkeep;
    }
    return hs.upkeep;
  }

  bool _variantApplies(WarbandState state, CostVariant v) {
    final def = _def(state);
    if (v.ifWarbands case final ids? when ids.contains(def.id)) return true;
    if (v.ifTags case final tags? when def.tags.any(tags.contains)) return true;
    if (v.ifRace case final race?) {
      return [...state.activeWarriors, ...state.activeHiredSwords].any((w) => def.warrior(w.typeId)?.race == race);
    }
    return false;
  }

  /// Francs-tireurs actifs qui remplacent un Héros (`countsAsHero`).
  List<WarriorState> _heroLikeHiredSwords(WarbandState state) =>
      state.activeHiredSwords.where((w) => rules.hiredSwords[w.typeId]?.countsAsHero ?? false).toList();

  /// Livre de règles, « Hired Swords » : un seul franc-tireur de chaque type ;
  /// fiches : francs-tireurs incompatibles (`excludes`).
  List<RuleViolation> _hiredSwordViolations(WarbandDef def, WarbandState state) {
    final out = <RuleViolation>[];
    final active = state.activeHiredSwords;
    final types = active.map((w) => w.typeId).toList();
    for (final typeId in types.toSet()) {
      final hs = rules.hiredSwords[typeId];
      if (hs == null) continue;
      if (types.where((t) => t == typeId).length > 1) {
        out.add(RuleViolation(ViolationCode.hiredSwordDuplicate, '${hs.name} : un seul par bande.', subject: typeId));
      }
      for (final other in hs.excludes.where(types.contains)) {
        out.add(
          RuleViolation(
            ViolationCode.hiredSwordExcluded,
            '${hs.name} ne rejoint jamais une bande qui a un ${rules.hiredSwords[other]?.name ?? other}.',
            subject: typeId,
          ),
        );
      }
    }
    return out;
  }

  /// Objets proposés au comptoir à cette bande : tout le catalogue (livre de
  /// règles : « The chart lists all the equipment available »), sauf les
  /// objets réservés à d'autres bandes (disponibilité « … only », V2-5).
  Iterable<EquipmentItem> tradingPostItems(WarbandState state) =>
      rules.equipment.values.where((item) => item.warbands.isEmpty || item.warbands.contains(state.typeId));

  /// Or restant : l'or non dépensé est versé au trésor (Livre de règles).
  /// Bande commencée : somme du journal d'or, qui s'ouvre sur le trésor
  /// restant au début de la campagne (V2-3).
  int treasury(WarbandState state) {
    final journal = state.gold.fold(0, (sum, e) => sum + e.amount);
    return state.started ? journal : state.startingGold - totalCost(state) + journal;
  }

  /// Chef actuel : le Héros désigné après une succession (V2-4), sinon le
  /// Héros actif du type chef ; `null` si la bande n'a plus de chef.
  ///
  /// Un Héros actif du type chef passe avant le Héros désigné : un nouveau
  /// chef recruté reprend la tête (ex. Morts-vivants : le Vampire, et le
  /// Nécromancien perd la capacité Chef).
  WarriorState? currentLeader(WarbandState state) {
    final leader = _def(state).heroes.firstWhere((h) => h.isLeader);
    final byType = state.activeHeroes.where((h) => h.typeId == leader.id).firstOrNull;
    if (byType != null) return byType;
    if (state.leaderId case final id?) {
      return state.activeHeroes.where((h) => h.id == id).firstOrNull;
    }
    return null;
  }

  /// Nombre de figurines actives (Héros + membres des groupes), sans les
  /// morts ni les renvoyés.
  int modelCount(WarbandState state) =>
      state.allWarriors.fold(0, (sum, w) => sum + w.activeSize) + _heroLikeHiredSwords(state).length;

  /// Effectif maximum, augmenté par `maxWarriorsModifiers` (ex. +2 avec un
  /// Char de la peste).
  int maxWarriors(WarbandState state) {
    final def = _def(state);
    final base = def.maxWarriorsModifiers.fold(def.maxWarriors, (max, m) {
      // Un guerrier du type, ou une option achetée (ex. Don d'Abhorash, Dragons de sang : +1).
      final has = state.activeWarriors.any((w) => w.typeId == m.ifHas || w.options.contains(m.ifHas));
      return has ? max + m.add : max;
    });
    // Fiche du franc-tireur (ex. Éclaireur halfling, Cuisinier : +1).
    return state.activeHiredSwords.fold(base, (max, w) => max + (rules.hiredSwords[w.typeId]?.warbandSizeBonus ?? 0));
  }

  /// Valeur de bande (F12, Livre de règles) : 5 points par guerrier, 20 par
  /// grande créature, plus le total des XP. Chaque membre actif d'un groupe
  /// compte, avec l'expérience du groupe ; les morts et les renvoyés ne
  /// comptent plus.
  int rating(WarbandState state) {
    final def = _def(state);
    final r = rules.progression.warbandRating;
    final warriors = state.allWarriors.fold(0, (sum, w) {
      final type = def.warrior(w.typeId)!;
      final perModel =
          (type.largeCreature ? r.pointsPerLargeCreature : r.pointsPerWarrior) + (r.plusTotalXp ? w.totalXp : 0);
      return sum + perModel * w.activeSize;
    });
    // Fiche du franc-tireur : « +N points, plus 1 point par point
    // d'expérience » ; sans valeur donnée (Héros de remplacement), comme un
    // Héros.
    return state.activeHiredSwords.fold(warriors, (sum, w) {
      final hs = rules.hiredSwords[w.typeId];
      return sum + (hs?.rating ?? r.pointsPerWarrior) + w.totalXp;
    });
  }

  // ---------------------------------------------------------------------------
  // Utilitaires
  // ---------------------------------------------------------------------------

  WarbandDef _def(WarbandState state) =>
      rules.warband(state.typeId) ?? (throw ArgumentError('Type de bande inconnu : ${state.typeId}'));

  /// Nombre de figurines du type. Un homme de main promu Héros (« Le gars a
  /// du talent ») reste une figurine de son type : la promotion ne change
  /// donc aucune limite par type. Seules les figurines actives comptent.
  int _typeCount(WarbandState state, WarriorDef type) =>
      state.allWarriors.where((w) => w.typeId == type.id).fold(0, (s, w) => s + w.activeSize);

  int _raceCount(WarbandDef def, WarbandState state, List<String> races) =>
      state.allWarriors.where((w) => races.contains(def.warrior(w.typeId)!.race)).fold(0, (s, w) => s + w.activeSize);

  /// Refus pour un guerrier entièrement retiré : son équipement et ses options
  /// ne se modifient plus.
  static Rejected? _retired(WarbandDef def, WarriorState w) => w.isRetired
      ? Rejected([
          RuleViolation(
            ViolationCode.warriorRetired,
            '${_label(w, def.warrior(w.typeId)!)} est retiré de la bande.',
            subject: w.id,
          ),
        ])
      : null;

  static String _label(WarriorState w, WarriorDef type) => w.name.isEmpty ? type.name : '${w.name} (${type.name})';

  static WarbandState _replace(WarbandState state, WarriorState w) => state.copyWith(
    heroes: [for (final h in state.heroes) h.id == w.id ? w : h],
    henchmen: [for (final h in state.henchmen) h.id == w.id ? w : h],
    hiredSwords: [for (final h in state.hiredSwords) h.id == w.id ? w : h],
  );

  /// Livre de règles, « Hired Swords » : on ne peut ni acheter ni vendre
  /// l'équipement d'un franc-tireur (sauf l'Assassin impérial, Maître
  /// d'armes : voir REMARQUES). Les objets libres restent possibles.
  static Rejected? _hiredSwordEquipment(WarbandDef def, WarbandState state, WarriorState w) => state.isHiredSword(w.id)
      ? Rejected([
          RuleViolation(
            ViolationCode.hiredSwordEquipment,
            '${_label(w, def.warrior(w.typeId)!)} : on ne peut ni acheter ni vendre l\'équipement d\'un franc-tireur.',
            subject: w.id,
          ),
        ])
      : null;

  static Rejected _unknownType(String typeId) =>
      Rejected([RuleViolation(ViolationCode.unknownWarriorType, 'Type de guerrier inconnu : « $typeId ».')]);

  static Rejected _unknownWarrior(String id) =>
      Rejected([RuleViolation(ViolationCode.unknownWarrior, 'Guerrier introuvable : « $id ».', subject: id)]);

  static Rejected _duplicateId(String id) =>
      Rejected([RuleViolation(ViolationCode.duplicateWarriorId, 'Identifiant déjà utilisé : « $id ».', subject: id)]);

  static Rejected _wrongKind(WarriorDef type, {required bool expectedHero}) => Rejected([
    RuleViolation(
      ViolationCode.wrongWarriorKind,
      '${type.name} ${expectedHero ? 'n\'est pas un Héros' : 'n\'est pas un homme de main'}.',
      subject: type.id,
    ),
  ]);
}
