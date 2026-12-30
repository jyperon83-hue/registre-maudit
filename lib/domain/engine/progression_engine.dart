// Moteur de progression (lot L3), en Dart pur.
//
// Décision du 2 décembre 2026 (SPEC §2.3) : le joueur suit lui-même les
// seuils d'XP, lance ses dés et consulte les tables de progression du livre
// de règles. Ce moteur ne détecte aucun seuil, n'applique aucune table et ne
// lance aucun dé : il contrôle et enregistre ce que le joueur saisit, dans le
// journal du guerrier, et en déduit le profil courant.
//
// Sources : Livre de règles Mordheim (révision 2005), « Expérience » (+1 XP
// de survie, « Le gars a du talent », maximums raciaux), résumé dans
// docs/SPEC.md §2.3. Les valeurs viennent de assets/rules/common/progression.json.

import '../models/rules/progression_rules.dart';
import '../models/rules/rules_catalog.dart';
import '../models/rules/skills.dart';
import '../models/rules/stat.dart';
import '../models/rules/warband_def.dart';
import '../models/warband/advance.dart';
import '../models/warband/warband_state.dart';
import 'creation_engine.dart';
import 'progression_actions.dart';
import 'rule_violation.dart';
import 'succession.dart';

class ProgressionEngine {
  ProgressionEngine(this.rules) : _succession = Succession(rules);

  final RulesCatalog rules;
  final Succession _succession;

  ProgressionRules get _progression => rules.progression;

  /// Livre de règles : XP proposés par défaut à chaque survivant (+1).
  int get survivalXp => _progression.survivalXp;

  /// Applique la saisie [action] à [state].
  ///
  /// Refus (rien n'est modifié) : guerrier qui ne gagne pas d'expérience,
  /// compétence hors des listes autorisées, sort hors de la liste, promotion
  /// impossible… Avertissements non bloquants dans [Accepted.warnings] :
  /// maximum racial dépassé, limite de progression d'un homme de main,
  /// restriction écrite d'une compétence.
  EngineResult apply(WarbandState state, ProgressionAction action) {
    final def = _def(state);
    return switch (action) {
      RecordExperience() => _recordExperience(def, state, action),
      AddStatGain() => _addStatGain(def, state, action),
      AddSkill() => _addSkill(def, state, action),
      AddSpell() => _addSpell(def, state, action),
      AddStartingSpell() => _addStartingSpell(def, state, action),
      PromoteHenchman() => _promote(def, state, action),
      RetireWarrior() => _retire(def, state, action),
    };
  }

  // ---------------------------------------------------------------------------
  // F07 : statut (SPEC §2.5, mort ou renvoyé)
  // ---------------------------------------------------------------------------

  EngineResult _retire(WarbandDef def, WarbandState state, RetireWarrior action) {
    final w = state.warrior(action.warriorId);
    if (w == null) return _unknownWarrior(action.warriorId);
    final type = def.warrior(w.typeId)!;
    if (w.isRetired) return Rejected([_error(ViolationCode.warriorRetired, w, type, 'est déjà retiré de la bande.')]);
    if (action.count < 1 || action.count > w.activeSize || (state.advancesAsHero(w.id) && action.count != 1)) {
      return Rejected([
        _error(
          ViolationCode.invalidRetirement,
          w,
          type,
          'on ne peut retirer que 1 à ${w.activeSize} figurine(s) (demandé : ${action.count}).',
        ),
      ]);
    }
    final entry = Advance.retirement(
      date: action.date,
      gameId: action.gameId,
      count: action.count,
      reason: action.reason,
    );
    return Accepted(_append(state, w.id, entry));
  }

  /// Refus d'une saisie de progression pour un guerrier retiré.
  static Rejected? _retired(WarriorState w, WarriorDef type) =>
      w.isRetired ? Rejected([_error(ViolationCode.warriorRetired, w, type, 'est retiré de la bande.')]) : null;

  // ---------------------------------------------------------------------------
  // F08 : expérience
  // ---------------------------------------------------------------------------

