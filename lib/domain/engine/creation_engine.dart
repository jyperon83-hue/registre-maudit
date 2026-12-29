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
import '../models/rules/rules_catalog.dart';
import '../models/rules/warband_def.dart';
import '../models/warband/advance.dart';
import '../models/warband/warband_state.dart';
import 'creation_actions.dart';
import 'rule_violation.dart';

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

class CreationEngine {
  CreationEngine(this.rules);

  final RulesCatalog rules;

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
  EngineResult apply(WarbandState state, CreationAction action) {
    final def = _def(state);
    final candidate = _build(def, state, action);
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
    RemoveWarrior() || RemoveEquipment() || RemoveOption() => true,
    SetGroupSize(:final warriorId, :final size) => size < (state.warrior(warriorId)?.size ?? 0),
    _ => false,
  };

  /// Construit l'état résultant de l'action, après les contrôles de structure
  /// (ids, types). Les règles de jeu sont contrôlées ensuite, sur l'état obtenu.
  EngineResult _build(WarbandDef def, WarbandState state, CreationAction action) {
    switch (action) {
      case RecruitHero(:final id, :final typeId, :final name):
        final type = def.warrior(typeId);
        if (type == null) return _unknownType(typeId);
        if (!type.isHero) return _wrongKind(type, expectedHero: true);
        if (state.warrior(id) != null) return _duplicateId(id);
        return Accepted(
          state.copyWith(
            heroes: [
              ...state.heroes,
              WarriorState(id: id, typeId: typeId, name: name, startingXp: type.startingXp),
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
        if (state.isHero(w.id)) return _wrongKind(def.warrior(w.typeId)!, expectedHero: false);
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

      case AddOption(:final warriorId, :final optionId):
        final w = state.warrior(warriorId);
        if (w == null) return _unknownWarrior(warriorId);
        if (_retired(def, w) case final r?) return r;
        return Accepted(_replace(state, w.copyWith(options: [...w.options, optionId])));

      case RemoveOption(:final warriorId, :final optionId):
        final w = state.warrior(warriorId);
        if (w == null) return _unknownWarrior(warriorId);
        if (_retired(def, w) case final r?) return r;
        return Accepted(_replace(state, w.copyWith(options: w.options.where((o) => o != optionId).toList())));
    }
  }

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
    if (!state.activeHeroes.any((h) => h.typeId == leader.id)) {
      if (state.heroes.any((h) => h.typeId == leader.id)) {
        // Chef mort ou renvoyé : la succession n'est pas gérée par
        // l'application (hors périmètre V1, SPEC §2.5).
        out.add(
          RuleViolation(
            ViolationCode.leaderRetired,
            'Le chef de la bande (${leader.name}) est retiré : la bande n\'a plus de chef.',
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

    // Livre de règles : 6 Héros au maximum, chef compris.
    final heroes = state.activeHeroes.length;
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
    for (final type in def.henchmen) {
      final count = _typeCount(state, type);
      if (count == 0) continue;
      for (final c in type.constraints) {
        final ok = switch (c.type) {
          ConstraintType.requires => _typeCount(state, def.warrior(c.unit!)!) > 0,
          ConstraintType.maxNotMoreThan => count <= _typeCount(state, def.warrior(c.unit!)!),
          ConstraintType.maxPerUnits => count <= c.ratio! * _raceCount(def, state, c.races!),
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
    if (listId == null) return [v(ViolationCode.noEquipmentAllowed, 'ne peut porter aucun équipement.')];
    final list = def.equipmentLists[listId]!;

    final out = <RuleViolation>[];
    var melee = 0;
    var freeDaggerSeen = false;
    final missile = <String>[];
    for (final owned in w.equipment) {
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
      };
      first = false;
    }
    return total;
  }

  /// Coût d'un Héros, ou d'un groupe entier (coût d'une figurine × taille),
  /// figurines retirées comprises : leur or reste dépensé (SPEC §2.5).
  int warriorCost(WarbandState state, WarriorState w) => modelCost(_def(state), w) * w.size;

  /// Total dépensé pour la bande.
  int totalCost(WarbandState state) => state.allWarriors.fold(0, (sum, w) => sum + warriorCost(state, w));

  /// Or restant : l'or non dépensé est versé au trésor (Livre de règles).
  int treasury(WarbandState state) => state.startingGold - totalCost(state);

  /// Nombre de figurines actives (Héros + membres des groupes), sans les
  /// morts ni les renvoyés.
  int modelCount(WarbandState state) => state.allWarriors.fold(0, (sum, w) => sum + w.activeSize);

  /// Effectif maximum, augmenté par `maxWarriorsModifiers` (ex. +2 avec un
  /// Char de la peste).
  int maxWarriors(WarbandState state) {
    final def = _def(state);
    return def.maxWarriorsModifiers.fold(def.maxWarriors, (max, m) {
      final has = state.activeWarriors.any((w) => w.typeId == m.ifHas);
      return has ? max + m.add : max;
    });
  }

  /// Valeur de bande (F12, Livre de règles) : 5 points par guerrier, 20 par
  /// grande créature, plus le total des XP. Chaque membre actif d'un groupe
  /// compte, avec l'expérience du groupe ; les morts et les renvoyés ne
  /// comptent plus.
  int rating(WarbandState state) {
    final def = _def(state);
    final r = rules.progression.warbandRating;
    return state.allWarriors.fold(0, (sum, w) {
      final type = def.warrior(w.typeId)!;
      final perModel =
          (type.largeCreature ? r.pointsPerLargeCreature : r.pointsPerWarrior) + (r.plusTotalXp ? w.totalXp : 0);
      return sum + perModel * w.activeSize;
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
  );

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
