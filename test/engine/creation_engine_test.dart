import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/rules/rules_loader.dart';
import 'package:mordheim_app/domain/engine/creation_actions.dart';
import 'package:mordheim_app/domain/engine/creation_engine.dart';
import 'package:mordheim_app/domain/engine/rule_violation.dart';
import 'package:mordheim_app/domain/models/rules/rules_catalog.dart';
import 'package:mordheim_app/domain/models/warband/warband_state.dart';

import '../support/rules_sources.dart';

late CreationEngine engine;

WarbandState newBand(String typeId, {int? gold}) =>
    (engine.createWarband(typeId: typeId, name: 'Test', startingGold: gold) as Accepted).state;

/// Applique une suite d'actions qui doivent toutes être acceptées.
WarbandState ok(WarbandState state, List<CreationAction> actions) {
  for (final action in actions) {
    final result = engine.apply(state, action);
    if (result is Rejected) fail('Action refusée ($action) : ${result.violations}');
    state = (result as Accepted).state;
  }
  return state;
}

/// Applique une action qui doit être refusée ; renvoie les codes.
List<ViolationCode> refused(WarbandState state, CreationAction action) {
  final result = engine.apply(state, action);
  if (result is Accepted) fail('Action acceptée à tort : $action');
  return (result as Rejected).violations.map((v) => v.code).toList();
}

List<ViolationCode> codes(WarbandState state) => engine.validate(state).map((v) => v.code).toList();

RecruitHero hero(String id, String type) => RecruitHero(id: id, typeId: type);
RecruitHenchmen gang(String id, String type, int size) => RecruitHenchmen(id: id, typeId: type, size: size);
AddEquipment buy(String id, String item, {bool pair = false, String? base}) => AddEquipment(
  warriorId: id,
  item: OwnedItem(item: item, pair: pair, baseItem: base),
);

Future<RulesCatalog> loadEdited(void Function(MemoryRulesSource source) edit) {
  final source = MemoryRulesSource.real();
  edit(source);
  return RulesLoader(source).load();
}

