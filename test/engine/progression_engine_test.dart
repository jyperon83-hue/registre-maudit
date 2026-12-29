import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/rules/rules_loader.dart';
import 'package:mordheim_app/domain/engine/creation_actions.dart';
import 'package:mordheim_app/domain/engine/creation_engine.dart';
import 'package:mordheim_app/domain/engine/progression_actions.dart';
import 'package:mordheim_app/domain/engine/progression_engine.dart';
import 'package:mordheim_app/domain/engine/rule_violation.dart';
import 'package:mordheim_app/domain/models/rules/rules_catalog.dart';
import 'package:mordheim_app/domain/models/rules/stat.dart';
import 'package:mordheim_app/domain/models/warband/advance.dart';
import 'package:mordheim_app/domain/models/warband/warband_state.dart';

import '../support/rules_sources.dart';

late CreationEngine creation;
late ProgressionEngine engine;
late RulesCatalog catalog;

final day = DateTime(2026, 12, 4);

/// Bande Skaven : chef, Vermineux noir, Sorcier, 3 Vermineux armés de
/// lances, 2 Rats géants.
WarbandState skaven() {
  var s = (creation.createWarband(typeId: 'skaven_eshin', name: 'Test') as Accepted).state;
  for (final action in <CreationAction>[
    const RecruitHero(id: 'chef', typeId: 'assassin_adept'),
    const RecruitHero(id: 'noir', typeId: 'black_skaven'),
    const RecruitHero(id: 'sorcier', typeId: 'eshin_sorcerer'),
    const RecruitHenchmen(id: 'v', typeId: 'verminkin', size: 3),
    const AddEquipment(
      warriorId: 'v',
      item: OwnedItem(item: 'spear'),
    ),
    const RecruitHenchmen(id: 'rats', typeId: 'giant_rat', size: 2),
  ]) {
    s = (creation.apply(s, action) as Accepted).state;
  }
  return s;
}

/// Saisie acceptée : renvoie le nouvel état.
WarbandState ok(WarbandState s, ProgressionAction action) {
  final result = engine.apply(s, action);
  if (result is Rejected) fail('Saisie refusée : ${result.violations}');
  return (result as Accepted).state;
}

List<ViolationCode> warnings(WarbandState s, ProgressionAction action) =>
    (engine.apply(s, action) as Accepted).warnings.map((v) => v.code).toList();

List<ViolationCode> refused(WarbandState s, ProgressionAction action) {
  final result = engine.apply(s, action);
  if (result is Accepted) fail('Saisie acceptée à tort');
  return (result as Rejected).violations.map((v) => v.code).toList();
}

AddStatGain gain(String id, Stat stat, [int value = 1]) =>
    AddStatGain(warriorId: id, stat: stat, value: value, date: day);

String skillIn(String listId, {bool restricted = false}) =>
    catalog.skillLists[listId]!.skills.firstWhere((s) => restricted ? s.restriction != null : s.restriction == null).id;

