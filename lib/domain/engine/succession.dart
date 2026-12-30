// Succession du chef : données communes aux moteurs de création, de
// progression et d'après-partie.
// Source : Livre de règles, « Death of a leader »
// (https://mordheimer.pages.dev/docs/campaigns#death-of-a-leader) et
// exceptions de bande, dans progression.json > leaderSuccession.

import '../models/rules/post_battle_rules.dart';
import '../models/rules/rules_catalog.dart';
import '../models/rules/warband_def.dart';
import '../models/warband/advance.dart';
import '../models/warband/warband_state.dart';

class Succession {
  const Succession(this.rules);

  final RulesCatalog rules;

  WarbandDef _def(WarbandState state) => rules.warband(state.typeId)!;

  /// Exception de la bande à la règle générale, s'il y en a une.
  SuccessionException? exception(WarbandState state) =>
      rules.progression.leaderSuccession.exceptions.where((e) => e.warband == state.typeId).firstOrNull;

  /// Type chef de la liste de la bande.
  WarriorDef leaderType(WarbandState state) => _def(state).heroes.firstWhere((h) => h.isLeader);

  /// Mort (ou renvoi) la plus récente d'un Héros du type chef, `null` si
  /// aucun n'est retiré.
  Retirement? leaderDeath(WarbandState state) {
    final type = leaderType(state).id;
    Retirement? last;
    for (final w in state.heroes.where((h) => h.typeId == type && h.isRetired)) {
      for (final r in w.advances.whereType<Retirement>()) {
        if (last == null || r.date.isAfter(last.date)) last = r;
      }
    }
    return last;
  }

  /// Parties jouées par la bande depuis la mort du chef : parties distinctes
  /// rattachées à une saisie (journal d'un guerrier ou journal d'or) datée
  /// d'après la mort, hors de la partie où il est mort. [currentGame] : la
  /// partie en cours, comptée elle aussi (« après la partie suivante » :
  /// pendant l'après-partie de cette partie suivante).
  int gamesSinceLeaderDeath(WarbandState state, {String? currentGame}) {
    final death = leaderDeath(state);
    if (death == null) return 0;
    final games = <String>{
      for (final w in state.allWarriors)
        for (final a in w.advances)
          if (a.gameId case final id? when !a.date.isBefore(death.date)) id,
      for (final e in state.gold)
        if (e.gameId case final id? when !e.date.isBefore(death.date)) id,
      ?currentGame,
    };
    if (death.gameId case final id?) games.remove(id);
    return games.length;
  }

  /// Vrai si la bande peut recruter un nouveau chef du type [typeId] : la
  /// bande n'est pas commencée (création), ou son exception le permet
  /// ([SuccessionException.newLeader]) après assez de parties sans chef, et
  /// aucun Héros du type chef n'est actif. Livre de règles : « On ne peut
  /// pas recruter de nouveau chef. »
  bool canRecruitLeader(WarbandState state, String typeId, {String? currentGame}) {
    if (!state.started) return true;
    final rule = exception(state)?.newLeader;
    if (rule == null || rule.type != typeId) return false;
    if (state.activeHeroes.any((h) => h.typeId == typeId)) return false;
    if (leaderDeath(state) == null) return false;
    return gamesSinceLeaderDeath(state, currentGame: currentGame) >= rule.afterGames;
  }
}