void main() {
  late RulesCatalog catalog;
  setUpAll(() async => catalog = await RulesLoader(MemoryRulesSource.real()).load());
  setUp(() => engine = CreationEngine(catalog));

  group('critères d\'acceptation L1 (SPEC §6)', () {
    test('bande valide', () {
      // Skaven Eshin : coûts des données JSON.
      final s = ok(newBand('skaven_eshin'), [
        hero('chef', 'assassin_adept'), // 60
        buy('chef', 'dagger'), // gratuite
        buy('chef', 'sword'), // 10
        hero('n1', 'black_skaven'), // 40
        hero('n2', 'black_skaven'), // 40
        gang('v', 'verminkin', 5), // 5 × 20
        buy('v', 'spear'), // 5 × 10
      ]);
      expect(engine.validate(s), isEmpty);
      expect(engine.totalCost(s), 300);
      expect(engine.treasury(s), 200);
      expect(engine.modelCount(s), 8);
      // 8 figurines × 5 + XP de départ (20 + 8 + 8).
      expect(engine.rating(s), 76);
    });

    test('chef manquant', () {
      final s = ok(newBand('skaven_eshin'), [hero('n1', 'black_skaven'), gang('v', 'verminkin', 3)]);
      expect(codes(s), [ViolationCode.missingLeader]);
      expect(engine.validate(s).single.message, 'La bande doit avoir un chef : Adepte assassin.');
    });

    test('7 Héros refusés', () async {
      // Aucune bande V1 n'autorise 7 Héros par ses limites de type : on relève
      // la limite des Skaven noirs pour atteindre la règle des 6 Héros.
      final edited = await loadEdited(
        (src) => src.editJson('warbands/skaven_eshin.json', (j) {
          ((j['heroes']! as List)[1] as Map)['max'] = 4;
        }),
      );
      engine = CreationEngine(edited);
      final s = ok(newBand('skaven_eshin'), [
        hero('h1', 'assassin_adept'),
        for (var i = 2; i <= 5; i++) hero('h$i', 'black_skaven'),
        hero('h6', 'eshin_sorcerer'),
      ]);
      expect(s.heroes, hasLength(6));
      expect(refused(s, hero('h7', 'night_runner')), [ViolationCode.tooManyHeroes]);
      final result = engine.apply(s, hero('h7', 'night_runner')) as Rejected;
      expect(result.violations.single.message, '6 Héros au maximum, chef compris (actuellement 7).');
    });

    test('budget dépassé', () {
      final s = ok(newBand('skaven_eshin'), [
        hero('chef', 'assassin_adept'), // 60
        gang('ogre', 'rat_ogre', 1), // 210
        hero('n1', 'black_skaven'), // 40
        hero('n2', 'black_skaven'), // 40
        hero('sorcier', 'eshin_sorcerer'), // 45
        gang('v', 'verminkin', 5), // 100
      ]);
      expect(engine.treasury(s), 5);
      expect(refused(s, gang('rats', 'giant_rat', 1)), [ViolationCode.negativeTreasury]);
      expect(refused(s, buy('chef', 'sword')), [ViolationCode.negativeTreasury]);
      expect(refused(s, const SetGroupSize(warriorId: 'v', size: 6)), contains(ViolationCode.negativeTreasury));
    });

    test('arme hors liste', () {
      final s = ok(newBand('skaven_eshin'), [gang('v', 'verminkin', 2), gang('rats', 'giant_rat', 2)]);
      // La sarbacane est dans la liste des Héros, pas des hommes de main.
      expect(refused(s, buy('v', 'blowpipe')), [ViolationCode.itemNotInList]);
      expect(refused(s, buy('v', 'inexistant')), [ViolationCode.itemNotInList]);
      // Les rats géants n'ont aucune liste d'équipement.
      expect(refused(s, buy('rats', 'dagger')), [ViolationCode.noEquipmentAllowed]);
    });

    test('groupe de 6 refusé', () {
      final s = newBand('skaven_eshin');
      expect(refused(s, gang('v', 'verminkin', 6)), [ViolationCode.groupSize]);
      expect(refused(s, gang('v', 'verminkin', 0)), [ViolationCode.groupSize]);
      final g = ok(s, [gang('v', 'verminkin', 5)]);
      expect(refused(g, const SetGroupSize(warriorId: 'v', size: 6)), [ViolationCode.groupSize]);
      expect(
        engine.apply(s, gang('v', 'verminkin', 6)),
        isA<Rejected>().having(
          (r) => r.violations.single.message,
          'message',
          'Vermineux : un groupe compte de 1 à 5 figurine(s) (demandé : 6).',
        ),
      );
    });
  });

  group('création de bande', () {
    test('budget proposé selon la bande, modifiable', () {
      expect(newBand('skaven_eshin').startingGold, 500);
      expect(newBand('mercenaires_marienburg').startingGold, 600);
      expect(newBand('skaven_eshin', gold: 700).startingGold, 700);
    });

    test('type de bande inconnu ou budget négatif', () {
      expect(engine.createWarband(typeId: 'elfes', name: 'x'), isA<Rejected>());
      expect(engine.createWarband(typeId: 'skaven_eshin', name: 'x', startingGold: -1), isA<Rejected>());
      expect(
        () => engine.validate(const WarbandState(typeId: 'elfes', name: 'x', startingGold: 0)),
        throwsArgumentError,
      );
    });

    test('limite par type de Héros (0-2)', () {
      final s = ok(newBand('skaven_eshin'), [hero('a', 'black_skaven'), hero('b', 'black_skaven')]);
      expect(refused(s, hero('c', 'black_skaven')), [ViolationCode.typeMaximum]);
      ok(s, [hero('c2', 'assassin_adept')]);
    });

    test('un seul chef', () {
      final s = ok(newBand('skaven_eshin'), [hero('a', 'assassin_adept')]);
      expect(refused(s, hero('b', 'assassin_adept')), [ViolationCode.typeMaximum]);
    });

    test('limite par type d\'hommes de main, en figurines', () {
      // Tireurs de Middenheim : 0-7.
      final s = ok(newBand('mercenaires_middenheim'), [gang('t1', 'marksman', 5)]);
      expect(refused(s, gang('t2', 'marksman', 3)), [ViolationCode.typeMaximum]);
      ok(s, [gang('t2', 'marksman', 2)]);
    });

    test('effectif maximum de la bande', () {
      final s = ok(newBand('skaven_eshin'), [
        hero('chef', 'assassin_adept'),
        for (var i = 0; i < 3; i++) gang('v$i', 'verminkin', 5),
        gang('v3', 'verminkin', 4),
      ]);
      expect(engine.modelCount(s), 20);
      expect(refused(s, hero('n', 'night_runner')), [ViolationCode.tooManyWarriors]);
      expect(refused(s, const SetGroupSize(warriorId: 'v3', size: 5)), [ViolationCode.tooManyWarriors]);
    });

    test('effectif maximum augmenté par un Char de la peste (15 → 17)', () {
      var s = newBand('carnaval_du_chaos', gold: 2000);
      expect(engine.maxWarriors(s), 15);
      s = ok(s, [gang('char', 'plague_cart', 1)]);
      expect(engine.maxWarriors(s), 17);
    });

    test('trop peu de figurines', () {
      final s = ok(newBand('skaven_eshin'), [hero('chef', 'assassin_adept'), hero('n', 'black_skaven')]);
      expect(codes(s), [ViolationCode.tooFewWarriors]);
      expect(engine.validate(s).single.message, 'La bande doit compter au moins 3 figurines (actuellement 2).');
    });

    test('minimum par type', () async {
      final edited = await loadEdited(
        (src) => src.editJson('warbands/skaven_eshin.json', (j) {
          ((j['henchmen']! as List)[0] as Map)['min'] = 3;
        }),
      );
      engine = CreationEngine(edited);
      final s = ok(newBand('skaven_eshin'), [hero('chef', 'assassin_adept'), gang('v', 'verminkin', 2)]);
      expect(codes(s), [ViolationCode.typeMinimum]);
    });

    test('renvoyer un guerrier rend son coût au trésor', () {
      var s = ok(newBand('skaven_eshin'), [gang('v', 'verminkin', 3), buy('v', 'sword')]);
      expect(engine.treasury(s), 500 - 3 * 30);
      s = ok(s, [const RemoveWarrior('v')]);
      expect(engine.treasury(s), 500);
      expect(s.henchmen, isEmpty);
    });

    test('ajouter ou retirer des membres d\'un groupe change le coût (F04)', () {
      var s = ok(newBand('skaven_eshin'), [gang('v', 'verminkin', 2), buy('v', 'spear')]);
      expect(engine.warriorCost(s, s.warrior('v')!), 60);
      s = ok(s, [const SetGroupSize(warriorId: 'v', size: 4)]);
      expect(engine.warriorCost(s, s.warrior('v')!), 120);
    });

    test('expérience de départ', () {
      final s = ok(newBand('skaven_eshin'), [hero('chef', 'assassin_adept'), gang('v', 'verminkin', 2)]);
      expect(s.warrior('chef')!.totalXp, 20);
      expect(s.warrior('v')!.totalXp, 0);
    });

    test('valeur de bande : 20 points par grande créature', () {
      final s = ok(newBand('skaven_eshin'), [gang('ogre', 'rat_ogre', 1), gang('rats', 'giant_rat', 3)]);
      expect(engine.rating(s), 20 + 3 * 5);
    });

    test('actions sur des identifiants invalides', () {
      final s = ok(newBand('skaven_eshin'), [hero('chef', 'assassin_adept'), gang('v', 'verminkin', 2)]);
      expect(refused(s, hero('chef', 'black_skaven')), [ViolationCode.duplicateWarriorId]);
      expect(refused(s, gang('chef', 'verminkin', 1)), [ViolationCode.duplicateWarriorId]);
      expect(refused(s, hero('x', 'dragon')), [ViolationCode.unknownWarriorType]);
      expect(refused(s, gang('x', 'dragon', 1)), [ViolationCode.unknownWarriorType]);
      expect(refused(s, hero('x', 'verminkin')), [ViolationCode.wrongWarriorKind]);
      expect(refused(s, gang('x', 'black_skaven', 1)), [ViolationCode.wrongWarriorKind]);
      expect(refused(s, const SetGroupSize(warriorId: 'chef', size: 2)), [ViolationCode.wrongWarriorKind]);
      for (final action in <CreationAction>[
        const SetGroupSize(warriorId: 'x', size: 2),
        const RemoveWarrior('x'),
        buy('x', 'sword'),
        const RemoveEquipment(warriorId: 'x', index: 0),
        const AddOption(warriorId: 'x', optionId: 'a'),
        const RemoveOption(warriorId: 'x', optionId: 'a'),
      ]) {
        expect(refused(s, action), [ViolationCode.unknownWarrior]);
      }
      expect(refused(s, const RemoveEquipment(warriorId: 'chef', index: 0)), [ViolationCode.noSuchItem]);
    });
  });

  group('équipement (F05)', () {
    test('la première dague est gratuite, la seconde compte comme arme', () {
      var s = ok(newBand('skaven_eshin'), [hero('chef', 'assassin_adept'), buy('chef', 'dagger')]);
      expect(engine.treasury(s), 440);
      s = ok(s, [buy('chef', 'dagger')]);
      expect(engine.treasury(s), 438);
      s = ok(s, [buy('chef', 'sword')]);
      // Dague gratuite + 2 armes : complet.
      expect(refused(s, buy('chef', 'spear')), [ViolationCode.tooManyMeleeWeapons]);
    });

    test('2 armes de corps à corps en plus de la dague gratuite', () {
      final s = ok(newBand('skaven_eshin'), [
        hero('chef', 'assassin_adept'),
        buy('chef', 'sword'),
        buy('chef', 'spear'),
      ]);
      expect(refused(s, buy('chef', 'halberd')), [ViolationCode.tooManyMeleeWeapons]);
      ok(s, [buy('chef', 'dagger')]);
    });

    test('2 armes de tir différentes ; une paire de pistolets compte pour une', () {
      var s = ok(newBand('skaven_eshin', gold: 1000), [hero('chef', 'assassin_adept')]);
      s = ok(s, [buy('chef', 'warplock_pistol', pair: true)]);
      expect(engine.treasury(s), 1000 - 60 - 70);
      expect(refused(s, buy('chef', 'warplock_pistol')), [ViolationCode.duplicateMissileWeapon]);
      s = ok(s, [buy('chef', 'sling')]);
      expect(refused(s, buy('chef', 'blowpipe')), [ViolationCode.tooManyMissileWeapons]);
    });

    test('paire impossible pour un objet sans prix de paire', () {
      final s = ok(newBand('skaven_eshin'), [hero('chef', 'assassin_adept')]);
      expect(refused(s, buy('chef', 'sword', pair: true)), [ViolationCode.pairNotAvailable]);
    });

    test('coût de l\'équipement multiplié par la taille du groupe', () {
      final s = ok(newBand('skaven_eshin'), [gang('v', 'verminkin', 4), buy('v', 'dagger'), buy('v', 'light_armour')]);
      expect(engine.totalCost(s), 4 * (20 + 20));
    });

    test('objet réservé à certains guerriers (restrictedTo)', () {
      final s = ok(newBand('mercenaires_middenheim'), [hero('c', 'captain'), gang('w', 'warrior', 1)]);
      ok(s, [buy('c', 'wolfcloak')]);
      expect(refused(s, buy('w', 'wolfcloak')), [ViolationCode.itemRestricted]);
    });

    test('catégorie ou objet interdit au guerrier (equipmentRestriction)', () {
      final kislev = ok(newBand('kislevites'), [hero('e', 'esaul')]);
      expect(refused(kislev, buy('e', 'light_armour')), [ViolationCode.itemExcluded]);
      ok(kislev, [buy('e', 'sword')]);
      final ost = ok(newBand('ostlanders'), [hero('p', 'priest_of_taal')]);
      expect(refused(ost, buy('p', 'heavy_armour')), [ViolationCode.itemExcluded]);
      ok(ost, [buy('p', 'light_armour')]);
    });

    test('arme en gromril : 3 fois le prix de l\'arme de base', () {
      final s = ok(newBand('chasseurs_de_tresors_nains'), [hero('n', 'noble')]);
      final g = ok(s, [buy('n', 'gromril_weapon', base: 'axe')]);
      expect(engine.treasury(g), 500 - 85 - 3 * 5);
      expect(refused(s, buy('n', 'gromril_weapon')), [ViolationCode.invalidBaseItem]);
      expect(refused(s, buy('n', 'gromril_weapon', base: 'helmet')), [ViolationCode.invalidBaseItem]);
      expect(refused(s, buy('n', 'gromril_weapon', base: 'gromril_weapon')), [ViolationCode.invalidBaseItem]);
      expect(refused(s, buy('n', 'axe', base: 'sword')), [ViolationCode.invalidBaseItem]);
    });

    test('retirer un objet', () {
      var s = ok(newBand('skaven_eshin'), [hero('chef', 'assassin_adept'), buy('chef', 'sword'), buy('chef', 'spear')]);
      s = ok(s, [const RemoveEquipment(warriorId: 'chef', index: 0)]);
      expect(s.warrior('chef')!.equipment.single.item, 'spear');
      expect(engine.treasury(s), 500 - 60 - 10);
    });
  });

  group('options payantes', () {
    test('première mutation au prix indiqué, les suivantes au double', () {
      var s = ok(newBand('culte_des_possedes'), [hero('m', 'mutant')]);
      s = ok(s, [const AddOption(warriorId: 'm', optionId: 'daemon_soul')]); // 20
      expect(engine.treasury(s), 500 - 25 - 20);
      s = ok(s, [const AddOption(warriorId: 'm', optionId: 'spines')]); // 35 × 2
      expect(engine.treasury(s), 500 - 25 - 20 - 70);
      s = ok(s, [const RemoveOption(warriorId: 'm', optionId: 'daemon_soul')]);
      expect(engine.treasury(s), 500 - 25 - 35);
    });

    test('tarif « flat » : chaque option à son propre prix, sans doublement (V2-5)', () {
      // Town Cryer 23 (Hommes-lézards) : marques sacrées à prix fixe.
      var s = ok(newBand('hommes_lezards'), [hero('p', 'skink_priest')]);
      s = ok(s, [const AddOption(warriorId: 'p', optionId: 'poison_glands')]); // 40
      s = ok(s, [const AddOption(warriorId: 'p', optionId: 'mark_of_the_old_ones')]); // 50
      expect(engine.treasury(s), 500 - 60 - 40 - 50);
    });

    test('option obligatoire : un Mutant a au moins une mutation', () {
      final s = ok(newBand('culte_des_possedes'), [
        hero('chef', 'magister'),
        hero('m', 'mutant'),
        hero('p', 'possessed'),
      ]);
      expect(codes(s), [ViolationCode.optionsBelowMinimum]);
      expect(engine.validate(s).single.message, 'Mutant : au moins 1 option(s) parmi Mutations.');
    });

    test('options invalides', () {
      final s = ok(newBand('culte_des_possedes'), [hero('chef', 'magister'), hero('m', 'mutant')]);
      expect(refused(s, const AddOption(warriorId: 'chef', optionId: 'spines')), [ViolationCode.optionsNotAllowed]);
      expect(refused(s, const AddOption(warriorId: 'm', optionId: 'ailes')), [ViolationCode.unknownOption]);
      final m = ok(s, [const AddOption(warriorId: 'm', optionId: 'spines')]);
      expect(refused(m, const AddOption(warriorId: 'm', optionId: 'spines')), [ViolationCode.duplicateOption]);
    });
  });

  group('contraintes des bandes', () {
    test('un Ours dressé nécessite un Dresseur d\'ours', () {
      final s = newBand('kislevites');
      expect(refused(s, gang('ours', 'trained_bear', 1)), [ViolationCode.constraint]);
      ok(s, [hero('d', 'bear_tamer'), gang('ours', 'trained_bear', 1)]);
    });

    test('au plus 2 Gobelins par Orque', () {
      final s = ok(newBand('horde_orque'), [hero('boss', 'orc_boss')]);
      ok(s, [gang('g', 'goblin_warrior', 2)]);
      expect(refused(s, gang('g', 'goblin_warrior', 3)), [ViolationCode.constraint]);
      final big = ok(s, [gang('o', 'orc_boy', 1), gang('g', 'goblin_warrior', 4)]);
      expect(engine.validate(big), isEmpty);
    });

    test('réduire un groupe reste possible même si une contrainte est alors enfreinte', () {
      final s = ok(newBand('horde_orque'), [
        hero('boss', 'orc_boss'),
        gang('g', 'goblin_warrior', 2),
        gang('sq', 'cave_squig', 2),
      ]);
      final reduced = ok(s, [const SetGroupSize(warriorId: 'g', size: 1)]);
      expect(codes(reduced), [ViolationCode.constraint]);
      // Mais pas en dessous de la taille minimale d'un groupe.
      expect(refused(s, const SetGroupSize(warriorId: 'g', size: 0)), [ViolationCode.groupSize]);
      // Et augmenter les Squigs reste refusé tant que la contrainte est enfreinte.
      // (même règle, même sujet : déjà enfreinte, donc non bloquante — signalée par validate)
      expect(codes(ok(reduced, [const SetGroupSize(warriorId: 'sq', size: 3)])), [ViolationCode.constraint]);
    });

    test('jamais plus de Squigs que de Gobelins', () {
      final s = ok(newBand('horde_orque'), [hero('boss', 'orc_boss'), gang('g', 'goblin_warrior', 2)]);
      ok(s, [gang('sq', 'cave_squig', 2)]);
      expect(refused(s, gang('sq', 'cave_squig', 3)), [ViolationCode.constraint]);
    });

    test('renvoyer un guerrier reste possible ; la validation signale la contrainte', () {
      var s = ok(newBand('kislevites'), [
        hero('chef', 'druzhina_captain'),
        hero('d', 'bear_tamer'),
        gang('ours', 'trained_bear', 1),
        gang('w', 'warrior', 2),
      ]);
      s = ok(s, [const RemoveWarrior('d')]);
      expect(codes(s), [ViolationCode.constraint]);
      // Une contrainte déjà enfreinte ne bloque pas les autres actions.
      s = ok(s, [hero('y', 'youth')]);
      expect(engine.validate(s).single.message, "Ours dressé : Nécessite un Dresseur d'ours dans la bande.");
    });
  });

  test('l\'état se sérialise sans perte (instantanés)', () {
    final s = ok(newBand('chasseurs_de_tresors_nains'), [
      hero('n', 'noble'),
      buy('n', 'gromril_weapon', base: 'axe'),
      buy('n', 'pistol', pair: true),
      gang('c', 'clansman', 3),
    ]);
    expect(WarbandState.fromJson(s.toJson()), s);
  });

  test('libellé d\'un guerrier nommé dans les messages', () {
    final s = ok(newBand('skaven_eshin'), [
      const RecruitHenchmen(id: 'v', typeId: 'verminkin', size: 2, name: 'Les Rongeurs'),
    ]);
    final r = engine.apply(s, buy('v', 'blowpipe')) as Rejected;
    expect(r.violations.single.message, startsWith('Les Rongeurs (Vermineux) : « Sarbacane » ne fait pas partie'));
    expect(r.violations.single.toString(), r.violations.single.message);
  });

  test('égalité des violations', () {
    const a = RuleViolation(ViolationCode.groupSize, 'm', subject: 'x');
    expect(a, const RuleViolation(ViolationCode.groupSize, 'm', subject: 'x'));
    expect(a.hashCode, const RuleViolation(ViolationCode.groupSize, 'm', subject: 'x').hashCode);
    expect(a == const RuleViolation(ViolationCode.groupSize, 'autre', subject: 'x'), isFalse);
    expect(a.key, (ViolationCode.groupSize, 'x'));
  });

  group('contraintes sur plusieurs types (V2-5)', () {
    test('Écuyers : pas plus que de Chevaliers (errants et de quête additionnés)', () {
      // Chevaliers bretonniens : la contrainte « units » porte sur un Héros.
      var s = ok(newBand('bretonniens'), [hero('q', 'questing_knight'), hero('e1', 'squire')]);
      expect(refused(s, hero('e2', 'squire')), [ViolationCode.constraint]);
      s = ok(s, [hero('k', 'knight_errant'), hero('e2', 'squire')]);
      expect(refused(s, hero('e3', 'squire')), [ViolationCode.constraint]);
      expect(codes(s), isEmpty);
      // Retirer un Chevalier reste possible ; la bande signale alors la contrainte.
      s = ok(s, [const RemoveWarrior('k')]);
      expect(codes(s), [ViolationCode.constraint]);
    });
  });
}