  EngineResult _recordExperience(WarbandDef def, WarbandState state, RecordExperience action) {
    final errors = <RuleViolation>[];
    var next = state;
    for (final MapEntry(key: id, value: xp) in action.gains.entries) {
      if (xp == 0) continue;
      final w = state.warrior(id);
      if (w == null) return _unknownWarrior(id);
      final type = def.warrior(w.typeId)!;
      if (w.isRetired) {
        errors.add(_error(ViolationCode.warriorRetired, w, type, 'est retiré de la bande.'));
      } else if (xp < 0) {
        errors.add(_error(ViolationCode.invalidValue, w, type, 'les XP gagnés ne peuvent pas être négatifs.'));
      } else if (!type.gainsXp) {
        // Données de bande (`gainsXp: false`) : animaux, créatures…
        errors.add(_error(ViolationCode.noExperience, w, type, 'ne gagne pas d\'expérience.'));
      } else {
        next = _append(next, w.id, Advance.experience(date: action.date, gameId: action.gameId, xp: xp));
      }
    }
    if (errors.isNotEmpty) return Rejected(errors);
    if (identical(next, state)) {
      return const Rejected([RuleViolation(ViolationCode.nothingToRecord, 'Aucune expérience saisie.')]);
    }
    return Accepted(next);
  }

  // ---------------------------------------------------------------------------
  // F09 : gains de caractéristiques
  // ---------------------------------------------------------------------------

  EngineResult _addStatGain(WarbandDef def, WarbandState state, AddStatGain action) {
    final w = state.warrior(action.warriorId);
    if (w == null) return _unknownWarrior(action.warriorId);
    final type = def.warrior(w.typeId)!;
    if (_retired(w, type) case final r?) return r;
    if (action.value <= 0) {
      return Rejected([_error(ViolationCode.invalidValue, w, type, 'un gain de caractéristique est d\'au moins +1.')]);
    }
    if (!type.gainsXp) {
      return Rejected([
        _error(ViolationCode.noExperience, w, type, 'ne gagne pas d\'expérience, donc aucune progression.'),
      ]);
    }

    final warnings = <RuleViolation>[];
    final stat = action.stat;

    // Livre de règles : maximums raciaux. Le joueur reste maître de sa
    // saisie (SPEC §2.3) : simple avertissement.
    final base = type.profile[stat];
    final max = racialMaximum(type);
    final after = base == null ? null : currentStat(state, w, stat)! + action.value;
    if (after != null && max != null && after > max[stat]) {
      warnings.add(
        _error(
          ViolationCode.racialMaximum,
          w,
          type,
          '${stat.label} $after dépasse le maximum racial (${max.name} : ${max[stat]}).',
        ),
      );
    }

    // progression.json > henchmanMaxIncreasePerStat : limite de progression
    // d'une caractéristique pour un homme de main. Avertissement seulement.
    final cap = _progression.henchmanMaxIncreasePerStat;
    final total = (w.statGains[stat] ?? 0) + action.value;
    if (!state.advancesAsHero(w.id) && total > cap) {
      warnings.add(
        _error(
          ViolationCode.henchmanStatLimit,
          w,
          type,
          'un homme de main ne gagne que +$cap en ${stat.label} au maximum (total saisi : +$total).',
        ),
      );
    }

    final gain = Advance.stat(date: action.date, gameId: action.gameId, stat: stat, value: action.value);
    return Accepted(_append(state, w.id, gain), warnings: warnings);
  }

  /// Valeur courante d'une caractéristique : profil de base (JSON) + gains
  /// saisis + blessures graves (V2-4). `null` si elle n'est pas un nombre
  /// fixe (ex. mouvement « 2D6 »).
  int? currentStat(WarbandState state, WarriorState w, Stat stat) {
    final base = _def(state).warrior(w.typeId)!.profile[stat];
    return base == null ? null : base + (w.statGains[stat] ?? 0) + (w.injuryModifiers[stat] ?? 0);
  }

  /// Maximums raciaux du type, `null` si la race n'en a pas.
  RacialMaximum? racialMaximum(WarriorDef type) => _progression.racialMaximums[type.race];

