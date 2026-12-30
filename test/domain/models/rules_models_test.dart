import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/rules/rules_loader.dart';
import 'package:mordheim_app/domain/models/rules/hired_sword.dart';
import 'package:mordheim_app/domain/models/rules/equipment.dart';
import 'package:mordheim_app/domain/models/rules/profile.dart';
import 'package:mordheim_app/domain/models/rules/progression_rules.dart';
import 'package:mordheim_app/domain/models/rules/rules_catalog.dart';
import 'package:mordheim_app/domain/models/rules/stat.dart';
import 'package:mordheim_app/domain/models/rules/warband_def.dart';

import '../../support/rules_sources.dart';

void main() {
  late RulesCatalog catalog;
  setUpAll(() async => catalog = await RulesLoader(MemoryRulesSource.real()).load());

  test('profil et attributs d\'un Héros (Skaven Eshin, données JSON)', () {
    final eshin = catalog.warband('skaven_eshin')!;
    final adept = eshin.warrior('assassin_adept')!;
    expect(adept.isHero, isTrue);
    expect(adept.isLeader, isTrue);
    expect(adept.profile[Stat.m], 6);
    expect(adept.profile[Stat.ld], 7);
    expect(adept.profile.display(Stat.ws), '4');
    expect(eshin.warrior('rat_ogre')!.largeCreature, isTrue);
    expect(eshin.warrior('giant_rat')!.groupMax, 5);
    expect(eshin.warrior('verminkin')!.max, isNull, reason: 'illimité');
  });

  test('mouvement en dés (Squig des cavernes)', () {
    final squig = catalog.warband('horde_orque')!.warrior('cave_squig')!;
    expect(squig.profile[Stat.m], isNull);
    expect(squig.profile.display(Stat.m), '2D6');
    expect(squig.constraints.single.type, ConstraintType.maxNotMoreThan);
  });

  test('profil composite (Char de la peste)', () {
    final cart = catalog.warband('carnaval_du_chaos')!.warrior('plague_cart')!;
    expect(cart.profile.components.keys, containsAll(['cart', 'wheel', 'horse', 'guardian']));
    expect(cart.profile.components['horse']![Stat.m], 8);
  });

  test('profil : aller-retour JSON et égalité', () {
    final json = {
      'M': '2D6',
      'WS': 4,
      'BS': 0,
      'S': 5,
      'T': 3,
      'W': 1,
      'I': 3,
      'A': 1,
      'Ld': 5,
      'horse': {'M': 8},
    };
    final profile = Profile.fromJson(json);
    expect(profile.toJson(), json);
    expect(Profile.fromJson(json), profile);
    expect(Profile.fromJson(json).hashCode, profile.hashCode);
    expect(profile.toString(), contains('CC=4'));
    expect(() => Profile.fromJson({'WS': 'x'}), throwsFormatException);
  });

  test('équipement : rareté, catégories, entrées de liste', () {
    expect(catalog.equipment['dagger']!.rarity, const Rarity.common());
    expect(catalog.equipment['pistol']!.rarity.level, 8);
    expect(catalog.equipment['holy_relic']!.rarity.level, 8); // Rare 8 (V2-2, Trading Post)
    // Rareté inconnue : seulement les objets des bandes des grades 1b et 2b dont la
    // source ne donne pas la rareté (docs/REMARQUES.md), chacun expliqué.
    final unknown = catalog.equipment.values.where((i) => i.rarity.isUnknown);
    expect(
      {for (final i in unknown) i.id},
      {
        'throwing_axe', // Bandits du Hochland : TODO
        'ball_shot', 'chain_shot', 'grape_shot', // munitions des Pirates
        for (final s in ['orc', 'undead', 'empire', 'chaos', 'skink', 'witch_elf']) 'pit_style_$s', // Gladiateurs
        'skeleton_chariot', // Gardiens des tombes : 0-1 par bande
        'fire_bomb', // Orques pirates (grade 2b) : TODO
        'dwarven_pistol', 'double_barrelled_blunderbuss', // Tueurs pirates (grade 2b) : TODO
        // Mutiny in Marienburg (grade 2b) : rareté absente des PDF
        'scythe', 'mortis_engine', // Night Haint
        'riverboat', 'river_barge', // Strigany, Fantômes des mers, Guet
        'willow_wood_armour', 'oaken_armour', // Garde des marais
        'book_of_bad_ideas', // Ingénieurs exilés
        'field_trebuchet', // Chevaliers des Landes amères : « spécial »
        'steel_cloth', // Mootlanders militants
        'falconry_glove', 'watch_carriage', 'marienburg_map', // Guet de Marienburg
        'kumfy_gear', // Orques sauvages de Karak Azgal
        'clockwork_pistol', 'clockwork_rifle', 'orichalcum_token', 'staff_cw', // Horlogers (Sealed City)
        'pavise_hg', // Garde de la maison Baluardo
        'scourge_rel', 'mule_rel', 'slave_rel', // Relics of the Crusades
      },
    );
    for (final i in unknown) {
      expect(i.source, isNotNull, reason: i.id);
      expect(i.rarityNote ?? i.rules.join(), isNotEmpty, reason: i.id);
    }
    expect(catalog.equipment['blessed_water']!.rarityNote, contains('Sœurs de Sigmar'));
    expect(catalog.equipment['sword']!.category, EquipmentCategory.melee);
    expect(Rarity.toJson(const Rarity.rare(9)), 9);
    expect(Rarity.toJson(const Rarity.common()), 'commun');
    expect(const Rarity.unknown().toString(), 'Rareté inconnue');

    final dwarves = catalog.warband('chasseurs_de_tresors_nains')!;
    final gromril = dwarves.equipmentLists.values.expand((l) => l.items).firstWhere((e) => e.item == 'gromril_weapon');
    expect(gromril.cost, isNull);
    expect(gromril.costMultiplier, 3);
  });

  test('progression : tables et maximums raciaux', () {
    final p = catalog.progression;
    expect(p.heroAdvanceTable.firstWhere((r) => r.min <= 6 && 6 <= r.max).result, AdvanceResult.split);
    expect(p.henchmanAdvanceTable.last.result, AdvanceResult.ladsGotTalent);
    expect(p.racialMaximums['humain']![Stat.ws], 6);
    expect(p.racialMaximums['nain']![Stat.m], 3);
    expect(p.warbandRating.pointsPerLargeCreature, 20);
  });

  test('variantes de Mercenaires : une famille, des règles spéciales distinctes', () {
    final mercs = catalog.warbands.where((w) => w.family == 'mercenaires').toList();
    expect(mercs, hasLength(3));
    expect(catalog.warband('mercenaires_marienburg')!.startingGold, 600);
    expect(mercs.map((w) => w.specialRules.first.id).toSet(), hasLength(3));
  });

  test('les modèles se resérialisent sans perte', () {
    for (final w in catalog.warbands) {
      // Les types de francs-tireurs sont ajoutés par le catalogue, hors du
      // fichier de la bande.
      expect(WarbandDef.fromJson(w.toJson()), w.copyWith(hiredSwordTypes: []), reason: w.id);
    }
    for (final h in catalog.hiredSwords.values) {
      expect(HiredSwordDef.fromJson(h.toJson()), h, reason: h.id);
    }
    final p = catalog.progression;
    expect(ProgressionRules.fromJson(p.toJson()), p);
  });
}
