// Après la partie (lot V2-4, SPEC §6.3) : blessures graves, hommes de main
// hors de combat, exploration, vente de la malepierre, succession du chef.
// Sources : Livre de règles (mordheimer.pages.dev, Campaigns), tables de
// common/injuries.json et common/exploration.json.

import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/rules/rules_loader.dart';
import 'package:mordheim_app/domain/engine/creation_actions.dart';
import 'package:mordheim_app/domain/engine/creation_engine.dart';
import 'package:mordheim_app/domain/engine/post_battle_engine.dart';
import 'package:mordheim_app/domain/engine/progression_actions.dart';
import 'package:mordheim_app/domain/engine/rule_violation.dart';
import 'package:mordheim_app/domain/models/rules/post_battle_rules.dart';
import 'package:mordheim_app/domain/models/rules/stat.dart';
import 'package:mordheim_app/domain/models/warband/advance.dart';
import 'package:mordheim_app/domain/models/warband/warband_state.dart';

import '../support/rules_sources.dart';

late PostBattleEngine engine;
CreationEngine get creation => engine.creation;
final day = DateTime(2026, 12, 29);

WarbandState accepted(EngineResult r) {
  if (r is Rejected) fail('Refusé : ${r.violations}');
  return (r as Accepted).state;
}

List<ViolationCode> codes(EngineResult r) {
  if (r is Accepted) fail('Accepté à tort');
  return (r as Rejected).violations.map((v) => v.code).toList();
}

