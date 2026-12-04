import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';
import 'campaign_repository.dart';
import 'warband_repository.dart';

/// Base locale. Surchargée dans les tests (base en mémoire ou fichier).
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final warbandRepositoryProvider = Provider<WarbandRepository>((ref) => WarbandRepository(ref.watch(databaseProvider)));

/// Bandes du joueur (F01), mises à jour à chaque modification.
final warbandListProvider = StreamProvider<List<StoredWarband>>(
  (ref) => ref.watch(warbandRepositoryProvider).watchAll(),
);

final campaignRepositoryProvider = Provider<CampaignRepository>(
  (ref) => CampaignRepository(ref.watch(databaseProvider)),
);