  /// Caractéristiques du profil courant au-delà du maximum racial.
  Set<Stat> statsOverMaximum(WarbandState state, WarriorState w) {
    final max = racialMaximum(_def(state).warrior(w.typeId)!);
    if (max == null) return const {};
    return {
      for (final stat in Stat.values)
        if (currentStat(state, w, stat) case final value? when value > max[stat]) stat,
    };
  }

  // ---------------------------------------------------------------------------
  // F11 : compétences et sorts
  // ---------------------------------------------------------------------------

  /// Listes de compétences dans lesquelles ce guerrier peut choisir : celles
  /// de son type pour un Héros ou un franc-tireur (sa fiche), celles choisies
  /// à la promotion pour un homme de main promu, aucune pour un homme de main.
  List<String> allowedSkillLists(WarbandState state, WarriorState w) {
    if (!state.advancesAsHero(w.id)) return const [];
    if (w.promotion case final promotion?) return promotion.skillLists;
    return _def(state).warrior(w.typeId)!.skillLists;
  }

  EngineResult _addSkill(WarbandDef def, WarbandState state, AddSkill action) {
    final w = state.warrior(action.warriorId);
    if (w == null) return _unknownWarrior(action.warriorId);
    final type = def.warrior(w.typeId)!;
    if (_retired(w, type) case final r?) return r;
    if (!state.advancesAsHero(w.id)) {
      return Rejected([_error(ViolationCode.notAHero, w, type, 'seuls les Héros apprennent des compétences.')]);
    }

    // Livre de règles : un Héros choisit ses compétences dans les listes
    // accessibles à son type.
    final allowed = allowedSkillLists(state, w);
    final list = allowed.contains(action.listId) ? rules.skillList(def, action.listId) : null;
    final skill = list?.skills.where((s) => s.id == action.skillId).firstOrNull;
    if (list == null || skill == null) {
      final names = allowed.map((id) => rules.skillList(def, id)?.name ?? id).join(', ');
      return Rejected([
        _error(
          ViolationCode.skillNotAllowed,
          w,
          type,
          'cette compétence n\'est pas dans ses listes autorisées (${names.isEmpty ? 'aucune' : names}).',
        ),
      ]);
    }
    if (w.skills.any((s) => s.skillId == skill.id)) {
      return Rejected([_error(ViolationCode.duplicateSkill, w, type, 'possède déjà « ${skill.name} ».')]);
    }

    // Les restrictions des compétences sont du texte libre (« Chef
    // uniquement »…) : elles sont rappelées au joueur, sans blocage.
    final warnings = [
      if (skill.restriction case final restriction?)
        _error(ViolationCode.skillRestriction, w, type, '« ${skill.name} » : $restriction.'),
    ];
    final gain = Advance.skill(
      date: action.date,
      gameId: action.gameId,
      skillId: skill.id,
      listId: list.id ?? action.listId,
    );
    return Accepted(_append(state, w.id, gain), warnings: warnings);
  }

  /// Liste de sorts du guerrier, `null` s'il n'en lance pas.
  SpellList? spellList(WarbandState state, WarriorState w) {
    if (!state.advancesAsHero(w.id)) return null;
    final id = _def(state).warrior(w.typeId)!.spellList ?? _learnedLeaderList(state, w);
    return id == null ? null : rules.spellLists[id];
  }

  /// Liste de sorts du chef d'origine, pour un successeur qui peut apprendre
  /// la magie (progression.json > leaderSuccession, `learnMagic` : Sœurs de
  /// Sigmar, Culte des Possédés, Carnaval du Chaos) : « au lieu de lancer sur
  /// la table de progression la première fois qu'il y a droit ». Ouverte tant
  /// que le successeur n'a saisi aucune progression depuis la mort du chef,
  /// et gardée s'il a appris un sort.
  String? _learnedLeaderList(WarbandState state, WarriorState w) {
    final ex = _succession.exception(state);
    if (ex == null || !ex.learnMagic || state.leaderId != w.id || w.isRetired) return null;
    final leader = _succession.leaderType(state);
    if (state.activeHeroes.any((h) => h.typeId == leader.id)) return null;
    if (w.spells.isNotEmpty) return leader.spellList;
    final death = _succession.leaderDeath(state);
    final advanced = w.advances.any(
      (a) => (a is StatGain || a is SkillGain || a is SpellGain) && (death == null || !a.date.isBefore(death.date)),
    );
    return advanced ? null : leader.spellList;
  }

