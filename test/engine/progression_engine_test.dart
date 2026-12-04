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
}