void main() {
  setUpAll(() async => catalog = await RulesLoader(MemoryRulesSource.real()).load());
  setUp(() {
    creation = CreationEngine(catalog);
    engine = ProgressionEngine(catalog);
  });

  group('critères d\'acceptation L3 (SPEC §6)', () {
    test('un gain saisi (+1 A) modifie le profil courant d\'un Héros', () {
      final s = ok(skaven(), gain('noir', Stat.a));
      final w = s.warrior('noir')!;
      // Profil de base du Vermineux noir (JSON) : A 1.
      expect(catalog.warband('skaven_eshin')!.warrior('black_skaven')!.profile[Stat.a], 1);
      expect(engine.currentStat(s, w, Stat.a), 2);
      expect(engine.currentStat(s, w, Stat.s), 4); // inchangé
      expect(w.advances.single, StatGain(date: day, stat: Stat.a, value: 1));
    });

    test('un gain saisi pour un groupe s\'applique à tout le groupe', () {
      final s = ok(skaven(), gain('v', Stat.a));
      final group = s.warrior('v')!;
      expect(group.size, 3);
      expect(engine.currentStat(s, group, Stat.a), 2);
      // Une seule entrée, partagée par les 3 membres.
      expect(group.advances, hasLength(1));
    });

    test('avertissement au-delà du maximum racial, sans blocage', () {
      // Adepte assassin : CC 4 ; maximum Skaven : CC 6.
      var s = ok(skaven(), gain('chef', Stat.ws));
      s = ok(s, gain('chef', Stat.ws));
      expect(warnings(skaven(), gain('chef', Stat.ws)), isEmpty);

      final result = engine.apply(s, gain('chef', Stat.ws)) as Accepted;
      expect(result.warnings.single.code, ViolationCode.racialMaximum);
      expect(result.warnings.single.message, 'Adepte assassin : CC 7 dépasse le maximum racial (Skaven : 6).');
      // Le gain est enregistré malgré tout.
      expect(engine.currentStat(result.state, result.state.warrior('chef')!, Stat.ws), 7);
      expect(engine.statsOverMaximum(result.state, result.state.warrior('chef')!), {Stat.ws});
    });

    test('compétence hors des listes autorisées refusée', () {
      // Vermineux noir : pas de liste Érudition.
      final action = AddSkill(warriorId: 'noir', listId: 'academic', skillId: skillIn('academic'), date: day);
      expect(refused(skaven(), action), [ViolationCode.skillNotAllowed]);
      // Liste autorisée, mais compétence d'une autre liste.
      final wrongList = AddSkill(warriorId: 'noir', listId: 'combat', skillId: skillIn('academic'), date: day);
      expect(refused(skaven(), wrongList), [ViolationCode.skillNotAllowed]);
    });

    test('aucun dé : le résultat saisi est enregistré tel quel', () {
      // Le moteur n'a ni table ni hasard : la même saisie donne toujours le
      // même état.
      final a = ok(skaven(), gain('noir', Stat.i, 2));
      final b = ok(skaven(), gain('noir', Stat.i, 2));
      expect(a, b);
    });
  });

  group('expérience (F08)', () {
    test('XP par Héros et par groupe ; la valeur de bande suit', () {
      final before = skaven();
      final s = ok(before, RecordExperience(gains: const {'chef': 2, 'noir': 1, 'v': 1, 'sorcier': 0}, date: day));
      expect(s.warrior('chef')!.totalXp, 22); // 20 de départ + 2
      expect(s.warrior('noir')!.totalXp, 9);
      expect(s.warrior('sorcier')!.advances, isEmpty); // 0 : rien d'enregistré
      // Livre de règles : chaque membre du groupe a l'XP du groupe.
      expect(creation.rating(s) - creation.rating(before), 2 + 1 + 3);
    });

    test('+1 de survie proposé par défaut (progression.json)', () {
      expect(engine.survivalXp, 1);
    });

    test('refus : animal sans expérience, XP négatifs, saisie vide, guerrier inconnu', () {
      expect(refused(skaven(), RecordExperience(gains: const {'rats': 1}, date: day)), [ViolationCode.noExperience]);
      expect(refused(skaven(), RecordExperience(gains: const {'chef': -1}, date: day)), [ViolationCode.invalidValue]);
      expect(refused(skaven(), RecordExperience(gains: const {'chef': 0}, date: day)), [ViolationCode.nothingToRecord]);
      expect(refused(skaven(), RecordExperience(gains: const {'x': 1}, date: day)), [ViolationCode.unknownWarrior]);
    });

    test('l\'XP saisie est datée et rattachable à une partie', () {
      final s = ok(skaven(), RecordExperience(gains: const {'chef': 1}, date: day, gameId: 'partie-1'));
      expect(s.warrior('chef')!.advances.single, ExperienceGain(date: day, gameId: 'partie-1', xp: 1));
    });
  });

  group('caractéristiques (F09)', () {
    test('homme de main : avertissement au-delà de +1 par caractéristique', () {
      // Vermineux : I 4, maximum Skaven 7 : seul l'avertissement de groupe.
      final s = ok(skaven(), gain('v', Stat.i));
      expect(warnings(s, gain('v', Stat.i)), [ViolationCode.henchmanStatLimit]);
      expect(warnings(s, gain('v', Stat.ws)), isEmpty);
      // F 3 + 2 dépasse aussi le maximum Skaven (4) : deux avertissements.
      expect(warnings(ok(skaven(), gain('v', Stat.s)), gain('v', Stat.s)), [
        ViolationCode.racialMaximum,
        ViolationCode.henchmanStatLimit,
      ]);
      // Pas de limite de ce type pour un Héros.
      expect(warnings(ok(skaven(), gain('noir', Stat.i)), gain('noir', Stat.i)), isEmpty);
    });

    test('refus : gain nul, guerrier sans expérience, guerrier inconnu', () {
      expect(refused(skaven(), gain('noir', Stat.a, 0)), [ViolationCode.invalidValue]);
      expect(refused(skaven(), gain('rats', Stat.a)), [ViolationCode.noExperience]);
      expect(refused(skaven(), gain('x', Stat.a)), [ViolationCode.unknownWarrior]);
    });
  });

  group('compétences et sorts (F11)', () {
    test('compétence d\'une liste autorisée, puis doublon refusé', () {
      final skill = AddSkill(warriorId: 'noir', listId: 'combat', skillId: skillIn('combat'), date: day);
      final s = ok(skaven(), skill);
      expect(s.warrior('noir')!.skills.single.skillId, skillIn('combat'));
      expect(refused(s, skill), [ViolationCode.duplicateSkill]);
    });

    test('liste spéciale de la bande', () {
      final id = catalog.warband('skaven_eshin')!.specialSkills!.skills.first.id;
      final s = ok(skaven(), AddSkill(warriorId: 'noir', listId: 'skaven_special', skillId: id, date: day));
      expect(s.warrior('noir')!.skills.single.listId, 'skaven_special');
    });

    test('restriction écrite d\'une compétence : rappel non bloquant', () {
      final id = skillIn('academic', restricted: true);
      final action = AddSkill(warriorId: 'chef', listId: 'academic', skillId: id, date: day);
      expect(warnings(skaven(), action), [ViolationCode.skillRestriction]);
    });

    test('un homme de main n\'apprend pas de compétence', () {
      final action = AddSkill(warriorId: 'v', listId: 'combat', skillId: skillIn('combat'), date: day);
      expect(refused(skaven(), action), [ViolationCode.notAHero]);
      expect(engine.allowedSkillLists(skaven(), skaven().warrior('v')!), isEmpty);
    });

    test('sorts : liste du lanceur seulement, sans doublon', () {
      final list = catalog.spellLists['horned_rat']!;
      final spell = AddSpell(warriorId: 'sorcier', spellId: list.spells.first.id, date: day);
      final s = ok(skaven(), spell);
      expect(s.warrior('sorcier')!.spells.single.spellId, list.spells.first.id);
      expect(refused(s, spell), [ViolationCode.duplicateSpell]);
      expect(refused(skaven(), AddSpell(warriorId: 'noir', spellId: list.spells.first.id, date: day)), [
        ViolationCode.noSpells,
      ]);
      final other = catalog.spellLists['necromancy']!.spells.first.id;
      expect(refused(skaven(), AddSpell(warriorId: 'sorcier', spellId: other, date: day)), [
        ViolationCode.spellNotInList,
      ]);
    });
  });

  group('« Le gars a du talent » (F10)', () {
    PromoteHenchman promote(String group, List<String> lists, {String id = 'promu'}) =>
        PromoteHenchman(groupId: group, newId: id, name: 'Skritt', skillLists: lists, date: day);

    test('un membre du groupe devient Héros, avec son équipement et son expérience', () {
      var s = ok(skaven(), RecordExperience(gains: const {'v': 2}, date: day));
      s = ok(s, gain('v', Stat.i));
      final before = s;
      s = ok(s, promote('v', ['combat', 'speed']));

      final hero = s.warrior('promu')!;
      expect(s.isHero('promu'), isTrue);
      expect(hero.typeId, 'verminkin');
      expect(hero.name, 'Skritt');
      expect(hero.size, 1);
      expect(hero.equipment, before.warrior('v')!.equipment);
      expect(hero.totalXp, 2);
      expect(engine.currentStat(s, hero, Stat.i), engine.currentStat(before, before.warrior('v')!, Stat.i));
      expect(hero.promotion!.skillLists, ['combat', 'speed']);
      expect(s.warrior('v')!.size, 2);

      // Même figurines, même coût, même valeur : rien d'autre ne change.
      expect(creation.modelCount(s), creation.modelCount(before));
      expect(creation.treasury(s), creation.treasury(before));
      expect(creation.rating(s), creation.rating(before));
      expect(creation.validate(s), creation.validate(before));
    });

    test('le promu choisit ses compétences dans ses 2 listes', () {
      final s = ok(skaven(), promote('v', ['combat', 'speed']));
      expect(engine.allowedSkillLists(s, s.warrior('promu')!), ['combat', 'speed']);
      ok(s, AddSkill(warriorId: 'promu', listId: 'combat', skillId: skillIn('combat'), date: day));
      expect(refused(s, AddSkill(warriorId: 'promu', listId: 'shooting', skillId: skillIn('shooting'), date: day)), [
        ViolationCode.skillNotAllowed,
      ]);
      // Ce n'est plus un groupe : son effectif ne change plus.
      final resize = creation.apply(s, const SetGroupSize(warriorId: 'promu', size: 2));
      expect((resize as Rejected).violations.single.code, ViolationCode.wrongWarriorKind);
    });

    test('un groupe d\'un seul membre disparaît', () {
      var s = (creation.apply(skaven(), const SetGroupSize(warriorId: 'v', size: 1)) as Accepted).state;
      s = ok(s, promote('v', ['combat', 'speed']));
      expect(s.warrior('v'), isNull);
      expect(s.warrior('promu')!.size, 1);
    });

    test('choix de listes : exactement 2, différentes, parmi celles des Héros de la bande', () {
      expect(refused(skaven(), promote('v', ['combat'])), [ViolationCode.invalidSkillListChoice]);
      expect(refused(skaven(), promote('v', ['combat', 'combat'])), [ViolationCode.invalidSkillListChoice]);
      expect(refused(skaven(), promote('v', ['combat', 'dwarf_special'])), [ViolationCode.invalidSkillListChoice]);
      // Skaven : toutes les listes des Héros de la bande.
      final def = catalog.warband('skaven_eshin')!;
      expect(engine.talentSkillLists(def, def.warrior('verminkin')!), [
        'combat',
        'shooting',
        'academic',
        'strength',
        'speed',
        'skaven_special',
      ]);
    });

    test('restriction de la bande : l\'Ogre d\'Ostland ne choisit que Combat et Force', () {
      final def = catalog.warband('ostlanders')!;
      expect(engine.talentSkillLists(def, def.warrior('ogre')!), ['combat', 'strength']);
      // Halfling des Averlanders : pas de Force.
      final aver = catalog.warband('averlanders')!;
      expect(engine.talentSkillLists(aver, aver.warrior('halfling_scout')!), isNot(contains('strength')));
    });

    test('refus : 6 Héros, type qui ne peut pas devenir Héros, Héros, id déjà pris', () {
      var s = skaven();
      for (final (id, type) in [('n2', 'black_skaven'), ('c1', 'night_runner'), ('c2', 'night_runner')]) {
        s = (creation.apply(s, RecruitHero(id: id, typeId: type)) as Accepted).state;
      }
      expect(s.heroes, hasLength(6));
      expect(refused(s, promote('v', ['combat', 'speed'])), [ViolationCode.promotionNotAllowed]);
      expect(engine.promotionBlocker(s, s.warrior('v')!), 'La bande compte déjà 6 Héros.');

      expect(refused(skaven(), promote('rats', ['combat', 'speed'])), [ViolationCode.promotionNotAllowed]);
      expect(refused(skaven(), promote('noir', ['combat', 'speed'])), [ViolationCode.promotionNotAllowed]);
      expect(refused(skaven(), promote('v', ['combat', 'speed'], id: 'chef')), [ViolationCode.duplicateWarriorId]);
      expect(refused(skaven(), promote('x', ['combat', 'speed'])), [ViolationCode.unknownWarrior]);
    });
  });

  test('l\'état et son journal passent en JSON (instantanés, lot L4)', () {
    var s = ok(skaven(), RecordExperience(gains: const {'chef': 3, 'v': 1}, date: day, gameId: 'g1'));
    s = ok(s, gain('chef', Stat.a));
    s = ok(s, AddSkill(warriorId: 'chef', listId: 'combat', skillId: skillIn('combat'), date: day));
    s = ok(s, AddSpell(warriorId: 'sorcier', spellId: catalog.spellLists['horned_rat']!.spells.first.id, date: day));
    s = ok(s, PromoteHenchman(groupId: 'v', newId: 'p', skillLists: const ['combat', 'speed'], date: day));
    final json = jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>;
    expect(WarbandState.fromJson(json), s);
  });

  group('statut : mort ou renvoyé (F07, SPEC §2.5)', () {
    RetireWarrior retire(String id, {int count = 1, RetirementReason reason = RetirementReason.dead}) =>
        RetireWarrior(warriorId: id, count: count, reason: reason, date: day, gameId: 'partie');

    WarbandState apply(WarbandState s, CreationAction action) {
      final result = creation.apply(s, action);
      if (result is Rejected) fail('Action refusée : ${result.violations}');
      return (result as Accepted).state;
    }

    List<ViolationCode> applyRefused(WarbandState s, CreationAction action) {
      final result = creation.apply(s, action);
      if (result is Accepted) fail('Action acceptée à tort');
      return (result as Rejected).violations.map((v) => v.code).toList();
    }

    test('un Héros mort sort de l\'effectif et de la valeur de bande ; son or reste dépensé', () {
      final s = skaven();
      final after = ok(s, retire('noir'));
      final noir = after.warrior('noir')!;
      expect(noir.isRetired, isTrue);
      expect(noir.advances.last, Retirement(date: day, gameId: 'partie', reason: RetirementReason.dead));
      expect(creation.treasury(after), creation.treasury(s));
      expect(creation.modelCount(after), creation.modelCount(s) - 1);
      // Vermineux noir : 5 points + 8 XP de départ.
      expect(creation.rating(after), creation.rating(s) - 13);
      expect(after.activeHeroes.map((w) => w.id), ['chef', 'sorcier']);
      expect(after.totalXp, s.totalXp - 8);
    });

    test('un groupe perd des membres sans rendre d\'or ; le groupe entier peut être retiré', () {
      final s = skaven();
      var after = ok(s, retire('v', count: 2, reason: RetirementReason.dismissed));
      final v = after.warrior('v')!;
      expect((v.size, v.retiredCount, v.activeSize, v.isRetired), (3, 2, 1, false));
      expect(creation.treasury(after), creation.treasury(s));
      expect(creation.modelCount(after), creation.modelCount(s) - 2);
      expect(creation.rating(after), creation.rating(s) - 10);
      // Plus de membres que ceux encore actifs : refusé.
      expect(refused(after, retire('v', count: 2)), [ViolationCode.invalidRetirement]);
      after = ok(after, retire('v'));
      expect(after.warrior('v')!.isRetired, isTrue);
      expect(refused(after, retire('v')), [ViolationCode.warriorRetired]);
    });

    test('refus : nombre invalide, plusieurs figurines pour un Héros, guerrier inconnu', () {
      final s = skaven();
      expect(refused(s, retire('v', count: 0)), [ViolationCode.invalidRetirement]);
      expect(refused(s, retire('v', count: 4)), [ViolationCode.invalidRetirement]);
      expect(refused(s, retire('noir', count: 2)), [ViolationCode.invalidRetirement]);
      expect(refused(s, retire('inconnu')), [ViolationCode.unknownWarrior]);
    });

    test('un guerrier retiré ne progresse plus et son équipement ne se modifie plus', () {
      final s = ok(ok(skaven(), retire('noir')), retire('v', count: 3));
      expect(refused(s, RecordExperience(gains: const {'noir': 1}, date: day)), [ViolationCode.warriorRetired]);
      expect(refused(s, RecordExperience(gains: const {'v': 1}, date: day)), [ViolationCode.warriorRetired]);
      expect(refused(s, gain('noir', Stat.a)), [ViolationCode.warriorRetired]);
      expect(refused(s, AddSkill(warriorId: 'noir', listId: 'combat', skillId: skillIn('combat'), date: day)), [
        ViolationCode.warriorRetired,
      ]);
      expect(engine.promotionBlocker(s, s.warrior('v')!), isNotNull);
      // Rendre son équipement rembourserait son or : refusé.
      expect(applyRefused(s, const RemoveEquipment(warriorId: 'v', index: 0)), [ViolationCode.warriorRetired]);
      expect(
        applyRefused(
          s,
          const AddEquipment(
            warriorId: 'noir',
            item: OwnedItem(item: 'dagger'),
          ),
        ),
        [ViolationCode.warriorRetired],
      );
      // Annuler le recrutement non plus.
      expect(applyRefused(s, const RemoveWarrior('noir')), [ViolationCode.warriorRetired]);
      // Les autres saisies restent possibles.
      ok(s, RecordExperience(gains: const {'chef': 1}, date: day));
    });

    test('un groupe réduit ne rend que l\'or de ses membres actifs', () {
      final s = ok(skaven(), retire('v', count: 2));
      // 3 achetés dont 2 morts : on peut rendre le seul vivant, pas les morts.
      expect(applyRefused(s, const SetGroupSize(warriorId: 'v', size: 1)), [ViolationCode.warriorRetired]);
      // Ajouter un membre : il compte parmi les actifs.
      final grown = apply(s, const SetGroupSize(warriorId: 'v', size: 4));
      expect(grown.warrior('v')!.activeSize, 2);
    });

    test('les places libérées comptent pour les limites : recruter un nouveau Héros', () {
      var s = ok(skaven(), retire('noir'));
      s = apply(s, const RecruitHero(id: 'noir2', typeId: 'black_skaven'));
      s = apply(s, const RecruitHero(id: 'noir3', typeId: 'black_skaven'));
      expect(creation.validate(s), isEmpty);
      // Réintégrer le premier dépasserait la limite de 2 Vermineux noirs.
      expect(applyRefused(s, const ReinstateWarrior('noir')), [ViolationCode.typeMaximum]);
    });

    test('réintégrer efface le dernier retrait', () {
      final s = skaven();
      var after = ok(ok(s, retire('v')), retire('v', reason: RetirementReason.dismissed));
      after = apply(after, const ReinstateWarrior('v'));
      expect(after.warrior('v')!.advances.whereType<Retirement>().single.reason, RetirementReason.dead);
      after = apply(after, const ReinstateWarrior('v'));
      expect(after, s);
      expect(applyRefused(after, const ReinstateWarrior('v')), [ViolationCode.notRetired]);
    });

    test('chef mort : la validation signale qu\'il n\'y a plus de chef', () {
      final s = ok(skaven(), retire('chef'));
      expect(creation.validate(s).map((v) => v.code), [ViolationCode.leaderRetired]);
    });

    test('« Le gars a du talent » : le promu ne reprend pas les retraits du groupe', () {
      var s = ok(skaven(), retire('v'));
      s = ok(s, PromoteHenchman(groupId: 'v', newId: 'p', skillLists: const ['combat', 'speed'], date: day));
      expect(s.warrior('p')!.retiredCount, 0);
      final v = s.warrior('v')!;
      expect((v.size, v.activeSize), (2, 1));
      // Le dernier membre promu : le groupe ne garde que son mort, et son coût.
      final before = creation.treasury(s);
      s = ok(s, PromoteHenchman(groupId: 'v', newId: 'p2', skillLists: const ['combat', 'speed'], date: day));
      expect(s.warrior('v')!.isRetired, isTrue);
      expect(creation.treasury(s), before);
    });

    test('un Héros mort libère une place parmi les 6 Héros pour une promotion', () {
      var s = skaven();
      for (final id in ['h4', 'h5']) {
        s = apply(s, RecruitHero(id: id, typeId: id == 'h4' ? 'black_skaven' : 'night_runner'));
      }
      s = apply(s, const RecruitHero(id: 'h6', typeId: 'night_runner'));
      expect(engine.promotionBlocker(s, s.warrior('v')!), isNotNull);
      s = ok(s, retire('h6'));
      expect(engine.promotionBlocker(s, s.warrior('v')!), isNull);
    });

    test('le retrait passe en JSON', () {
      final s = ok(skaven(), retire('v', count: 2, reason: RetirementReason.dismissed));
      final json = jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>;
      expect(WarbandState.fromJson(json), s);
    });
  });

  group('sorts de départ (V2-1)', () {
    AddStartingSpell start(String id, String spellId) => AddStartingSpell(warriorId: id, spellId: spellId, date: day);
    String spell(int d6) => catalog.spellLists['horned_rat']!.spells.firstWhere((s) => s.d6 == d6).id;

    test('le Sorcier skaven tire un sort de départ, sans XP', () {
      final s = skaven();
      expect(engine.missingStartingSpells(s, s.warrior('sorcier')!), 1);
      final after = ok(s, start('sorcier', spell(3)));
      final w = after.warrior('sorcier')!;
      expect(w.spells.single, SpellGain(date: day, spellId: spell(3), starting: true));
      expect(w.totalXp, s.warrior('sorcier')!.totalXp);
      expect(engine.missingStartingSpells(after, w), 0);
      // Les sorts appris ensuite ne comptent pas comme sorts de départ.
      expect(refused(after, start('sorcier', spell(4))), [ViolationCode.noStartingSpellLeft]);
      ok(after, AddSpell(warriorId: 'sorcier', spellId: spell(4), date: day));
    });

    test('refus : hors liste, non-lanceur, guerrier retiré', () {
      final s = skaven();
      expect(refused(s, start('sorcier', 'inexistant')), [ViolationCode.spellNotInList]);
      expect(refused(s, start('noir', spell(1))), [ViolationCode.noSpells]);
      expect(engine.missingStartingSpells(s, s.warrior('noir')!), 0);
      final dead = ok(s, RetireWarrior(warriorId: 'sorcier', reason: RetirementReason.dead, date: day));
      expect(refused(dead, start('sorcier', spell(1))), [ViolationCode.warriorRetired]);
      expect(engine.missingStartingSpells(dead, dead.warrior('sorcier')!), 0);
    });

    test('donnée absente (Prêtre de Taal) : rien à tirer', () {
      var s = (creation.createWarband(typeId: 'ostlanders', name: 'Test') as Accepted).state;
      s = (creation.apply(s, const RecruitHero(id: 'p', typeId: 'priest_of_taal')) as Accepted).state;
      expect(catalog.warband('ostlanders')!.warrior('priest_of_taal')!.startingSpells, isNull);
      expect(engine.missingStartingSpells(s, s.warrior('p')!), 0);
    });

    test('tous les autres lanceurs ont leurs sorts de départ (données)', () {
      final casters = [
        for (final band in catalog.warbands)
          for (final h in band.heroes)
            if (h.spellList != null) (h.id, h.startingSpells),
      ];
      // V1 : 9 lanceurs, dont le Prêtre de Taal sans donnée ; V2-5 : bandes du grade 1b.
      expect(casters.length, greaterThanOrEqualTo(9));
      // Sans donnée sourcée (TODO dans docs/REMARQUES.md).
      expect(casters.where((c) => c.$2 == null).map((c) => c.$1).toSet(), startingSpellsUnknown);
    });
  });
}