  EngineResult _addSpell(WarbandDef def, WarbandState state, AddSpell action) {
    final w = state.warrior(action.warriorId);
    if (w == null) return _unknownWarrior(action.warriorId);
    final type = def.warrior(w.typeId)!;
    if (_retired(w, type) case final r?) return r;
    final list = spellList(state, w);
    if (list == null) {
      return Rejected([_error(ViolationCode.noSpells, w, type, 'ne lance ni sort ni prière.')]);
    }
    final spell = list.spells.where((s) => s.id == action.spellId).firstOrNull;
    if (spell == null) {
      return Rejected([
        _error(ViolationCode.spellNotInList, w, type, 'ce sort n\'est pas dans sa liste (${list.name}).'),
      ]);
    }
    if (w.spells.any((s) => s.spellId == spell.id)) {
      return Rejected([_error(ViolationCode.duplicateSpell, w, type, 'connaît déjà « ${spell.name} ».')]);
    }
    return Accepted(_append(state, w.id, Advance.spell(date: action.date, gameId: action.gameId, spellId: spell.id)));
  }

  /// Sorts de départ encore à choisir (V2-1) : `startingSpells` du type moins
  /// ceux déjà saisis. 0 si le type n'en a pas, ou si la donnée manque.
  int missingStartingSpells(WarbandState state, WarriorState w) {
    if (w.isRetired || spellList(state, w) == null) return 0;
    final count = _def(state).warrior(w.typeId)!.startingSpells ?? 0;
    final chosen = w.spells.where((s) => s.starting).length;
    return count > chosen ? count - chosen : 0;
  }

  EngineResult _addStartingSpell(WarbandDef def, WarbandState state, AddStartingSpell action) {
    final w = state.warrior(action.warriorId);
    if (w == null) return _unknownWarrior(action.warriorId);
    final type = def.warrior(w.typeId)!;
    if (_retired(w, type) case final r?) return r;
    final list = spellList(state, w);
    if (list == null) return Rejected([_error(ViolationCode.noSpells, w, type, 'ne lance ni sort ni prière.')]);
    // Données de bande : `startingSpells` (règle générale de la Magie : un
    // sort de départ tiré au hasard, Livre de règles).
    if (missingStartingSpells(state, w) == 0) {
      return Rejected([
        _error(
          ViolationCode.noStartingSpellLeft,
          w,
          type,
          'a déjà tous ses sorts de départ (${type.startingSpells ?? 0}).',
        ),
      ]);
    }
    final spell = list.spells.where((s) => s.id == action.spellId).firstOrNull;
    if (spell == null) {
      return Rejected([
        _error(ViolationCode.spellNotInList, w, type, 'ce sort n\'est pas dans sa liste (${list.name}).'),
      ]);
    }
    if (w.spells.any((s) => s.spellId == spell.id)) {
      return Rejected([_error(ViolationCode.duplicateSpell, w, type, 'connaît déjà « ${spell.name} ».')]);
    }
    final entry = Advance.spell(date: action.date, gameId: action.gameId, spellId: spell.id, starting: true);
    return Accepted(_append(state, w.id, entry));
  }

  // ---------------------------------------------------------------------------
  // F10 : « Le gars a du talent »
  // ---------------------------------------------------------------------------

  /// Listes proposées à un homme de main promu : celles des Héros de la
  /// bande, restreintes par `ladsGotTalentSkillLists` du type (ex. Ogre :
  /// Combat et Force uniquement).
  List<String> talentSkillLists(WarbandDef def, WarriorDef type) {
    final lists = <String>{for (final hero in def.heroes) ...hero.skillLists}.toList();
    final restriction = type.ladsGotTalentSkillLists;
    return [
      for (final id in lists)
        if ((restriction?.only?.contains(id) ?? true) && !(restriction?.exclude?.contains(id) ?? false)) id,
    ];
  }

