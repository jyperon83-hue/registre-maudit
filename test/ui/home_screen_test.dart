import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/rules/rules_providers.dart';
import 'package:mordheim_app/l10n/strings.dart';
import 'package:mordheim_app/ui/app.dart';

import '../support/rules_sources.dart';

Future<void> pumpApp(WidgetTester tester, MemoryRulesSource source) async {
  await tester.pumpWidget(
    ProviderScope(overrides: [rulesSourceProvider.overrideWithValue(source)], child: const MordheimApp()),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('affiche les bandes chargées et la mention non officielle', (tester) async {
    await pumpApp(tester, MemoryRulesSource.real());
    expect(find.text(Strings.disclaimer), findsOneWidget);
    expect(find.text(Strings.availableWarbands), findsOneWidget);
    expect(find.text('Mercenaires de Reikland'), findsOneWidget);
  });

  testWidgets('affiche une erreur lisible si un fichier est invalide', (tester) async {
    final source = MemoryRulesSource.real()..files['warbands/skaven_eshin.json'] = '{ oups';
    await pumpApp(tester, source);
    expect(find.text(Strings.rulesErrorTitle), findsOneWidget);
    expect(find.textContaining('warbands/skaven_eshin.json : JSON invalide'), findsOneWidget);
    expect(find.text(Strings.disclaimer), findsOneWidget);
  });
}