void main() {
  setUpAll(() async => engine = PostBattleEngine(await RulesLoader(MemoryRulesSource.real()).load()));

  /// Skaven commencés : Adepte (chef, épée), Coureur nocturne, 3 Vermineux.
  WarbandState band() {
    var s = const WarbandState(typeId: 'skaven_eshin', name: 'Test', startingGold: 500);
    for (final a in [
      const RecruitHero(id: 'chef', typeId: 'assassin_adept'),
      const RecruitHero(id: 'n', typeId: 'night_runner'),
      const RecruitHenchmen(id: 'v', typeId: 'verminkin', size: 3),
      const AddEquipment(
        warriorId: 'chef',
        item: OwnedItem(item: 'sword'),
      ),
      const StartWarband(),
    ]) {
      s = accepted(creation.apply(s, a, date: day));
    }
    return s;
  }

  /// Effets finaux d'une ligne de la table des Héros, sans jet secondaire.
  List<ResolvedEffect> leaf(int d66, {int? amount}) {
    final r = engine.lookup(engine.rules.injuries.heroes, d66)!;
    return [for (final e in r.effects) ResolvedEffect(e, amount: amount, source: r.name, text: r.text ?? '')];
  }

  WarbandState injure(WarbandState s, String id, int d66, {int? amount}) => accepted(
    engine.applyHeroInjury(
      s,
      id,
      leaf(d66, amount: amount),
      date: day,
      gameId: 'g',
    ),
  );

  // Retours de test (30/12/2026) : « 11-15 » couvre 11, 12, 13, 14 et 15.
  // Chaque valeur possible de chaque table (sous-tables comprises) donne la
  // ligne dont l'intervalle la contient, et une seule.
  group('intervalles des tables', () {
    List<int> faces(String roll) => roll == 'D66'
        ? [
            for (var t = 1; t <= 6; t++)
              for (var u = 1; u <= 6; u++) t * 10 + u,
          ]
        : [for (var v = engine.rollRange(roll).min; v <= engine.rollRange(roll).max; v++) v];

    late void Function(List<TableEffect>, String) walk;

    void check(String roll, List<TableResult> table, String where) {
      for (final v in faces(roll)) {
        final covering = table.where((r) => v >= r.from && v <= r.to).toList();
        expect(covering, hasLength(1), reason: '$where : $roll = $v');
        expect(engine.lookup(table, v), covering.single, reason: '$where : $roll = $v');
      }
      for (final r in table) {
        walk(r.effects, '$where > ${r.name}');
      }
    }

    walk = (effects, where) {
      for (final e in effects) {
        if (e.type == EffectType.roll) check(e.roll!, e.results, where);
        for (final o in e.options) {
          walk(o.effects, '$where > ${o.name}');
        }
      }
    };

    test('blessures graves : 11 à 15 donnent toutes « Mort »', () {
      for (final v in [11, 12, 13, 14, 15]) {
        expect(engine.lookup(engine.rules.injuries.heroes, v)!.id, 'mort', reason: '$v');
      }
      expect(engine.lookup(engine.rules.injuries.heroes, 16)!.id, 'blessures_multiples');
    });

    test('toutes les valeurs de toutes les tables et sous-tables', () {
      check('D66', engine.rules.injuries.heroes, 'Blessures graves');
      for (final l in engine.rules.exploration.locations) {
        walk(l.effects, l.name);
      }
    });
  });

  group('dés', () {
    test('valeur d\'une expression : fixe, D6x10, 2D6, D3, D66', () {
      expect(engine.valueOf('50', null), 50);
      expect(engine.valueOf('D6x10', 4), 40);
      expect(engine.valueOf('2D6', 12), 12);
      expect(engine.valueOf('2D6', 13), isNull);
      expect(engine.valueOf('D3', 4), isNull);
      expect(engine.valueOf('D66', 37), isNull);
      expect(engine.valueOf('D66', 36), 36);
      expect(engine.rollRange('4D6'), (min: 4, max: 24));
    });
  });

  group('blessures graves des Héros (table D66)', () {
    test('chaque résultat de 11 à 66 a sa ligne et son effet attendu', () {
      final expected = <int, EffectType?>{};
      void range(int from, int to, EffectType? t) {
        for (var r = from; r <= to; r++) {
          if (r % 10 >= 1 && r % 10 <= 6) expected[r] = t;
        }
      }

      range(11, 15, EffectType.dead);
      range(16, 21, EffectType.multiple);
      range(22, 22, EffectType.stat);
      range(23, 25, EffectType.roll);
      range(26, 26, EffectType.stat);
      range(31, 31, EffectType.stat);
      range(32, 32, EffectType.note);
      range(33, 34, EffectType.stat);
      range(35, 35, EffectType.missGames);
      range(36, 36, EffectType.loseEquipment);
      range(41, 55, null);
      range(56, 56, EffectType.roll);
      range(61, 61, EffectType.captured);
      range(62, 64, EffectType.note);
      range(65, 65, EffectType.choice);
      range(66, 66, EffectType.xp);
      expect(expected, hasLength(36));
      expected.forEach((roll, type) {
        final r = engine.lookup(engine.rules.injuries.heroes, roll)!;
        expect(r.effects.firstOrNull?.type, type, reason: 'D66 = $roll (${r.name})');
      });
    });

    test('mort : retiré de la bande, la validation le signale', () {
      final s = injure(band(), 'n', 13);
      expect(s.warrior('n')!.isRetired, isTrue);
      expect(s.warrior('n')!.advances.whereType<Injury>().single.name, 'Mort');
    });

    test('perte de caractéristique : profil courant diminué', () {
      final cases = {22: Stat.m, 26: Stat.t, 31: Stat.bs, 33: Stat.i, 34: Stat.ws};
      cases.forEach((roll, stat) {
        final before = band();
        final s = injure(before, 'chef', roll);
        final w = s.warrior('chef')!;
        expect(
          engine.progression.currentStat(s, w, stat),
          engine.progression.currentStat(before, before.warrior('chef')!, stat)! - 1,
          reason: 'D66 = $roll',
        );
      });
    });

    // Retours de test (point 8) : plusieurs blessures se cumulent, dans une même
    // partie (blessures multiples) comme d'une partie à l'autre.
    test('blessures cumulées : multiples dans une partie, puis à la partie suivante', () {
      final before = band();
      int? stat(WarbandState s, Stat st) => engine.progression.currentStat(s, s.warrior('chef')!, st);
      // Partie 1 : blessures multiples (D6 = 2) → jambe (22) et poitrine (26).
      var s = accepted(engine.applyHeroInjury(before, 'chef', [...leaf(22), ...leaf(26)], date: day, gameId: 'g1'));
      // Partie 2 : nouvelle blessure à la jambe.
      s = accepted(engine.applyHeroInjury(s, 'chef', leaf(22), date: day, gameId: 'g2'));
      final injuries = s.warrior('chef')!.advances.whereType<Injury>().toList();
      expect(injuries, hasLength(3));
      expect(injuries.map((i) => i.gameId), ['g1', 'g1', 'g2']);
      expect(stat(s, Stat.m), stat(before, Stat.m)! - 2);
      expect(stat(s, Stat.t), stat(before, Stat.t)! - 1);
      expect(s.warrior('chef')!.isRetired, isFalse);
    });

    test('blessure profonde : D3 parties manquées, notées', () {
      final s = injure(band(), 'chef', 35, amount: 2);
      expect(s.warrior('chef')!.advances.whereType<Injury>().single.text, contains('Manque 2 partie(s).'));
    });

    test('détroussé : équipement perdu, sans or rendu', () {
      final before = band();
      final s = injure(before, 'chef', 36);
      expect(s.warrior('chef')!.equipment, isEmpty);
      expect(creation.treasury(s), creation.treasury(before));
    });

    test('rétablissement complet : rien ; survit contre toute attente : +1 XP', () {
      expect(injure(band(), 'chef', 44).warrior('chef')!.advances, isEmpty);
      final s = injure(band(), 'chef', 66);
      expect(s.warrior('chef')!.totalXp, band().warrior('chef')!.totalXp + 1);
    });

    test('capture, cicatrices : notées au journal', () {
      expect(injure(band(), 'chef', 61).warrior('chef')!.advances.whereType<Injury>().single.name, 'Capturé');
      expect(injure(band(), 'chef', 64).warrior('chef')!.advances.whereType<Injury>(), hasLength(1));
    });

    test('vendu aux arènes, gagné : 50 co au trésor et +2 XP', () {
      final arena = engine.lookup(engine.rules.injuries.heroes, 65)!;
      final win = arena.effects.single.options.first;
      final before = band();
      final s = accepted(
        engine.applyHeroInjury(before, 'chef', [
          for (final e in win.effects) ResolvedEffect(e, source: win.name),
        ], date: day),
      );
      expect(creation.treasury(s), creation.treasury(before) + 50);
      expect(s.warrior('chef')!.totalXp, before.warrior('chef')!.totalXp + 2);
    });

    test('jet secondaire non résolu, homme de main, bande non commencée : refusés', () {
      expect(codes(engine.applyHeroInjury(band(), 'chef', leaf(23), date: day)), [ViolationCode.unresolvedEffect]);
      expect(codes(engine.applyHeroInjury(band(), 'v', leaf(22), date: day)), [ViolationCode.notAHero]);
      final fresh = accepted(
        creation.apply(
          const WarbandState(typeId: 'skaven_eshin', name: 'T', startingGold: 500),
          const RecruitHero(id: 'chef', typeId: 'assassin_adept'),
        ),
      );
      expect(codes(engine.applyHeroInjury(fresh, 'chef', leaf(22), date: day)), [ViolationCode.warbandNotStarted]);
    });
  });

  // Livre de règles, « Exploration » : un D6 par Héros qui n'a pas été mis
  // hors de combat, même s'il s'en sort sans séquelle.
  group('Héros encore debout', () {
    WarbandState hurt(int d66) => accepted(
      engine.applyHeroInjury(
        band(),
        'n',
        leaf(d66),
        result: engine.lookup(engine.rules.injuries.heroes, d66),
        date: day,
        gameId: 'g',
      ),
    );

    test('un Héros hors de combat ne compte pas, pour cette partie seulement', () {
      expect(engine.standingHeroes(band(), 'g'), 2);
      // Blessure, rétablissement complet, survie avec XP, mort.
      for (final d66 in [22, 41, 66, 11]) {
        expect(engine.standingHeroes(hurt(d66), 'g'), 1, reason: '$d66');
      }
      expect(engine.standingHeroes(hurt(41), 'g2'), 2);
    });

    test('un résultat sans séquelle est noté une fois, sans effet', () {
      final s = hurt(41);
      expect(s.warrior('n')!.advances.whereType<Injury>().single.name, 'Rétablissement complet');
      expect(s.warrior('n')!.injuryModifiers.values.every((v) => v == 0), isTrue);
      expect(creation.rating(s), creation.rating(band()));
      expect(hurt(22).warrior('n')!.advances.whereType<Injury>(), hasLength(1));
    });
  });

  group('hommes de main hors de combat (D6)', () {
    test('1-2 : retiré définitivement ; 3-6 : joue la partie suivante', () {
      final s = accepted(engine.applyHenchmanInjuries(band(), 'v', [1, 2, 3], date: day));
      expect(s.warrior('v')!.activeSize, 1);
      expect(s.warrior('v')!.advances.whereType<Retirement>().single.count, 2);
      final safe = accepted(engine.applyHenchmanInjuries(band(), 'v', [3, 6], date: day));
      expect(safe.warrior('v')!.advances, isEmpty);
      expect(codes(engine.applyHenchmanInjuries(band(), 'v', [1, 1, 1, 1], date: day)), [ViolationCode.tooManyRolls]);
      expect(codes(engine.applyHenchmanInjuries(band(), 'v', [7], date: day)), [ViolationCode.invalidRoll]);
    });
  });

  group('exploration et malepierre', () {
    test('dés d\'exploration : un par Héros debout, +1 au vainqueur, 6 au plus', () {
      expect(engine.explorationDice(standingHeroes: 2, winner: true), 3);
      expect(engine.explorationDice(standingHeroes: 6, winner: true), 6);
    });

    test('fragments selon le total ; lieux selon les multiples', () {
      final r = engine.explore([3, 3, 5]).outcome!;
      expect(r.total, 11);
      expect(r.shards, 2);
      expect(r.locations.single.id, 'cadavre');
      final big = engine.explore([6, 6, 6, 6, 6, 6]).outcome!;
      expect(big.shards, 7);
      expect(big.locations.single.dice, hasLength(6));
      expect(engine.explore([1, 2, 4]).outcome!.locations, isEmpty);
      expect(engine.explore([0]).violations, isNotEmpty);
    });

    test('exploration appliquée : fragments gardés, or et objet du lieu', () {
      final forge = engine.rules.exploration.locations.firstWhere((l) => l.id == 'forge');
      final sword = forge.effects.single.results.first;
      final masures = engine.rules.exploration.locations.firstWhere((l) => l.id == 'masures_en_ruine');
      final before = band();
      final s = accepted(
        engine.applyExploration(
          before,
          shards: 2,
          effects: [
            ResolvedEffect(sword.effects.single, source: sword.name),
            ResolvedEffect(masures.effects.single, amount: 4, source: masures.name),
          ],
          date: day,
        ),
      );
      expect(s.wyrdstone, 2);
      expect(s.stash.single.item.item, 'sword');
      expect(creation.treasury(s), creation.treasury(before) + 4);
    });

    // Retours de test (30/12/2026) : une exploration par partie ; les objets
    // trouvés arrivent tous dans la réserve.
    test('une seule exploration par partie', () {
      final s = accepted(engine.applyExploration(band(), shards: 1, date: day, gameId: 'g1'));
      expect(engine.explored(s, 'g1'), isTrue);
      expect(s.gold.last.kind, GoldKind.exploration);
      expect(s.gold.last.amount, 0);
      expect(codes(engine.applyExploration(s, shards: 1, date: day, gameId: 'g1')), [ViolationCode.alreadyExplored]);
      expect(accepted(engine.applyExploration(s, shards: 2, date: day, gameId: 'g2')).wyrdstone, 3);
    });

    test('Forge naine (3 3 3 3 3 3) : la hache en gromril arrive en réserve, au prix du gromril', () {
      final forge = engine.rules.exploration.locations.firstWhere((l) => l.id == 'forge_naine');
      expect(engine.explore([3, 3, 3, 3, 3, 3]).outcome!.locations.single.id, 'forge_naine');
      final axe = engine.lookup(forge.effects.single.results, 3)!;
      final s = accepted(
        engine.applyExploration(
          band(),
          shards: 0,
          effects: [ResolvedEffect(axe.effects.single, source: axe.name)],
          date: day,
          gameId: 'g1',
        ),
      );
      expect(s.stash.single.item, const OwnedItem(item: 'gromril_weapon', baseItem: 'axe'));
      // Livre de règles : arme en gromril, 4 fois le prix de l'arme (hache 5 co).
      expect(s.stash.single.baseCost, 20);
      expect(engine.manualEffects(s, [ResolvedEffect(axe.effects.single, source: axe.name)]), isEmpty);
    });

    test('trouvaille hors catalogue : objet libre en réserve, à son nom', () {
      final cart = engine.rules.exploration.locations.firstWhere((l) => l.id == 'charrette_renversee');
      final ornate = engine.lookup(cart.effects.single.results, 5)!;
      final s = accepted(
        engine.applyExploration(
          band(),
          shards: 0,
          effects: [ResolvedEffect(ornate.effects.single, source: ornate.name, text: ornate.text ?? '')],
          date: day,
          gameId: 'g1',
        ),
      );
      final item = s.stash.single.item;
      expect(item.isCustom, isTrue);
      expect(item.name, 'Épée et dague ornées');
      expect(item.note, contains('double du prix'));
      expect(s.stash.single.baseCost, 0);
    });

    test('vente : prix selon fragments et effectif actif', () {
      // 5 figurines : tranche 4-6.
      var s = band().copyWith(wyrdstone: 3);
      expect(engine.wyrdstonePrice(s, 1), 40);
      expect(engine.wyrdstonePrice(s, 3), 70);
      expect(engine.wyrdstonePrice(s, 9), 140, reason: '8 ou plus');
      final before = creation.treasury(s);
      s = accepted(engine.sellWyrdstone(s, 2, date: day));
      expect(s.wyrdstone, 1);
      expect(creation.treasury(s), before + 55);
      expect(codes(engine.sellWyrdstone(s, 2, date: day)), [ViolationCode.notEnoughWyrdstone]);
    });
  });

  group('succession du chef', () {
    test('chef mort : successeur proposé, désigné et reconnu par la validation', () {
      final s = injure(band(), 'chef', 11);
      expect(creation.validate(s).map((v) => v.code), contains(ViolationCode.leaderRetired));
      expect(engine.successionCandidates(s).map((w) => w.id), ['n']);
      final next = accepted(engine.designateLeader(s, 'n'));
      expect(next.leaderId, 'n');
      expect(creation.currentLeader(next)!.id, 'n');
      expect(creation.validate(next).map((v) => v.code), isNot(contains(ViolationCode.leaderRetired)));
      expect(codes(engine.designateLeader(next, 'n')), [ViolationCode.leaderPresent]);
    });

    test('chef présent : pas de succession', () {
      expect(engine.successionCandidates(band()), isEmpty);
      expect(codes(engine.designateLeader(band(), 'n')), [ViolationCode.leaderPresent]);
    });

    /// Bande [typeId] commencée avec les Héros [heroes] (id → type).
    WarbandState started(String typeId, Map<String, String> heroes) {
      var s = WarbandState(typeId: typeId, name: 'Test', startingGold: 2000);
      for (final h in heroes.entries) {
        s = accepted(
          creation.apply(
            s,
            RecruitHero(id: h.key, typeId: h.value),
            date: day,
          ),
        );
      }
      return accepted(creation.apply(s, const StartWarband(), date: day));
    }

    /// Ajoute [xp] points d'expérience à [id].
    WarbandState xp(WarbandState s, String id, int xp) => s.copyWith(
      heroes: [
        for (final w in s.heroes)
          w.id == id
              ? w.copyWith(
                  advances: [
                    ...w.advances,
                    Advance.experience(date: day, xp: xp),
                  ],
                )
              : w,
      ],
    );

    // Livre de règles (Death of a leader) : meilleur Commandement, puis le
    // plus d'XP, puis un D6 saisi par le joueur.
    test('le Héros au meilleur Commandement est imposé', () {
      var s = started('skaven_eshin', {'chef': 'assassin_adept', 'n': 'night_runner', 'b': 'black_skaven'});
      s = injure(xp(s, 'n', 20), 'chef', 11);
      expect(engine.successionRanking(s).map((w) => w.id), ['b', 'n']);
      expect(engine.successionCandidates(s).map((w) => w.id), ['b']);
      expect(codes(engine.designateLeader(s, 'n')), [ViolationCode.wrongSuccessor]);
      expect(accepted(engine.designateLeader(s, 'b')).leaderId, 'b');
    });

    test('égalité de Commandement : le plus d\'XP ; égalité parfaite : départage au D6', () {
      var s = started('skaven_eshin', {'chef': 'assassin_adept', 'b1': 'black_skaven', 'b2': 'black_skaven'});
      final dead = injure(s, 'chef', 11);
      expect(engine.successionTie(dead), isTrue);
      expect(engine.successionCandidates(dead).map((w) => w.id), unorderedEquals(['b1', 'b2']));
      expect(accepted(engine.designateLeader(dead, 'b2')).leaderId, 'b2');
      s = injure(xp(s, 'b2', 3), 'chef', 11);
      expect(engine.successionTie(s), isFalse);
      expect(engine.successionCandidates(s).map((w) => w.id), ['b2']);
      expect(codes(engine.designateLeader(s, 'b1')), [ViolationCode.wrongSuccessor]);
    });

    test('Nordiques : le Wulfen ne devient jamais chef', () {
      var s = started('nordiques', {'jarl': 'jarl', 'w': 'wulfen', 'b': 'berserker'});
      s = injure(xp(s, 'w', 30), 'jarl', 11);
      expect(engine.successionRanking(s).map((w) => w.id), ['b']);
      expect(codes(engine.designateLeader(s, 'w')), [ViolationCode.wrongSuccessor]);
    });

    test('Morts-vivants : le Nécromancien, sinon la bande s\'effondre ; le Vampire racheté reprend la tête', () {
      var s = started('morts_vivants', {'v': 'vampire', 'n': 'necromancer', 'd': 'dreg'});
      s = injure(xp(s, 'd', 30), 'v', 11);
      expect(engine.successionCandidates(s).map((w) => w.id), ['n']);
      expect(codes(engine.designateLeader(s, 'd')), [ViolationCode.wrongSuccessor]);
      final led = accepted(engine.designateLeader(s, 'n'));

      // Le Vampire ne se rachète qu'après la partie suivante.
      const vampire = RecruitHero(id: 'v2', typeId: 'vampire');
      expect(codes(creation.apply(led, vampire, date: day, gameId: 'g')), [ViolationCode.newLeaderForbidden]);
      final back = accepted(creation.apply(led, vampire, date: day, gameId: 'g2'));
      expect(creation.currentLeader(back)!.id, 'v2', reason: 'le Nécromancien perd la capacité Chef');

      final collapsed = injure(s, 'n', 11);
      expect(engine.warbandCollapsed(collapsed), isTrue);
      expect(engine.successionRanking(collapsed), isEmpty);
      expect(codes(engine.designateLeader(collapsed, 'd')), [ViolationCode.wrongSuccessor]);
    });

    test('Hommes-lézards : intérim du meilleur Commandement, nouveau Prêtre skink après une partie', () {
      var s = started('hommes_lezards', {'p': 'skink_priest', 'g': 'skink_great_crest'});
      s = accepted(engine.designateLeader(injure(s, 'p', 11), 'g'));
      expect(creation.currentLeader(s)!.id, 'g');
      const priest = RecruitHero(id: 'p2', typeId: 'skink_priest');
      expect(codes(creation.apply(s, priest, date: day, gameId: 'g')), [ViolationCode.newLeaderForbidden]);
      expect(creation.currentLeader(accepted(creation.apply(s, priest, date: day, gameId: 'g2')))!.id, 'p2');
    });

    test('règle générale : pas de nouveau chef recruté une fois la bande commencée', () {
      final s = injure(started('skaven_eshin', {'chef': 'assassin_adept', 'b': 'black_skaven'}), 'chef', 11);
      expect(
        codes(
          creation.apply(
            s,
            const RecruitHero(id: 'c2', typeId: 'assassin_adept'),
            date: day,
            gameId: 'g2',
          ),
        ),
        [ViolationCode.newLeaderForbidden],
      );
    });

    test('Culte des Possédés : le successeur peut apprendre la magie à sa première progression', () {
      var s = started('culte_des_possedes', {'m': 'magister', 'u': 'mutant'});
      s = accepted(engine.designateLeader(injure(s, 'm', 11), 'u'));
      final u = s.warrior('u')!;
      final list = engine.progression.spellList(s, u)!;
      expect(list, engine.rules.spellLists['chaos_rituals']);
      final learned = accepted(
        engine.progression.apply(s, AddSpell(warriorId: 'u', spellId: list.spells.first.id, date: day)),
      );
      expect(engine.progression.spellList(learned, learned.warrior('u')!), engine.rules.spellLists['chaos_rituals']);

      // Une autre progression d'abord : la magie n'est plus proposée.
      final other = accepted(
        engine.progression.apply(s, AddStatGain(warriorId: 'u', stat: Stat.ws, value: 1, date: day)),
      );
      expect(engine.progression.spellList(other, other.warrior('u')!), isNull);
    });

    test('chef lanceur de sorts sans exception : le successeur ne lance pas de sorts', () {
      var s = started('amazones_mordheim', {
        'p': 'priestess',
        for (final h in engine.rules.warband('amazones_mordheim')!.heroes.where((h) => !h.isLeader).take(1)) 'h': h.id,
      });
      s = accepted(engine.designateLeader(injure(s, 'p', 11), 'h'));
      expect(engine.progression.spellList(s, s.warrior('h')!), isNull);
    });
  });
}
