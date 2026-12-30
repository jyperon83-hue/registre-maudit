// Trésor et achats entre les parties (lot V2-3, SPEC §6.3) : journal d'or,
// vente à moitié prix, réserve, objets rares, recrues d'un groupe.
// Sources : Livre de règles, « Trading » et « New recruits and existing
// Henchmen groups » (common/trading.json).

import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/rules/rules_loader.dart';
import 'package:mordheim_app/domain/engine/creation_actions.dart';
import 'package:mordheim_app/domain/engine/creation_engine.dart';
import 'package:mordheim_app/domain/engine/rule_violation.dart';
import 'package:mordheim_app/domain/models/warband/advance.dart';
import 'package:mordheim_app/domain/models/warband/warband_state.dart';

import '../support/rules_sources.dart';

late CreationEngine engine;
final day = DateTime(2026, 12, 29);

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

AddEquipment buy(String id, String item, {RarityRoll? rarity, int? price}) => AddEquipment(
  warriorId: id,
  item: OwnedItem(item: item),
  rarity: rarity,
  price: price,
);

void main() {
  setUpAll(() async => engine = CreationEngine(await RulesLoader(MemoryRulesSource.real()).load()));

  /// Bande Skaven (500 co) : Adepte (60) avec une épée (10), 3 Vermines (20)
  /// avec une lance (10) : 60 + 10 + 3 × 30 = 160 co dépensées.
  WarbandState band() => ok(const WarbandState(typeId: 'skaven_eshin', name: 'Test', startingGold: 500), [
    const RecruitHero(id: 'chef', typeId: 'assassin_adept'),
    const RecruitHenchmen(id: 'v', typeId: 'verminkin', size: 3),
    buy('chef', 'sword'),
    buy('v', 'spear'),
  ]);

  WarbandState started() => ok(band(), [const StartWarband()]);

  group('début de campagne', () {
    test('le trésor restant ouvre le journal d\'or', () {
      final s = started();
      expect(s.started, isTrue);
      expect(s.gold.single.kind, GoldKind.start);
      expect(s.gold.single.amount, 340);
      expect(s.gold.single.gameId, 'g1');
      expect(engine.treasury(s), 340);
      expect(refused(s, const StartWarband()), [ViolationCode.warbandStarted]);
    });

    test('avant le début, les achats se remboursent en entier', () {
      final s = ok(band(), [const RemoveEquipment(warriorId: 'chef', index: 0)]);
      expect(engine.treasury(s), 350);
      expect(s.gold, isEmpty);
    });
  });

  group('journal d\'or', () {
    test('un revenu s\'ajoute au trésor, un ajustement négatif s\'en retire', () {
      var s = ok(started(), [const AddGold(kind: GoldKind.income, amount: 45, label: 'Malepierre')]);
      expect(engine.treasury(s), 385);
      s = ok(s, [const AddGold(kind: GoldKind.adjustment, amount: -85)]);
      expect(engine.treasury(s), 300);
      expect(refused(s, const AddGold(kind: GoldKind.adjustment, amount: -301)), [ViolationCode.negativeTreasury]);
      expect(refused(s, const AddGold(kind: GoldKind.income, amount: 0)), [ViolationCode.invalidGold]);
      expect(refused(s, const AddGold(kind: GoldKind.sale, amount: 5)), [ViolationCode.invalidGold]);
    });

    test('un revenu saisi avant le début reste compté une seule fois', () {
      final s = ok(band(), [const AddGold(kind: GoldKind.income, amount: 20), const StartWarband()]);
      expect(engine.treasury(s), 360);
    });

    test('achat d\'un objet commun : prix de la liste, pour chaque membre actif', () {
      var s = ok(started(), [buy('chef', 'light_armour')]);
      expect(engine.treasury(s), 320);
      expect(s.gold.last.kind, GoldKind.purchase);
      expect(s.gold.last.amount, -20);
      // Une Vermine morte : le groupe n'achète que pour les 2 restantes.
      s = s.copyWith(
        henchmen: [
          s.henchmen.single.copyWith(
            advances: [Advance.retirement(date: day, reason: RetirementReason.dead)],
          ),
        ],
      );
      s = ok(s, [buy('v', 'helmet')]);
      expect(s.gold.last.amount, -20);
      expect(engine.treasury(s), 300);
    });
  });

  group('vente à moitié prix et réserve', () {
    test('un objet retiré est vendu à moitié prix', () {
      final s = ok(started(), [const RemoveEquipment(warriorId: 'chef', index: 0)]);
      expect(s.gold.last.kind, GoldKind.sale);
      expect(s.gold.last.amount, 5);
      expect(engine.treasury(s), 345);
    });

    test('un groupe vend l\'objet de chaque membre actif', () {
      final s = ok(started(), [const RemoveEquipment(warriorId: 'v', index: 0)]);
      expect(s.gold.last.amount, 15);
    });

    test('mise en réserve puis revente : moitié du prix de base, sans or au dépôt', () {
      var s = ok(started(), [const RemoveEquipment(warriorId: 'v', index: 0, toStash: true)]);
      expect(s.stash, hasLength(3));
      expect(s.stash.first.baseCost, 10);
      expect(engine.treasury(s), 340);
      s = ok(s, [const SellFromStash(0)]);
      expect(s.stash, hasLength(2));
      expect(engine.treasury(s), 345);
    });

    test('équiper depuis la réserve : un exemplaire par figurine active', () {
      var s = ok(started(), [const RemoveEquipment(warriorId: 'v', index: 0, toStash: true)]);
      s = ok(s, [const EquipFromStash(warriorId: 'chef', index: 0)]);
      expect(s.warrior('chef')!.equipment.map((e) => e.item), ['sword', 'spear']);
      expect(s.stash, hasLength(2));
      expect(engine.treasury(s), 340);
      // Le groupe de 3 en demande 3, il en reste 2.
      expect(refused(s, const EquipFromStash(warriorId: 'v', index: 0)), [ViolationCode.notEnoughStashItems]);
    });

    test('la réserve ne s\'utilise qu\'une fois la bande commencée', () {
      expect(refused(band(), const BuyToStash(item: OwnedItem(item: 'sword'))), [ViolationCode.warbandNotStarted]);
      expect(refused(band(), const SellFromStash(0)), [ViolationCode.warbandNotStarted]);
    });
  });

  group('objets rares (2D6 ≥ N)', () {
    test('jet manquant ou insuffisant : refusé ; suffisant : acheté', () {
      final s = started();
      // Griffes de combat : Rare 7.
      expect(refused(s, buy('chef', 'fighting_claws')), [ViolationCode.rarityRollMissing]);
      expect(refused(s, buy('chef', 'fighting_claws', rarity: const RarityRoll(roll: 6))), [
        ViolationCode.rarityRollTooLow,
      ]);
      final next = ok(s, [buy('chef', 'fighting_claws', rarity: const RarityRoll(roll: 7))]);
      expect(next.gold.last.amount, -35);
    });

    test('prix variable saisi par le joueur', () {
      final s = ok(started(), [buy('chef', 'fighting_claws', rarity: const RarityRoll(roll: 9), price: 48)]);
      expect(s.gold.last.amount, -48);
    });

    test('Connaissance de la rue : +2 au jet du Héros qui cherche', () {
      var s = started();
      s = s.copyWith(
        heroes: [
          s.heroes.single.copyWith(
            advances: [Advance.skill(date: day, skillId: 'streetwise', listId: 'speed')],
          ),
        ],
      );
      expect(engine.rarityTotal(s, 5, 'chef'), 7);
      ok(s, [buy('chef', 'fighting_claws', rarity: const RarityRoll(roll: 5, heroId: 'chef'))]);
      expect(refused(s, buy('chef', 'fighting_claws', rarity: const RarityRoll(roll: 5))), [
        ViolationCode.rarityRollTooLow,
      ]);
    });

    test('exception de la bande : sans jet', () {
      ok(started(), [buy('chef', 'fighting_claws', rarity: const RarityRoll.exempt())]);
    });

    test('avant le début de la campagne, aucun jet n\'est demandé', () {
      ok(band(), [buy('chef', 'fighting_claws')]);
    });

    test('comptoir : achat pour la réserve, prix du catalogue ou saisi', () {
      var s = ok(started(), [
        const BuyToStash(item: OwnedItem(item: 'sword'), count: 2),
        const BuyToStash(
          item: OwnedItem(item: 'warplock_pistol'),
          rarity: RarityRoll(roll: 11),
          price: 60,
        ),
      ]);
      expect(s.stash.map((i) => i.baseCost), [10, 10, 35]);
      expect(engine.treasury(s), 340 - 20 - 60);
      // Revente d'un objet à prix variable : moitié du prix de base seulement.
      s = ok(s, [const SellFromStash(2)]);
      expect(s.gold.last.amount, 17);
      expect(
        refused(
          s,
          const BuyToStash(
            item: OwnedItem(item: 'gromril_weapon'),
            rarity: RarityRoll(roll: 12),
          ),
        ),
        [ViolationCode.priceRequired],
      );
    });
  });

  group('recrutement entre les parties', () {
    test('un Héros recruté se paie dans le journal', () {
      final s = ok(started(), [const RecruitHero(id: 'n', typeId: 'night_runner')]);
      expect(s.gold.last.kind, GoldKind.recruitment);
      expect(s.gold.last.amount, -20);
    });

    test('recrues d\'un groupe sans XP : prix du groupe équipé', () {
      final s = ok(started(), [const SetGroupSize(warriorId: 'v', size: 4)]);
      expect(s.gold.last.amount, -30);
    });

    test('recrues d\'un groupe avec XP : 2D6 ≥ XP apportée, +2 co par XP', () {
      var s = started();
      s = s.copyWith(
        henchmen: [
          s.henchmen.single.copyWith(advances: [Advance.experience(date: day, xp: 3)]),
        ],
      );
      expect(refused(s, const SetGroupSize(warriorId: 'v', size: 5)), [ViolationCode.recruitRollMissing]);
      expect(refused(s, const SetGroupSize(warriorId: 'v', size: 5, recruitRoll: 5)), [
        ViolationCode.recruitRollTooLow,
      ]);
      s = ok(s, [const SetGroupSize(warriorId: 'v', size: 5, recruitRoll: 6)]);
      expect(s.gold.last.amount, -2 * (30 + 6));
    });

    test('renvoyer contre remboursement n\'est plus possible', () {
      final s = started();
      expect(refused(s, const RemoveWarrior('chef')), [ViolationCode.warbandStarted]);
      expect(refused(s, const SetGroupSize(warriorId: 'v', size: 2)), [ViolationCode.warbandStarted]);
    });
  });

  group('comptoir', () {
    WarbandState band(String type) =>
        (engine.createWarband(typeId: type, name: 'T', startingGold: 500) as Accepted).state;
    Set<String> ids(WarbandState s) => {for (final i in engine.tradingPostItems(s)) i.id};

    test('objet réservé proposé à sa seule bande (V2-5)', () {
      // Lame-étoile : « Amazons (Lustria) only ».
      expect(ids(band('amazones_lustrie')), containsAll(['starblade', 'sword']));
      expect(ids(band('skaven_eshin')), contains('sword'));
      expect(ids(band('skaven_eshin')), isNot(contains('starblade')));
      expect(ids(band('amazones_mordheim')), isNot(contains('starblade')));
    });
  });

  // Retours de test (30/12/2026) : artefact ou objet de quête saisi par le
  // joueur, gratuit, sans rareté ni liste d'équipement.
  group('objets libres', () {
    const custom = OwnedItem(item: OwnedItem.customId, name: 'Couronne de Némésis', note: 'Objet de quête');

    test('donné à un guerrier : gratuit, hors liste et hors limites, même à la création', () {
      final b = band();
      final s = ok(b, [const AddCustomItem(warriorId: 'chef', name: ' Couronne de Némésis ', note: 'Objet de quête')]);
      expect(s.warrior('chef')!.equipment.last, custom);
      expect(engine.totalCost(s), engine.totalCost(b));
      expect(engine.validate(s), engine.validate(b));
      expect(refused(b, const AddCustomItem(warriorId: 'chef', name: '  ')), [ViolationCode.invalidCustomItem]);
    });

    test('réserve : seulement bande commencée ; retiré sans or, jamais vendu', () {
      expect(refused(band(), const AddCustomItem(name: 'Carte')), [ViolationCode.warbandNotStarted]);
      final s = ok(started(), [const AddCustomItem(name: 'Carte')]);
      expect(s.stash.single.item.name, 'Carte');
      expect(refused(s, const SellFromStash(0)), [ViolationCode.invalidCustomItem]);
      final gone = ok(s, [const DiscardFromStash(0)]);
      expect(gone.stash, isEmpty);
      expect(gone.gold, s.gold);
      expect(refused(ok(started(), [const BuyToStash(item: OwnedItem(item: 'dagger'))]), const DiscardFromStash(0)), [
        ViolationCode.invalidCustomItem,
      ]);
    });

    test('donné depuis la réserve à un groupe : un seul exemplaire ; retiré de l\'équipement sans or', () {
      final s = ok(started(), [
        const AddCustomItem(name: 'Couronne de Némésis', note: 'Objet de quête'),
        const EquipFromStash(warriorId: 'v', index: 0),
      ]);
      expect(s.stash, isEmpty);
      expect(s.warrior('v')!.equipment.last, custom);
      final index = s.warrior('v')!.equipment.length - 1;
      final removed = ok(s, [RemoveEquipment(warriorId: 'v', index: index)]);
      expect(removed.gold, s.gold, reason: 'pas de vente');
      final kept = ok(s, [RemoveEquipment(warriorId: 'v', index: index, toStash: true)]);
      expect(kept.stash.single.item, custom);
    });
  });
}
