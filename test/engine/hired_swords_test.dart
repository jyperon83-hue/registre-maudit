// Francs-tireurs (lot B des retours de test) : engagement, bandes
// autorisées, un seul par type, limites, valeur de bande, progression,
// blessures et entretien après la partie.
// Sources : Livre de règles, « Hired Swords » ; fiches de
// common/hired_swords.json (mordheimer.pages.dev).

import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/rules/rules_loader.dart';
import 'package:mordheim_app/domain/engine/creation_actions.dart';
import 'package:mordheim_app/domain/engine/creation_engine.dart';
import 'package:mordheim_app/domain/engine/post_battle_engine.dart';
import 'package:mordheim_app/domain/engine/progression_actions.dart';
import 'package:mordheim_app/domain/engine/progression_engine.dart';
import 'package:mordheim_app/domain/engine/rule_violation.dart';
import 'package:mordheim_app/domain/models/rules/rules_catalog.dart';
import 'package:mordheim_app/domain/models/rules/warband_def.dart';
import 'package:mordheim_app/domain/models/warband/advance.dart';
import 'package:mordheim_app/domain/models/warband/warband_state.dart';

import '../support/rules_sources.dart';

late RulesCatalog rules;
late CreationEngine engine;
late ProgressionEngine progression;
late PostBattleEngine post;
final day = DateTime(2026, 12, 30);

WarbandState ok(WarbandState state, List<CreationAction> actions) {
  for (final action in actions) {
    final result = engine.apply(state, action, date: day, gameId: 'g1');
    if (result is Rejected) fail('Action refusée ($action) : ${result.violations}');
    state = (result as Accepted).state;
  }
  return state;
}

List<ViolationCode> refused(WarbandState state, CreationAction action) {
  final result = engine.apply(state, action, date: day);
  if (result is Accepted) fail('Action acceptée à tort : $action');
  return (result as Rejected).violations.map((v) => v.code).toList();
}

WarbandState accepted(EngineResult result) {
  if (result is Rejected) fail('Refusé : ${result.violations}');
  return (result as Accepted).state;
}

List<ViolationCode> rejected(EngineResult result) {
  if (result is Accepted) fail('Accepté à tort');
  return (result as Rejected).violations.map((v) => v.code).toList();
}

