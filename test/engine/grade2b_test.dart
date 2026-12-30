// Bandes du grade 2b (lot C) : extensions du moteur demandées par les
// nouvelles listes, et contrôles de données propres à ces bandes.
import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/rules/rules_loader.dart';
import 'package:mordheim_app/domain/engine/creation_actions.dart';
import 'package:mordheim_app/domain/engine/creation_engine.dart';
import 'package:mordheim_app/domain/engine/rule_violation.dart';
import 'package:mordheim_app/domain/models/rules/rules_catalog.dart';
import 'package:mordheim_app/domain/models/warband/warband_state.dart';

import '../support/rules_sources.dart';

late RulesCatalog rules;
late CreationEngine engine;

WarbandState ok(WarbandState state, List<CreationAction> actions) {
  for (final action in actions) {
    final result = engine.apply(state, action);
    if (result is Rejected) fail('Action refusée ($action) : ${result.violations}');
    state = (result as Accepted).state;
  }
  return state;
}

List<ViolationCode> refused(WarbandState state, CreationAction action) {
  final result = engine.apply(state, action);
  if (result is Accepted) fail('Action acceptée à tort : $action');
  return (result as Rejected).violations.map((v) => v.code).toList();
}

void main() {
  setUpAll(() async {
    rules = await RulesLoader(MemoryRulesSource.real()).load();
    engine = CreationEngine(rules);
  });

  test('toutes les bandes 2b sont chargées, avec le grade 2b et une source Broheim', () {
    for (final id in grade2bWarbands) {
      final def = rules.warband(id);
      expect(def, isNotNull, reason: id);
      expect(def!.grade.name, 'g2b', reason: id);
      expect(def.source, contains('broheim.net'), reason: id);
    }
  });

  test('effectif maximum augmenté par une option achetée (Don d\'Abhorash, Dragons de sang)', () {
    var state = ok(const WarbandState(typeId: 'dragons_de_sang', name: 'Test', startingGold: 500), [
      const RecruitHero(id: 'v', typeId: 'vampire'),
    ]);
    expect(engine.maxWarriors(state), 12);
    state = ok(state, [const AddOption(warriorId: 'v', optionId: 'gift_of_abhorash')]);
    expect(engine.maxWarriors(state), 13);
    // Capacités de lignée : la première à son prix, la suivante au double.
    final before = engine.treasury(state);
    state = ok(state, [const AddOption(warriorId: 'v', optionId: 'red_fury')]);
    expect(before - engine.treasury(state), 60);
  });

  test('au plus N guerriers par guerrier d\'un type (0-4 Hommes d\'armes par Chevalier, Disciples de Maldred)', () {
    var state = ok(const WarbandState(typeId: 'disciples_de_maldred', name: 'Test', startingGold: 500), [
      const RecruitHero(id: 'p', typeId: 'prophet'),
    ]);
    expect(refused(state, const RecruitHenchmen(id: 'h', typeId: 'man_at_arms', size: 1)), [ViolationCode.constraint]);
    state = ok(state, [
      const RecruitHero(id: 'k', typeId: 'questing_knight'),
      const RecruitHenchmen(id: 'h', typeId: 'man_at_arms', size: 4),
    ]);
    expect(refused(state, const SetGroupSize(warriorId: 'h', size: 5)), [ViolationCode.constraint]);
  });

  test('Spécialistes des Corsaires : réservés à la bande, gratuits, un seul à la fois', () {
    final corsairs = rules.warband('corsaires_elfes_noirs')!;
    final ids = rules.hiredSwordsFor(corsairs).map((h) => h.id).toSet();
    expect(ids, containsAll(['corsair_assassin', 'corsair_sorceress', 'corsair_beastmaster', 'corsair_witch_elf']));
    expect(rules.hiredSwordsFor(rules.warband('elfes_noirs')!).map((h) => h.id), isNot(contains('corsair_assassin')));
    var state = ok(const WarbandState(typeId: 'corsaires_elfes_noirs', name: 'Test', startingGold: 500), [
      const RecruitHero(id: 'c', typeId: 'captain'),
      const HireSword(id: 's', typeId: 'corsair_witch_elf'),
    ]);
    expect(engine.treasury(state), 500 - 70);
    expect(
      refused(state, const HireSword(id: 's2', typeId: 'corsair_assassin')),
      contains(ViolationCode.hiredSwordExcluded),
    );
  });
}
