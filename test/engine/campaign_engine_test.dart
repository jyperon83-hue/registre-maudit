import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/domain/engine/campaign_engine.dart';
import 'package:mordheim_app/domain/engine/rule_violation.dart';
import 'package:mordheim_app/domain/models/campaign/campaign.dart';
import 'package:mordheim_app/domain/models/warband/warband_state.dart';

void main() {
  const engine = CampaignEngine();
  final day = DateTime(2026, 12, 4);
  final campaign = Campaign(id: 'c', name: 'Mordheim 1999', startDate: day);

  CampaignGame game(int n, List<String> warbands, {bool closed = true}) => CampaignGame(
    id: 'g$n',
    campaignId: 'c',
    number: n,
    date: day,
    warbandIds: warbands,
    closedAt: closed ? day : null,
  );

  WarbandSnapshot snap(String warband, int n, int rating) => WarbandSnapshot(
    warbandId: warband,
    campaignId: 'c',
    gameNumber: n,
    date: day,
    rating: rating,
    state: const WarbandState(typeId: 'skaven_eshin', name: 'B', startingGold: 500),
  );

  List<ViolationCode> codes(List<RuleViolation> v) => [for (final x in v) x.code];

  test('numérotation des parties à partir de 1', () {
    expect(engine.nextGameNumber(const []), 1);
    expect(
      engine.nextGameNumber([
        game(1, ['a']),
        game(2, ['a']),
      ]),
      3,
    );
  });

  test('nouvelle partie : contrôles (F15)', () {
    final ok = engine.checkNewGame(
      campaign: campaign,
      games: [
        game(1, ['a', 'b']),
      ],
      enrolled: {'a', 'b'},
      engaged: ['a', 'b'],
      winnerId: 'a',
    );
    expect(ok, isEmpty);

    expect(
      codes(
        engine.checkNewGame(
          campaign: campaign.copyWith(status: CampaignStatus.finished),
          games: [
            game(1, ['a'], closed: false),
          ],
          enrolled: {'a'},
          engaged: ['a', 'x'],
          winnerId: 'b',
        ),
      ),
      [
        ViolationCode.campaignFinished,
        ViolationCode.gameInProgress,
        ViolationCode.warbandNotEnrolled,
        ViolationCode.winnerNotEngaged,
      ],
    );
    expect(codes(engine.checkNewGame(campaign: campaign, games: const [], enrolled: {'a'}, engaged: const [])), [
      ViolationCode.noWarbandEngaged,
    ]);
  });

  test('partie en cours : rattachement des saisies et retrait refusé', () {
    final games = [
      game(1, ['a', 'b']),
      game(2, ['a'], closed: false),
    ];
    expect(engine.openGame(games)?.number, 2);
    expect(engine.openGameFor('a', games)?.number, 2);
    expect(engine.openGameFor('b', games), isNull);
    expect(codes(engine.checkWithdraw('a', games)), [ViolationCode.warbandInOpenGame]);
    expect(engine.checkWithdraw('b', games), isEmpty);
    expect(engine.gamesPlayed('a', games), 1);
    expect(engine.gamesPlayed('b', games), 1);
  });

  test('clôture, vainqueur et inscription', () {
    expect(codes(engine.checkClose(game(1, ['a']))), [ViolationCode.gameAlreadyClosed]);
    expect(engine.checkClose(game(1, ['a'], closed: false)), isEmpty);
    expect(engine.checkWinner(game(1, ['a']), 'a'), isEmpty);
    expect(engine.checkWinner(game(1, ['a']), null), isEmpty);
    expect(codes(engine.checkWinner(game(1, ['a']), 'b')), [ViolationCode.winnerNotEngaged]);
    expect(engine.checkEnroll(campaign, null), isEmpty);
    expect(codes(engine.checkEnroll(campaign, 'autre')), [ViolationCode.alreadyEnrolled]);
    expect(codes(engine.checkEnroll(campaign.copyWith(status: CampaignStatus.finished), null)), [
      ViolationCode.campaignFinished,
    ]);
  });

  test('instantané « création » à la première partie de chaque bande (F16)', () {
    final snapshots = [snap('a', 0, 100), snap('a', 1, 110)];
    expect(engine.needCreationSnapshot(['a', 'b'], snapshots), ['b']);
  });

  test('séries du graphique : un point par instantané, dans l\'ordre des parties (F17)', () {
    final series = engine.ratingSeries([snap('a', 2, 120), snap('b', 0, 90), snap('a', 0, 100), snap('a', 1, 110)]);
    expect(series['a'], [(gameNumber: 0, rating: 100), (gameNumber: 1, rating: 110), (gameNumber: 2, rating: 120)]);
    expect(series['b'], [(gameNumber: 0, rating: 90)]);
  });

  test('XP totaux d\'une bande : chaque figurine compte', () {
    const state = WarbandState(
      typeId: 'skaven_eshin',
      name: 'B',
      startingGold: 500,
      heroes: [WarriorState(id: 'h', typeId: 'assassin_adept', startingXp: 20)],
      henchmen: [WarriorState(id: 'v', typeId: 'verminkin', size: 3, startingXp: 2)],
    );
    expect(state.totalXp, 26);
  });

  test('un instantané passe en JSON sans perte', () {
    final s = snap('a', 3, 140);
    expect(WarbandSnapshot.fromJson(s.toJson()), s);
    final g = game(1, ['a', 'b']).copyWith(winnerId: 'a');
    expect(CampaignGame.fromJson(g.toJson()), g);
    expect(Campaign.fromJson(campaign.toJson()), campaign);
  });
}
