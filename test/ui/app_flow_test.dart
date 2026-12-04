import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/db/app_database.dart';
import 'package:mordheim_app/data/db/db_providers.dart';
import 'package:mordheim_app/data/rules/rules_providers.dart';
import 'package:mordheim_app/l10n/strings.dart';
import 'package:mordheim_app/ui/app.dart';

import '../support/rules_sources.dart';

/// Lance l'application sur [db] et les vraies règles.
Future<void> pumpApp(WidgetTester tester, AppDatabase db, {MemoryRulesSource? source}) async {
  // Téléphone de 6 pouces (SPEC §4) : 1080 × 2400 pixels, soit 393 × 873.
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        rulesSourceProvider.overrideWithValue(source ?? MemoryRulesSource.real()),
        databaseProvider.overrideWith((ref) {
          ref.onDispose(db.close);
          return db;
        }),
      ],
      child: const MordheimApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// « Fermer l'application » : démonte tout, ce qui ferme la base.
Future<void> closeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpAndSettle();
}

/// Retour arrière (`pageBack` cherche l'infobulle anglaise « Back »).
Future<void> goBack(WidgetTester tester) => tester.tap(find.byType(BackButton));

/// Tape un texte, amené au milieu de l'écran (hors de portée d'un message
/// « Annuler » affiché en bas).
Future<void> tapText(WidgetTester tester, String text) async {
  final finder = find.text(text).last;
  if (Scrollable.maybeOf(tester.element(finder)) != null) {
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
    await tester.pumpAndSettle();
  }
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Fait défiler la page jusqu'à [finder] (listes construites à la demande).
Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).last);
  await tester.pumpAndSettle();
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('affiche une erreur lisible si un fichier de règles est invalide', (tester) async {
    final source = MemoryRulesSource.real()..files['warbands/skaven_eshin.json'] = '{ oups';
    await pumpApp(tester, AppDatabase(NativeDatabase.memory()), source: source);
    expect(find.text(Strings.rulesErrorTitle), findsOneWidget);
    expect(find.textContaining('warbands/skaven_eshin.json : JSON invalide'), findsOneWidget);
    expect(find.text(Strings.disclaimer), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('critère L2 : créer une bande Skaven de 500 co, fermer l\'app, la retrouver intacte', (tester) async {
    final dir = Directory.systemTemp.createTempSync('bandes');
    final file = File('${dir.path}/bandes.sqlite');
    addTearDown(() => dir.deleteSync(recursive: true));

    // 1. Accueil vide, mention non officielle visible.
    await pumpApp(tester, AppDatabase(NativeDatabase(file)));
    expect(find.text(Strings.noWarband), findsOneWidget);
    expect(find.text(Strings.disclaimer), findsOneWidget);

    // 2. Créer la bande (F02) : budget proposé selon la bande.
    await tapText(tester, Strings.newWarband);
    await tester.tap(find.text(Strings.warbandType));
    await tester.pumpAndSettle();
    await tapText(tester, 'Skaven du Clan Eshin  ·  Grade Core');
    expect(find.widgetWithText(TextFormField, '500'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, Strings.warbandName), 'Les Griffes');
    await tapText(tester, Strings.create);

    // 3. Feuille de bande : validation en temps réel (F06).
    expect(find.text('Les Griffes'), findsOneWidget);
    expect(find.text('La bande doit avoir un chef : Adepte assassin.'), findsOneWidget);

    // 4. Recruter le chef (F03), avec confirmation.
    await tapText(tester, Strings.recruitHero);
    await tapText(tester, 'Adepte assassin');
    await tester.enterText(find.widgetWithText(TextField, Strings.optionalName), 'Skrikk');
    await tapText(tester, Strings.recruit);
    expect(find.text('Skrikk'), findsOneWidget);
    expect(find.text('440 co / 500'), findsOneWidget);

    // 5. Recruter un groupe de 3 Vermineux (F04).
    await tapText(tester, Strings.recruitHenchmen);
    await tapText(tester, 'Vermineux');
    await tester.tap(find.byIcon(Icons.add_circle_outline));
    await tester.tap(find.byIcon(Icons.add_circle_outline));
    await tester.pumpAndSettle();
    expect(find.text('${Strings.total} : 60 co'), findsOneWidget);
    await tapText(tester, Strings.recruit);
    expect(find.text(Strings.validWarband), findsOneWidget);
    expect(find.text('380 co / 500'), findsOneWidget);

    // 6. Équiper le groupe (F05) : prix × effectif, avec confirmation.
    await tapText(tester, '3 × Vermineux · 0 XP');
    await tapText(tester, Strings.buyEquipment);
    await tapText(tester, 'Lance');
    expect(find.text('${Strings.total} : 30 co pour 3 figurines'), findsOneWidget);
    await tapText(tester, Strings.buy);
    await goBack(tester);
    await tester.pumpAndSettle();
    expect(find.text('Lance'), findsOneWidget); // fiche guerrier (F07)
    await goBack(tester);
    await tester.pumpAndSettle();
    expect(find.text('350 co / 500'), findsOneWidget);

    // 7. Annuler la dernière opération, puis la refaire.
    await tester.tap(find.byIcon(Icons.undo));
    await tester.pumpAndSettle();
    expect(find.text('380 co / 500'), findsOneWidget);

    // 8. Accueil : trésor et valeur de bande (F01).
    await goBack(tester);
    await tester.pumpAndSettle();
    expect(find.text('Les Griffes'), findsOneWidget);
    expect(find.text('${Strings.treasury} 380 co'), findsOneWidget);
    // 4 figurines × 5 + 20 XP de départ du chef.
    expect(find.text('${Strings.rating} 40'), findsOneWidget);

    // 9. Fermer l'application, la rouvrir sur la même base.
    await closeApp(tester);
    await pumpApp(tester, AppDatabase(NativeDatabase(file)));
    expect(find.text('Les Griffes'), findsOneWidget);
    expect(find.text('${Strings.treasury} 380 co'), findsOneWidget);
    await tapText(tester, 'Les Griffes');
    expect(find.text('Skrikk'), findsOneWidget);
    expect(find.text('3 × Vermineux · 0 XP'), findsOneWidget);
    expect(find.text(Strings.validWarband), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('type grisé quand la limite est atteinte ; renvoi confirmé', (tester) async {
    await pumpApp(tester, AppDatabase(NativeDatabase.memory()));
    await tapText(tester, Strings.newWarband);
    await tester.tap(find.text(Strings.warbandType));
    await tester.pumpAndSettle();
    await tapText(tester, 'Skaven du Clan Eshin  ·  Grade Core');
    await tester.enterText(find.widgetWithText(TextFormField, Strings.warbandName), 'B');
    await tapText(tester, Strings.create);

    await tapText(tester, Strings.recruitHero);
    await tapText(tester, 'Adepte assassin');
    await tapText(tester, Strings.recruit);

    // Un seul chef : le type est grisé, avec la raison.
    await tapText(tester, Strings.recruitHero);
    final tile = tester.widget<ListTile>(find.widgetWithText(ListTile, 'Adepte assassin'));
    expect(tile.enabled, isFalse);
    expect(find.textContaining('Adepte assassin : 1 au maximum'), findsOneWidget);
    await goBack(tester);
    await tester.pumpAndSettle();

    // Renvoyer le chef : confirmation, puis coût rendu.
    await tapText(tester, 'Adepte assassin');
    await tester.tap(find.byIcon(Icons.person_remove_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Son coût (60 co) est rendu au trésor.'), findsOneWidget);
    await tapText(tester, Strings.dismiss);
    expect(find.text('500 co / 500'), findsOneWidget);
    expect(find.text(Strings.noHero), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('critère L3 : XP, gain, compétence, « Le gars a du talent », historique, annulation', (tester) async {
    final skills = jsonDecode(File('assets/rules/common/skills.json').readAsStringSync()) as Map<String, Object?>;
    final combat = ((skills['lists']! as Map)['combat'] as Map)['skills'] as List;
    final skillName = (combat.first as Map)['name'] as String;

    await pumpApp(tester, AppDatabase(NativeDatabase.memory()));
    await tapText(tester, Strings.newWarband);
    await tester.tap(find.text(Strings.warbandType));
    await tester.pumpAndSettle();
    await tapText(tester, 'Skaven du Clan Eshin  ·  Grade Core');
    await tester.enterText(find.widgetWithText(TextFormField, Strings.warbandName), 'Les Griffes');
    await tapText(tester, Strings.create);
    await tapText(tester, Strings.recruitHero);
    await tapText(tester, 'Adepte assassin');
    await tapText(tester, Strings.recruit);
    await tapText(tester, Strings.recruitHenchmen);
    await tapText(tester, 'Vermineux');
    await tester.tap(find.byIcon(Icons.add_circle_outline));
    await tester.tap(find.byIcon(Icons.add_circle_outline));
    await tester.pumpAndSettle();
    await tapText(tester, Strings.recruit);

    // F08 : +1 de survie proposé à chacun ; le joueur ajoute 1 XP au chef.
    await tapText(tester, Strings.recordExperience);
    expect(find.text('20 XP → 21 XP'), findsOneWidget);
    expect(find.text('0 XP → 1 XP'), findsOneWidget);
    await tester.tap(find.byTooltip('Plus').first);
    await tester.pumpAndSettle();
    expect(find.text('20 XP → 22 XP'), findsOneWidget);
    await tester.tap(find.text(Strings.save));
    await tester.pumpAndSettle();
    expect(find.text('3 × Vermineux · 1 XP'), findsOneWidget);

    // F09 : +1 A pour le chef, profil courant recalculé.
    await tapText(tester, 'Adepte assassin');
    expect(find.text('22 XP'), findsOneWidget);
    await tapText(tester, Strings.statGain);
    await tester.tap(find.widgetWithText(ChoiceChip, 'A'));
    await tester.pumpAndSettle();
    expect(find.text('A : 1 → 2 (max 4)'), findsOneWidget);
    await tapText(tester, Strings.save);
    expect(find.text('+1 A'), findsWidgets); // historique (F13) et message
    await scrollTo(tester, find.text('+2 XP'));

    // F11 : une compétence de ses listes.
    await tapText(tester, Strings.addSkill);
    await tapText(tester, skillName);
    expect(find.text(skillName), findsOneWidget);
    await scrollTo(tester, find.text('${Strings.addSkill} : $skillName (Combat)'));
    await goBack(tester);
    await tester.pumpAndSettle();

    // F10 : un Vermineux devient Héros.
    await tapText(tester, '3 × Vermineux · 1 XP');
    await tapText(tester, Strings.ladsGotTalent);
    await tester.enterText(find.widgetWithText(TextField, Strings.optionalName), 'Skritt');
    await tester.tap(find.widgetWithText(FilterChip, 'Combat'));
    await tester.tap(find.widgetWithText(FilterChip, 'Vitesse'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.promote));
    await tester.pumpAndSettle();
    expect(find.text('Skritt'), findsOneWidget); // fiche du nouveau Héros
    expect(find.textContaining(Strings.promotedHero), findsOneWidget);
    await scrollTo(tester, find.text('${Strings.ladsGotTalent} : devient Héros (Combat, Vitesse)'));
    expect(find.text('1 XP'), findsOneWidget); // XP du groupe conservée
    await goBack(tester);
    await tester.pumpAndSettle();
    expect(find.text('2 × Vermineux · 1 XP'), findsOneWidget);
    expect(find.text('Skritt'), findsOneWidget);

    // Annuler la dernière opération : la promotion.
    await tester.tap(find.byIcon(Icons.undo));
    await tester.pumpAndSettle();
    expect(find.text('3 × Vermineux · 1 XP'), findsOneWidget);
    expect(find.text('Skritt'), findsNothing);
    await closeApp(tester);
  });
}
