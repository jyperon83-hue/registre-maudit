import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/rules/asset_rules_source.dart';
import 'package:mordheim_app/data/rules/rules_loader.dart';

import '../../support/rules_sources.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('les règles embarquées dans l\'application (pubspec assets) se chargent', () async {
    final catalog = await RulesLoader(AssetRulesSource()).load();
    expect(catalog.warbands, hasLength(v1Warbands.length + grade1bWarbands.length + extraWarbands.length));
  });

  test('un fichier absent du bundle lève RulesFileNotFound', () async {
    expect(AssetRulesSource().read('warbands/absente.json'), throwsA(isA<RulesFileNotFound>()));
  });
}