void main() {
  setUpAll(() async {
    rules = await RulesLoader(MemoryRulesSource.real()).load();
    engine = CreationEngine(rules);
    progression = ProgressionEngine(rules);
    post = PostBattleEngine(rules);
  });

  /// Mercenaires de Reikland (500 co) : Capitaine (60) et 3 Guerriers (25).
  WarbandState mercs() => ok(const WarbandState(typeId: 'mercenaires_reikland', name: 'Test', startingGold: 500), [
    const RecruitHero(id: 'chef', typeId: 'captain'),
    const RecruitHenchmen(id: 'g', typeId: 'warrior', size: 3),
  ]);

  group('données', () {
    test('72 francs-tireurs communs chargés, plus ceux des bandes 2b, chacun avec sa source', () {
      // Lot C : francs-tireurs des suppléments 2b (Spécialistes des Corsaires, Crimashin de Relics…).
      final common = rules.hiredSwords.values.where((h) => h.grade != Grade.g2b);
      expect(common, hasLength(72));
      expect(common.every((h) => h.source.contains('mordheimer.pages.dev')), isTrue);
      expect(rules.hiredSwords.values.every((h) => h.source.contains('https://')), isTrue);
      expect(rules.warband('mercenaires_reikland')!.warrior('ogre_bodyguard')!.name, 'Garde du corps ogre');
    });

    test('bandes autorisées selon les étiquettes', () {
      final skaven = rules.warband('skaven_eshin')!;
      final mercs = rules.warband('mercenaires_reikland')!;
      final ids = rules.hiredSwordsFor(skaven).map((h) => h.id).toSet();
      expect(ids, contains('clan_skryre_rat_ogre'));
      expect(ids, isNot(contains('ogre_bodyguard'))); // Toute bande sauf Skavens.
      expect(
        rules.hiredSwordsFor(mercs).map((h) => h.id),
        containsAll(['dwarf_troll_slayer', 'warlock', 'priest_of_morr']),
      );
      expect(rules.hiredSwords['wolf_priest_of_ulric']!.hiredBy.allows(mercs), isFalse);
      expect(
        rules.hiredSwords['wolf_priest_of_ulric']!.hiredBy.allows(rules.warband('mercenaires_middenheim')!),
        isTrue,
      );
    });
  });

  group('engagement', () {
    test('le prix est payé sur le budget ; annuler le rend', () {
      final s = ok(mercs(), [const HireSword(id: 'o', typeId: 'ogre_bodyguard', name: 'Grok')]);
      expect(s.hiredSwords.single.hirePrice, 80);
      expect(engine.treasury(s), 500 - 60 - 75 - 80);
      final back = ok(s, [const RemoveWarrior('o')]);
      expect(back.hiredSwords, isEmpty);
      expect(engine.treasury(back), 500 - 60 - 75);
    });

    test('bande commencée : le prix entre au journal d\'or', () {
      final s = ok(mercs(), [const StartWarband(), const HireSword(id: 'o', typeId: 'ogre_bodyguard')]);
      expect(s.gold.last.kind, GoldKind.recruitment);
      expect(s.gold.last.amount, -80);
      expect(refused(s, const RemoveWarrior('o')), [ViolationCode.warbandStarted]);
    });

    test('refusé si la bande ne peut pas l\'engager', () {
      final skaven = ok(const WarbandState(typeId: 'skaven_eshin', name: 'S', startingGold: 500), [
        const RecruitHero(id: 'chef', typeId: 'assassin_adept'),
      ]);
      expect(refused(skaven, const HireSword(id: 'o', typeId: 'ogre_bodyguard')), [ViolationCode.hiredSwordNotAllowed]);
      expect(refused(skaven, const HireSword(id: 'x', typeId: 'inconnu')), [ViolationCode.unknownWarriorType]);
    });

    test('un seul de chaque type, et les incompatibles se refusent', () {
      final s = ok(mercs(), [const HireSword(id: 'w1', typeId: 'warlock')]);
      expect(refused(s, const HireSword(id: 'w2', typeId: 'warlock')), [ViolationCode.hiredSwordDuplicate]);
      final hw = ok(mercs(), [const HireSword(id: 'h', typeId: 'highwayman')]);
      expect(refused(hw, const HireSword(id: 'r', typeId: 'roadwarden')), contains(ViolationCode.hiredSwordExcluded));
    });

    test('un franc-tireur mort libère sa place', () {
      final s = ok(mercs(), [const HireSword(id: 'w1', typeId: 'warlock')]);
      final dead = accepted(
        progression.apply(s, RetireWarrior(warriorId: 'w1', count: 1, reason: RetirementReason.dead, date: day)),
      );
      ok(dead, [const HireSword(id: 'w2', typeId: 'warlock')]);
    });

    test('hors des limites de Héros et d\'effectif, sauf un Héros de remplacement', () {
      final s = ok(mercs(), [const HireSword(id: 'o', typeId: 'ogre_bodyguard')]);
      expect(engine.modelCount(s), 4);
      final priest = ok(s, [const HireSword(id: 'p', typeId: 'priest_of_morr')]);
      expect(engine.modelCount(priest), 5);
      expect(priest.hiredSwords.last.totalXp, 8); // Commence avec 8 XP.
      // Capitaine, 2 Champions, 2 Jeunes sangs + Prêtre de Morr = 6 Héros.
      final full = ok(priest, [
        const RecruitHero(id: 'c1', typeId: 'champion'),
        const RecruitHero(id: 'c2', typeId: 'champion'),
        const RecruitHero(id: 'j1', typeId: 'youngblood'),
        const RecruitHero(id: 'j2', typeId: 'youngblood'),
      ]);
      expect(engine.limitViolations(full), isEmpty);
      final seven = full.copyWith(
        heroes: [
          ...full.heroes,
          const WarriorState(id: 'x', typeId: 'champion'),
        ],
      );
      expect(engine.limitViolations(seven).map((v) => v.code), contains(ViolationCode.tooManyHeroes));
    });

    test('Éclaireur halfling : effectif maximum +1', () {
      expect(engine.maxWarriors(ok(mercs(), [const HireSword(id: 'h', typeId: 'halfling_scout')])), 16);
    });

    test('pas d\'achat d\'équipement, mais un objet libre', () {
      final s = ok(mercs(), [const HireSword(id: 'o', typeId: 'ogre_bodyguard')]);
      expect(
        refused(
          s,
          const AddEquipment(
            warriorId: 'o',
            item: OwnedItem(item: 'sword'),
          ),
        ),
        [ViolationCode.hiredSwordEquipment],
      );
      ok(s, [const AddCustomItem(warriorId: 'o', name: 'Amulette')]);
    });

    test('prix variable saisi (Ninja) et variante de prix (Mendiant, bande maléfique)', () {
      final s = ok(mercs(), [const HireSword(id: 'n', typeId: 'ninja', price: 81)]);
      expect(s.hiredSwords.single.hirePrice, 81);
      final undead = ok(const WarbandState(typeId: 'morts_vivants', name: 'M', startingGold: 500), [
        const HireSword(id: 'b', typeId: 'beggar'),
      ]);
      expect(undead.hiredSwords.single.hirePrice, 15);
      expect(ok(mercs(), [const HireSword(id: 'b', typeId: 'beggar')]).hiredSwords.single.hirePrice, 10);
    });
  });

  group('valeur de bande et progression', () {
    test('valeur : points de la fiche plus l\'expérience', () {
      final s = ok(mercs(), [const HireSword(id: 'o', typeId: 'ogre_bodyguard')]);
      final base = engine.rating(mercs());
      expect(engine.rating(s), base + 25);
      final xp = accepted(progression.apply(s, RecordExperience(gains: const {'o': 3}, date: day)));
      expect(engine.rating(xp), base + 28);
    });

    test('compétences de sa fiche et sorts de départ', () {
      final s = ok(mercs(), [const HireSword(id: 'w', typeId: 'warlock')]);
      final w = s.warrior('w')!;
      expect(progression.allowedSkillLists(s, w), ['academic']);
      expect(progression.missingStartingSpells(s, w), 2);
      final spell = accepted(
        progression.apply(s, AddStartingSpell(warriorId: 'w', spellId: 'fires_of_uzhul', date: day)),
      );
      expect(progression.missingStartingSpells(spell, spell.warrior('w')!), 1);
      // Compétence propre (Tueur de trolls).
      final slayer = ok(mercs(), [const HireSword(id: 't', typeId: 'dwarf_troll_slayer')]);
      accepted(
        progression.apply(
          slayer,
          AddSkill(
            warriorId: 't',
            listId: 'franc_tireur_dwarf_troll_slayer',
            skillId: 'dwarf_troll_slayer_2',
            date: day,
          ),
        ),
      );
    });

    test('pas d\'expérience pour un Rat-ogre du clan Skryre', () {
      final s = ok(const WarbandState(typeId: 'skaven_eshin', name: 'S', startingGold: 500), [
        const HireSword(id: 'r', typeId: 'clan_skryre_rat_ogre'),
      ]);
      expect(rejected(progression.apply(s, RecordExperience(gains: const {'r': 1}, date: day))), [
        ViolationCode.noExperience,
      ]);
    });

    test('blessure : un D6 comme un homme de main', () {
      final s = ok(mercs(), [const HireSword(id: 'o', typeId: 'ogre_bodyguard')]);
      expect(accepted(post.applyHenchmanInjuries(s, 'o', [4], date: day)).warrior('o')!.isRetired, isFalse);
      expect(accepted(post.applyHenchmanInjuries(s, 'o', [2], date: day)).warrior('o')!.isRetired, isTrue);
    });
  });

  group('entretien après la partie', () {
    test('payé après chaque partie, une seule fois', () {
      // Engagé à la création : il paie dès la première partie.
      final s = ok(mercs(), [const HireSword(id: 'o', typeId: 'ogre_bodyguard'), const StartWarband()]);
      expect(post.upkeepDue(s, 'g1').map((w) => w.id), ['o']);
      final paid = accepted(post.payUpkeep(s, 'o', date: day, gameId: 'g1'));
      expect(paid.gold.last.kind, GoldKind.upkeep);
      expect(paid.gold.last.amount, -30);
      expect(paid.gold.last.warriorId, 'o');
      expect(post.upkeepDue(paid, 'g1'), isEmpty);
      expect(rejected(post.payUpkeep(paid, 'o', date: day, gameId: 'g1')), [ViolationCode.upkeepAlreadyPaid]);
      expect(post.upkeepDue(paid, 'g2').map((w) => w.id), ['o']);
    });

    test('engagé après la partie : pas d\'entretien pour cette partie', () {
      // ok() rattache les actions à la partie g1.
      final s = ok(mercs(), [const StartWarband(), const HireSword(id: 'o', typeId: 'ogre_bodyguard')]);
      expect(s.gold.last.warriorId, 'o');
      expect(post.upkeepDue(s, 'g1'), isEmpty);
      expect(post.upkeepDue(s, 'g2').map((w) => w.id), ['o']);
    });

    test('trésor insuffisant : refusé, il part', () {
      final poor = ok(const WarbandState(typeId: 'mercenaires_reikland', name: 'P', startingGold: 170), [
        const RecruitHero(id: 'chef', typeId: 'captain'),
        const HireSword(id: 'o', typeId: 'ogre_bodyguard'),
        const StartWarband(),
      ]);
      expect(engine.treasury(poor), 30);
      final s = poor.copyWith(
        gold: [
          ...poor.gold,
          GoldEntry(date: day, kind: GoldKind.adjustment, amount: -10),
        ],
      );
      expect(rejected(post.payUpkeep(s, 'o', date: day, gameId: 'g1')), [ViolationCode.negativeTreasury]);
      final gone = accepted(post.releaseHiredSword(s, 'o', date: day, gameId: 'g1'));
      expect(gone.warrior('o')!.isRetired, isTrue);
      expect(post.upkeepDue(gone, 'g1'), isEmpty);
      expect(engine.rating(gone), engine.rating(s) - 25);
    });

    test('entretien selon la bande : Tueur de trolls avec un Elfe', () {
      final s = ok(mercs(), [const StartWarband(), const HireSword(id: 't', typeId: 'dwarf_troll_slayer')]);
      expect(engine.upkeep(s, rules.hiredSwords['dwarf_troll_slayer']!), 10);
      final elf = ok(s, [const HireSword(id: 'e', typeId: 'elf_ranger')]);
      expect(engine.upkeep(elf, rules.hiredSwords['dwarf_troll_slayer']!), 20);
      expect(engine.upkeep(elf, rules.hiredSwords['elf_ranger']!), 40);
    });

    test('entretien hors or (Rat-ogre) inscrit pour 0 co', () {
      final s = ok(const WarbandState(typeId: 'skaven_eshin', name: 'S', startingGold: 500), [
        const HireSword(id: 'r', typeId: 'clan_skryre_rat_ogre'),
        const StartWarband(),
      ]);
      final paid = accepted(post.payUpkeep(s, 'r', date: day, gameId: 'g1'));
      expect(paid.gold.last.amount, 0);
      expect(paid.gold.last.label, contains('malepierre'));
    });

    test('refus : pas un franc-tireur, inconnu, déjà parti', () {
      final s = ok(mercs(), [const HireSword(id: 'o', typeId: 'ogre_bodyguard')]);
      expect(rejected(post.payUpkeep(s, 'chef', date: day)), [ViolationCode.notAHiredSword]);
      expect(rejected(post.payUpkeep(s, 'x', date: day)), [ViolationCode.unknownWarrior]);
      expect(rejected(post.releaseHiredSword(s, 'chef', date: day)), [ViolationCode.notAHiredSword]);
      final gone = accepted(post.releaseHiredSword(s, 'o', date: day));
      expect(rejected(post.releaseHiredSword(gone, 'o', date: day)), [ViolationCode.warriorRetired]);
      expect(rejected(post.payUpkeep(gone, 'o', date: day)), [ViolationCode.warriorRetired]);
    });
  });
}
