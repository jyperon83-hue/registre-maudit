import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/rules/rules_loader.dart';
import 'package:mordheim_app/domain/models/rules/post_battle_rules.dart';
import 'package:mordheim_app/domain/models/rules/warband_def.dart';

import '../../support/rules_sources.dart';

/// Les 15 listes de la V1 : 13 bandes Core + 1a, dont 3 variantes de
/// Mercenaires (SPEC §3.1).

/// Charge [source] et renvoie les messages d'erreur (échoue si le chargement
/// réussit).
Future<List<String>> loadErrors(MemoryRulesSource source) async {
  try {
    await RulesLoader(source).load();
  } on RulesLoadException catch (e) {
    return e.errors.map((e) => e.toString()).toList();
  }
  fail('le chargement aurait dû échouer');
}

void main() {
  late MemoryRulesSource source;
  setUp(() => source = MemoryRulesSource.real());

  group('données réelles', () {
    // Retours de test (30/12/2026) : règles spéciales de l'équipement
    // décrites au « ? ». Livre de règles : la hallebarde est seulement à
    // deux mains ; « frappe en dernier » est la règle de l'arme à deux mains.
    test('glossaire des règles d\'équipement : hallebarde, arme à deux mains, libellé le plus long', () async {
      final catalog = await RulesLoader(source).load();
      expect(catalog.equipment['halberd']!.rules.map((r) => catalog.itemRuleFor(r)?.id), ['deux_mains']);
      expect(catalog.equipment['double_handed']!.rules.map((r) => catalog.itemRuleFor(r)?.id), [
        'deux_mains',
        'frappe_en_dernier',
      ]);
      expect(catalog.itemRuleFor('Arme de jet maladroite : pas de malus')!.id, 'arme_de_jet_maladroite');
      expect(catalog.itemRuleFor('Parade du premier coup à chaque round')!.id, 'parade_rondache');
      expect(catalog.itemRuleFor('+1 pour toucher'), isNull);
      // Toutes les armes de corps à corps à règle nommée du livre en ont une.
      for (final id in ['sword', 'mace', 'axe', 'flail', 'spear', 'morning_star', 'steel_whip', 'pistol', 'handgun']) {
        expect(catalog.equipment[id]!.rules.any((r) => catalog.itemRuleFor(r) != null), isTrue, reason: id);
      }
    });

    test('les 15 listes V1 (Core + 1a) et les bandes du grade 1b (V2-5) se chargent sans erreur', () async {
      final catalog = await RulesLoader(source).load();
      final ids = catalog.warbands.map((w) => w.id).toSet();
      expect(ids, containsAll(v1Warbands));
      for (final w in catalog.warbands) {
        final expected = v1Warbands.contains(w.id)
            ? anyOf(Grade.core, Grade.g1a)
            : extraWarbands.contains(w.id)
            ? Grade.g2b
            : Grade.g1b;
        expect(w.grade, expected, reason: w.id);
      }
      expect(ids, hasLength(v1Warbands.length + grade1bWarbands.length + extraWarbands.length));
      expect(ids, containsAll(extraWarbands));
      expect(ids, containsAll(grade1bWarbands));
    });

    test('catalogues communs chargés et références résolues', () async {
      final catalog = await RulesLoader(source).load();
      expect(catalog.equipment, contains('dagger'));
      expect(catalog.skillLists.keys, containsAll(['combat', 'shooting', 'academic', 'strength', 'speed']));
      expect(catalog.spellLists['horned_rat']!.forRoll(1)!.id, 'warpfire');
      expect(catalog.progression.heroAdvanceTable, isNotEmpty);

      final eshin = catalog.warband('skaven_eshin')!;
      expect(catalog.skillList(eshin, 'skaven_special')!.name, 'Compétences Skaven');
      expect(catalog.skillList(eshin, 'combat')!.name, 'Combat');
      expect(catalog.skillList(eshin, 'inconnue'), isNull);
      for (final warband in catalog.warbands) {
        for (final w in warband.allWarriors) {
          // Animaux et créatures sans maximums publiés : `racesWithoutMaximums` (V2-5).
          expect(
            {...catalog.progression.racialMaximums.keys, ...catalog.progression.racesWithoutMaximums.keys},
            contains(w.race),
            reason: '${warband.id}/${w.id}',
          );
          for (final list in w.skillLists) {
            expect(catalog.skillList(warband, list), isNotNull, reason: '${warband.id}/${w.id}/$list');
          }
        }
      }
    });

    test('une bande désactivée dans l\'index n\'est pas chargée', () async {
      source.editJson('index.json', (j) => ((j['warbands']! as List).first as Map)['enabled'] = false);
      source.files.remove('warbands/mercenaires_reikland.json');
      final catalog = await RulesLoader(source).load();
      expect(catalog.warband('mercenaires_reikland'), isNull);
      expect(catalog.warbands, hasLength(v1Warbands.length + grade1bWarbands.length + extraWarbands.length - 1));
    });
  });

  group('fichier invalide : erreur lisible', () {
    test('JSON mal formé : ligne et colonne', () async {
      source.files['warbands/skaven_eshin.json'] = '{\n  "id": "skaven_eshin",\n  "name": oups\n}';
      final errors = await loadErrors(source);
      expect(errors, hasLength(1));
      expect(errors.single, startsWith('warbands/skaven_eshin.json : JSON invalide (ligne 3, colonne 11)'));
    });

    test('fichier de bande absent', () async {
      source.files.remove('warbands/kislevites.json');
      expect(await loadErrors(source), ['warbands/kislevites.json : fichier introuvable']);
    });

    test('mauvais type, champ manquant et champ inconnu, tous signalés', () async {
      source.editJson('warbands/skaven_eshin.json', (j) {
        final hero = (j['heroes']! as List).first as Map<String, Object?>;
        hero['cost'] = '60';
        hero.remove('race');
        hero['coust'] = 60;
      });
      expect(
        await loadErrors(source),
        unorderedEquals([
          'warbands/skaven_eshin.json, heroes[0].cost : type attendu : entier, reçu : texte « 60 »',
          'warbands/skaven_eshin.json, heroes[0] : champ obligatoire manquant : « race »',
          'warbands/skaven_eshin.json, heroes[0] : champ inconnu : « coust »',
        ]),
      );
    });

    test('erreurs de plusieurs fichiers collectées ensemble', () async {
      source.editJson('warbands/averlanders.json', (j) => j['grade'] = 'officiel');
      source.editJson('common/equipment.json', (j) => ((j['items']! as List).first as Map)['category'] = 'magie');
      final errors = await loadErrors(source);
      expect(errors, hasLength(2));
      expect(errors, contains(startsWith('warbands/averlanders.json, grade : valeur « officiel » non autorisée')));
      expect(errors, contains(startsWith('common/equipment.json, items[0].category : valeur « magie » non autorisée')));
    });

    test('sorts de départ sans liste de sorts', () async {
      source.editJson('warbands/skaven_eshin.json', (j) {
        final heroes = (j['heroes']! as List).cast<Map<String, Object?>>();
        heroes[0]['startingSpells'] = 1;
      });
      expect(await loadErrors(source), [
        'warbands/skaven_eshin.json, heroes[0].startingSpells : sorts de départ sans liste de sorts (« spellList »)',
      ]);
    });

    test('objet réservé à une bande inconnue (V2-5)', () async {
      source.editJson('common/equipment.json', (j) {
        final item = (j['items']! as List).cast<Map<String, Object?>>().firstWhere((i) => i['id'] == 'starblade');
        item['warbands'] = ['amazones_lustrie', 'atlantes'];
      });
      final errors = await loadErrors(source);
      expect(errors, hasLength(1));
      expect(errors.single, startsWith('common/equipment.json, items['));
      expect(errors.single, endsWith('].warbands[1] : bande inconnue : « atlantes »'));
    });

    test('contrainte sur plusieurs types : guerrier inconnu, mauvais type, « unit » en trop (V2-5)', () async {
      source.editJson('warbands/bretonniens.json', (j) {
        final squire = (j['heroes']! as List).cast<Map<String, Object?>>().firstWhere((h) => h['id'] == 'squire');
        squire['constraints'] = [
          {
            'type': 'maxNotMoreThan',
            'units': ['questing_knight', 'dragon'],
            'text': 'a',
          },
          {
            'type': 'requires',
            'units': ['questing_knight', 'knight_errant'],
            'unit': 'knight_errant',
            'text': 'b',
          },
        ];
      });
      expect(
        await loadErrors(source),
        unorderedEquals([
          'warbands/bretonniens.json, heroes[2].constraints[0].units[1] : guerrier inconnu dans cette bande : « dragon »',
          'warbands/bretonniens.json, heroes[2].constraints[1].units : « units » ne vaut que pour « maxNotMoreThan » et « maxPerUnits »',
          'warbands/bretonniens.json, heroes[2].constraints[1] : « unit » et « units » ne vont pas ensemble',
        ]),
      );
    });

    test('objet d\'équipement inconnu', () async {
      source.editJson('warbands/skaven_eshin.json', (j) {
        final list = (j['equipmentLists']! as Map)['heros_eshin'] as Map;
        ((list['items']! as List).first as Map)['item'] = 'laser';
      });
      expect(await loadErrors(source), [
        'warbands/skaven_eshin.json, equipmentLists.heros_eshin.items[0].item : '
            'objet inconnu dans common/equipment.json : « laser »',
      ]);
    });

    test('références croisées inconnues (liste, compétences, sorts, race, guerrier)', () async {
      source.editJson('warbands/skaven_eshin.json', (j) {
        final heroes = (j['heroes']! as List).cast<Map<String, Object?>>();
        heroes[0]['equipmentList'] = 'absente';
        heroes[0]['skillLists'] = ['combat', 'cuisine'];
        heroes[0]['race'] = 'martien';
        heroes[2]['spellList'] = 'necromancy';
        j['maxWarriorsModifiers'] = [
          {'ifHas': 'dragon', 'add': 1},
        ];
      });
      final errors = await loadErrors(source);
      expect(
        errors,
        unorderedEquals([
          contains('heroes[0].equipmentList : liste d\'équipement inconnue : « absente »'),
          contains('heroes[0].skillLists : liste de compétences inconnue : « cuisine »'),
          contains('heroes[0].race : race inconnue'),
          contains('heroes[2].spellList : liste de sorts « necromancy » absente de « spellLists »'),
          contains('maxWarriorsModifiers[0].ifHas : guerrier inconnu dans cette bande : « dragon »'),
        ]),
      );
    });

    test('chef manquant ou en double', () async {
      source.editJson('warbands/skaven_eshin.json', (j) {
        ((j['heroes']! as List).first as Map)['isLeader'] = false;
      });
      expect(await loadErrors(source), [
        'warbands/skaven_eshin.json, heroes : il faut exactement un type de Héros chef (isLeader), trouvé : 0',
      ]);
    });

    test('identifiant de guerrier en double et min > max', () async {
      source.editJson('warbands/skaven_eshin.json', (j) {
        final heroes = (j['heroes']! as List).cast<Map<String, Object?>>();
        heroes[1]['id'] = 'assassin_adept';
        heroes[3]['min'] = 3;
        j['minWarriors'] = 30;
      });
      final errors = await loadErrors(source);
      expect(
        errors,
        unorderedEquals([
          contains('identifiant en double : « assassin_adept »'),
          contains('heroes[3] : min (3) supérieur à max (2)'),
          contains('minWarriors : effectif minimum (30) supérieur au maximum (20)'),
        ]),
      );
    });

    test('index incohérent avec le fichier de bande', () async {
      source.editJson('index.json', (j) => ((j['warbands']! as List).first as Map)['grade'] = '1a');
      expect(await loadErrors(source), [
        'index.json, warbands[0].grade : « grade » vaut « 1a » ici mais « core » dans warbands/mercenaires_reikland.json',
      ]);
    });

    test('table de progression avec un trou et un chevauchement', () async {
      source.editJson('common/progression.json', (j) {
        final rows = (j['heroAdvanceTable']! as List).cast<Map<String, Object?>>();
        rows.first['max'] = 6; // 2-6 chevauche la ligne 6
        rows.last['min'] = 11; // 10 n'est plus couvert
      });
      final errors = await loadErrors(source);
      expect(
        errors,
        unorderedEquals([
          contains('heroAdvanceTable[1] : le résultat 6 est couvert deux fois'),
          contains('heroAdvanceTable : résultat(s) non couvert(s) : 10'),
        ]),
      );
    });

    test('seuils non croissants, tranche d\'outsider discontinue', () async {
      source.editJson('common/progression.json', (j) {
        j['henchmenThresholds'] = [2, 9, 5, 14];
        ((j['underdogBonus']! as List)[1] as Map)['min'] = 60;
      });
      final errors = await loadErrors(source);
      expect(errors, contains(contains('henchmenThresholds[2] : les seuils doivent être strictement croissants')));
      expect(
        errors,
        contains(contains('underdogBonus[1].min : les tranches doivent se suivre sans trou (min attendu : 51)')),
      );
    });

    test('table de sorts incomplète', () async {
      source.editJson('common/spells.json', (j) {
        final spells = ((j['lists']! as Map)['horned_rat'] as Map)['spells'] as List;
        (spells.last as Map)['d6'] = 1;
        (spells.last as Map)['id'] = 'autre';
      });
      expect(await loadErrors(source), [
        contains('lists.horned_rat.spells : la table D6 doit couvrir 1 à 6 une seule fois (reçu : 1, 1, 2, 3, 4, 5)'),
      ]);
    });

    test('prix absent sans multiplicateur', () async {
      source.editJson('warbands/chasseurs_de_tresors_nains.json', (j) {
        for (final list in (j['equipmentLists']! as Map).values) {
          for (final item in ((list as Map)['items']! as List).cast<Map<String, Object?>>()) {
            item.remove('costMultiplier');
          }
        }
      });
      expect(await loadErrors(source), [contains('prix absent : renseigner « cost » ou « costMultiplier »')]);
    });

    test('caractéristique manquante dans un profil non composite', () async {
      source.editJson('warbands/skaven_eshin.json', (j) {
        (((j['heroes']! as List).first as Map)['profile'] as Map).remove('Ld');
      });
      expect(await loadErrors(source), [
        'warbands/skaven_eshin.json, heroes[0].profile : caractéristique manquante : « Ld »',
      ]);
    });

    test('contrainte incomplète', () async {
      source.editJson('warbands/kislevites.json', (j) {
        for (final h in (j['henchmen']! as List).cast<Map<String, Object?>>()) {
          for (final c in (h['constraints'] as List? ?? const []).cast<Map<String, Object?>>()) {
            c.remove('unit');
          }
        }
      });
      expect(await loadErrors(source), [contains('la contrainte « requires » exige le champ « unit »')]);
    });
  });

  group('tables d\'après-partie (V2-2)', () {
    test('blessures, exploration, vente et commerce chargés', () async {
      final catalog = await RulesLoader(source).load();
      final heroes = catalog.injuries.heroes;
      expect(heroes.first.from, 11);
      expect(heroes.last.to, 66);
      expect(catalog.injuries.henchmen.deadMax, 2);
      final leg = heroes.firstWhere((r) => r.id == 'blessure_a_la_jambe');
      expect(leg.effects.single.type, EffectType.stat);
      expect(leg.effects.single.value, '-1');
      expect(catalog.exploration.locations, hasLength(30));
      expect(catalog.exploration.shards.last.max, isNull);
      final sale = catalog.exploration.wyrdstoneSale;
      expect(sale.rows.first.gold, [45, 40, 35, 30, 30, 25]);
      expect(sale.rows.last.orMore, isTrue);
      expect(catalog.trading.selling.fraction.denominator, 2);
      expect(catalog.progression.leaderSuccession.exceptions.map((e) => e.warband), contains('morts_vivants'));
    });

    test('table D66 avec un trou et un chevauchement', () async {
      source.editJson('common/injuries.json', (j) {
        final heroes = (j['heroes']! as List).cast<Map<String, Object?>>();
        heroes[0]['to'] = 14; // 15 sans ligne
        heroes[1]['to'] = 23; // 22-23 sur deux lignes
      });
      final errors = await loadErrors(source);
      expect(errors, contains('common/injuries.json, heroes : résultats du D66 sans ligne : 15'));
      expect(errors, contains('common/injuries.json, heroes : résultats du D66 sur plusieurs lignes : 22, 23'));
    });

    test('objet, bande et relance inconnus', () async {
      source.editJson('common/exploration.json', (j) {
        final loc = (j['locations']! as List).cast<Map<String, Object?>>();
        final withItem = loc.expand((l) => (l['effects']! as List).cast<Map<String, Object?>>());
        withItem.firstWhere((e) => e['item'] != null)['item'] = 'laser';
      });
      source.editJson('common/injuries.json', (j) {
        final heroes = (j['heroes']! as List).cast<Map<String, Object?>>();
        final multiple = heroes.firstWhere((h) => h['id'] == 'blessures_multiples');
        ((multiple['effects']! as List).first as Map)['reroll'] = ['inconnu'];
      });
      source.editJson('common/progression.json', (j) {
        (((j['leaderSuccession']! as Map)['exceptions']! as List).first as Map)['warband'] = 'elfes';
      });
      final errors = await loadErrors(source);
      expect(errors, contains(contains('objet inconnu dans common/equipment.json : « laser »')));
      expect(errors, contains(contains('résultat inconnu : « inconnu »')));
      expect(errors, contains(contains('bande inconnue : « elfes »')));
    });

    test('glossaire des règles d\'équipement : libellé sans objet signalé', () async {
      source.editJson('common/equipment.json', (j) {
        ((j['specialRules']! as List).first as Map)['match'] = ['Règle fantôme'];
      });
      final errors = await loadErrors(source);
      expect(errors, contains(contains('aucune règle d\'objet ne commence par « Règle fantôme »')));
    });

    test('succession du chef : types de Héros connus et exceptions cohérentes', () async {
      source.editJson('common/progression.json', (j) {
        final ex = ((j['leaderSuccession']! as Map)['exceptions']! as List).cast<Map<String, Object?>>();
        ex.firstWhere((e) => e['warband'] == 'nordiques')['neverLeader'] = ['loup'];
        ex.firstWhere((e) => e['warband'] == 'morts_vivants')['newLeader'] = {'type': 'necromancer', 'afterGames': 1};
        ex.firstWhere((e) => e['warband'] == 'orques_noirs')['collapsesWithoutSuccessor'] = true;
        ex.firstWhere((e) => e['warband'] == 'orques_noirs')['learnMagic'] = true;
        ex.firstWhere((e) => e['warband'] == 'hommes_lezards')
          ..remove('newLeader')
          ..['noSuccessor'] = true;
      });
      final errors = await loadErrors(source);
      expect(errors, contains(contains('Héros inconnu dans « nordiques » : « loup »')));
      expect(errors, contains(contains('« necromancer » n\'est pas le chef de « morts_vivants »')));
      expect(errors, contains(contains('learnMagic : le chef de « orques_noirs » n\'a pas de liste de sorts')));
      expect(errors, contains(contains('noSuccessor demande un newLeader')));
    });

    test('vente de malepierre : une valeur par tranche d\'effectif', () async {
      source.editJson('common/exploration.json', (j) {
        final rows = ((j['wyrdstoneSale']! as Map)['rows']! as List).cast<Map<String, Object?>>();
        (rows[2]['gold']! as List).removeLast();
        ((j['shards']! as List).first as Map)['min'] = 2;
      });
      final errors = await loadErrors(source);
      expect(errors, contains(contains('wyrdstoneSale.rows[2].gold : 6 valeurs attendues')));
      expect(errors, contains(contains('shards[0].min : tranche attendue à partir de 1, reçu 2')));
    });
  });
}