  /// Raison pour laquelle le groupe ne peut pas fournir de Héros, sinon `null`.
  String? promotionBlocker(WarbandState state, WarriorState group) {
    final def = _def(state);
    final type = def.warrior(group.typeId)!;
    final maxHeroes = _progression.ladsGotTalent.maxHeroes;
    if (state.isHero(group.id)) return '${type.name} est déjà un Héros.';
    // Données de bande : `canBecomeHero`.
    if (!type.canBecomeHero || !type.gainsXp) return '${type.name} ne peut pas devenir un Héros.';
    if (group.isRetired) return 'Le groupe n\'a plus de membre dans la bande.';
    // Livre de règles : 6 Héros au maximum ; le joueur relance son jet. Les
    // Héros morts ou renvoyés ne comptent plus.
    if (state.activeHeroes.length >= maxHeroes) return 'La bande compte déjà $maxHeroes Héros.';
    return null;
  }

  EngineResult _promote(WarbandDef def, WarbandState state, PromoteHenchman action) {
    final group = state.warrior(action.groupId);
    if (group == null) return _unknownWarrior(action.groupId);
    final type = def.warrior(group.typeId)!;
    if (promotionBlocker(state, group) case final reason?) {
      return Rejected([RuleViolation(ViolationCode.promotionNotAllowed, reason, subject: group.id)]);
    }
    if (state.warrior(action.newId) != null) {
      return Rejected([
        RuleViolation(
          ViolationCode.duplicateWarriorId,
          'Identifiant déjà utilisé : « ${action.newId} ».',
          subject: action.newId,
        ),
      ]);
    }

    // Livre de règles : le nouveau Héros choisit 2 listes de compétences
    // parmi celles accessibles aux Héros de la bande.
    final count = _progression.ladsGotTalent.skillListsToChoose;
    final offered = talentSkillLists(def, type);
    final chosen = action.skillLists;
    if (chosen.length != count || chosen.toSet().length != count || !chosen.every(offered.contains)) {
      final names = offered.map((id) => rules.skillList(def, id)?.name ?? id).join(', ');
      return Rejected([
        RuleViolation(
          ViolationCode.invalidSkillListChoice,
          'Choisissez $count listes de compétences différentes parmi : $names.',
          subject: group.id,
        ),
      ]);
    }

    // Le nouveau Héros garde l'équipement, l'expérience et l'historique du
    // groupe, sauf les retraits de ses autres membres ; le groupe perd un
    // membre (et disparaît s'il était seul). Les membres retirés restent dans
    // le groupe, avec leur coût.
    final hero = group.copyWith(
      id: action.newId,
      name: action.name,
      size: 1,
      advances: [
        ...group.advances.where((a) => a is! Retirement),
        Advance.promotion(date: action.date, gameId: action.gameId, skillLists: chosen),
      ],
    );
    final henchmen = [
      for (final g in state.henchmen)
        if (g.id != group.id) g else if (g.size > 1) g.copyWith(size: g.size - 1),
    ];
    return Accepted(state.copyWith(heroes: [...state.heroes, hero], henchmen: henchmen));
  }

  // ---------------------------------------------------------------------------
  // Utilitaires
  // ---------------------------------------------------------------------------

  WarbandDef _def(WarbandState state) =>
      rules.warband(state.typeId) ?? (throw ArgumentError('Type de bande inconnu : ${state.typeId}'));

  static WarbandState _append(WarbandState state, String id, Advance advance) {
    WarriorState add(WarriorState w) => w.id == id ? w.copyWith(advances: [...w.advances, advance]) : w;
    return state.copyWith(
      heroes: state.heroes.map(add).toList(),
      henchmen: state.henchmen.map(add).toList(),
      hiredSwords: state.hiredSwords.map(add).toList(),
    );
  }

  static RuleViolation _error(ViolationCode code, WarriorState w, WarriorDef type, String message) {
    final label = w.name.isEmpty ? type.name : '${w.name} (${type.name})';
    return RuleViolation(code, '$label : $message', subject: w.id);
  }

  static Rejected _unknownWarrior(String id) =>
      Rejected([RuleViolation(ViolationCode.unknownWarrior, 'Guerrier introuvable : « $id ».', subject: id)]);
}
