// Après la partie (lot V2-4, SPEC §6.3) : blessures graves, hommes de main
// hors de combat, exploration, vente de la malepierre, succession du chef.
// Sources : Livre de règles (mordheimer.pages.dev, Campaigns), tables de
// common/injuries.json et common/exploration.json.

import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/rules/rules_loader.dart';
import 'package:mordheim_app/domain/engine/creation_actions.dart';
import 'package:mordheim_app/domain/engine/creation_engine.dart';
import 'package:mordheim_app/domain/engine/post_battle_engine.dart';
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
  });
}
