import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/db/app_database.dart';
import 'package:mordheim_app/data/db/campaign_repository.dart';
import 'package:mordheim_app/data/db/shared_campaign_repository.dart';
import 'package:mordheim_app/domain/models/campaign/shared_campaign.dart';
import 'package:mordheim_app/domain/models/campaign/campaign.dart';
import 'package:mordheim_app/data/db/db_providers.dart';
import 'package:mordheim_app/data/db/warband_repository.dart';
import 'package:mordheim_app/domain/models/warband/advance.dart';
import 'package:mordheim_app/domain/models/warband/warband_state.dart';
import 'package:mordheim_app/data/rules/rules_providers.dart';
import 'package:mordheim_app/l10n/strings.dart';
import 'package:mordheim_app/ui/app.dart';
import 'package:mordheim_app/ui/state/settings.dart';
import 'package:mordheim_app/ui/state/shared.dart';
import 'package:mordheim_app/ui/state/export.dart';

import '../support/fake_share.dart';
import '../support/fake_files.dart';
import '../support/rules_sources.dart';

/// Lance l'application sur [db] et les vraies règles.
/// Lance l'application ; sauf [home], passe à l'onglet des bandes.
Future<void> pumpApp(
  WidgetTester tester,
  AppDatabase db, {
  MemoryRulesSource? source,
  FileGateway? files,
  SettingsStore? settings,
  bool home = false,
}) async {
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
        fileGatewayProvider.overrideWithValue(files ?? FakeFiles()),
        settingsStoreProvider.overrideWithValue(settings ?? MemorySettingsStore()),
        sharedSyncProvider.overrideWith(IdleSharedSync.new),
        campaignDiscoveryProvider.overrideWithValue(FixedDiscovery()),
      ],
      child: const MordheimApp(),
    ),
  );
  await tester.pumpAndSettle();
  if (!home && find.text(Strings.warbandsTab).evaluate().isNotEmpty) {
    await tester.tap(find.text(Strings.warbandsTab));
    await tester.pumpAndSettle();
  }
}

/// « Fermer l'application » : démonte tout, ce qui ferme la base.
Future<void> closeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpAndSettle();
}

/// Retour arrière (`pageBack` cherche l'infobulle anglaise « Back »).
Future<void> goBack(WidgetTester tester) => tester.tap(find.byType(BackButton));

/// Passe les 6 pages de l'après-partie sans rien saisir, puis « Terminer ».
Future<void> skipPostBattle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.tap(find.text(Strings.next));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.text(Strings.finish));
  await tester.pumpAndSettle();
}

/// Tape un texte, amené au milieu de l'écran (hors de portée d'un message
/// « Annuler » affiché en bas).
Future<void> tapText(WidgetTester tester, String text) async {
  // Liste construite à la demande : faire défiler si le texte n'est pas
  // encore construit.
  if (find.text(text).evaluate().isEmpty) await scrollTo(tester, find.text(text));
  final finder = find.text(text).last;
  // Un message « Annuler » en bas d'écran peut couvrir le bas de la liste.
  if (find.ancestor(of: finder, matching: find.byType(SnackBar)).evaluate().isEmpty) {
    ScaffoldMessenger.maybeOf(tester.element(finder))?.hideCurrentSnackBar();
    await tester.pumpAndSettle();
  }
  if (Scrollable.maybeOf(tester.element(finder)) != null) {
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
    await tester.pumpAndSettle();
  }
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Fait défiler la page jusqu'à [finder] (listes construites à la demande).
Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  try {
    await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).last);
  } on StateError {
    // Élément plus haut dans la page : défiler vers le haut.
    await tester.scrollUntilVisible(finder, -200, scrollable: find.byType(Scrollable).last);
  }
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
    // Nom manquant : l'erreur s'affiche, puis disparaît dès la saisie.
    await tapText(tester, Strings.create);
    expect(find.text(Strings.nameRequired), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, Strings.warbandName), 'Les Griffes');
    await tester.pumpAndSettle();
    expect(find.text(Strings.nameRequired), findsNothing);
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

  testWidgets('filtre par grade à la création (V2-5)', (tester) async {
    await pumpApp(tester, AppDatabase(NativeDatabase.memory()));
    await tapText(tester, Strings.newWarband);
    // Choisir une bande Core, puis décocher Core : le choix est oublié.
    await tester.tap(find.text(Strings.warbandType));
    await tester.pumpAndSettle();
    await tapText(tester, 'Skaven du Clan Eshin  ·  Grade Core');
    await tapText(tester, Strings.grade('Core'));
    await tapText(tester, Strings.grade('1a'));
    expect(find.text('Skaven du Clan Eshin  ·  Grade Core'), findsNothing);
    expect(
      tester
          .widget<FilledButton>(
            find.ancestor(of: find.text(Strings.create), matching: find.byWidgetPredicate((w) => w is FilledButton)),
          )
          .onPressed,
      isNull,
    );
    // Seules les bandes du grade 1b restent proposées.
    await tester.tap(find.text(Strings.warbandType));
    await tester.pumpAndSettle();
    expect(find.text('Skaven du Clan Eshin  ·  Grade Core'), findsNothing);
    await tapText(tester, 'Amazones (Lustrie)  ·  Grade 1b');
    await tester.enterText(find.widgetWithText(TextFormField, Strings.warbandName), 'Les Filles du Soleil');
    await tapText(tester, Strings.create);
    expect(find.text('Les Filles du Soleil'), findsOneWidget);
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

  testWidgets('critère L4 : campagne, partie, XP rattachée, clôture, instantané, tableau', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    // Deux bandes déjà constituées.
    for (final (id, name) in [('a', 'Les Griffes'), ('b', 'Les Ombres')]) {
      await WarbandRepository(db).create(
        id,
        WarbandState(
          typeId: 'skaven_eshin',
          name: name,
          startingGold: 500,
          heroes: [
            WarriorState(id: '$id-chef', typeId: 'assassin_adept', startingXp: 20),
            // Un Sorcier sans sort de départ (V2-1) dans « Les Griffes ».
            if (id == 'a') const WarriorState(id: 'a-sorcier', typeId: 'eshin_sorcerer', startingXp: 8),
          ],
        ),
        createdAt: DateTime(2026, 12, id == 'a' ? 1 : 2),
      );
    }
    await pumpApp(tester, db);

    // F14 : créer la campagne avec ses deux bandes de départ.
    await tapText(tester, Strings.campaigns);
    expect(find.text(Strings.noCampaigns), findsOneWidget);
    await tapText(tester, Strings.newCampaign);
    await tester.enterText(find.widgetWithText(TextFormField, Strings.campaignName), 'Mordheim 1999');
    await tapText(tester, 'Les Griffes');
    await tapText(tester, 'Les Ombres');
    await tapText(tester, Strings.create);
    expect(find.text('Mordheim 1999'), findsOneWidget);
    expect(find.text(Strings.chartEmpty), findsOneWidget);

    // F15 : enregistrer la partie 1, les deux bandes engagées.
    await tapText(tester, Strings.newGame);
    expect(find.text('${Strings.newGame} : ${Strings.gameNumber(1)}'), findsOneWidget);
    await tapText(tester, Strings.save);
    expect(find.text(Strings.gameNumber(1)), findsOneWidget); // écran de la partie
    await scrollTo(tester, find.text(Strings.xpNotEntered));
    expect(find.text(Strings.xpNotEntered), findsOneWidget);
    // Première partie du Sorcier : ses sorts de départ sont rappelés, puis
    // choisis depuis la feuille de bande (V2-1).
    expect(find.text('${Strings.xpNotEntered}\n${Strings.startingSpellsPending}'), findsOneWidget);
    await tapText(tester, 'Les Griffes');
    await tapText(tester, Strings.startingSpellsToChoose('Sorcier Eshin', 1));
    await tapText(tester, 'Furie noire');
    expect(find.text(Strings.startingSpellsToChoose('Sorcier Eshin', 1)), findsNothing);
    await goBack(tester);
    await tester.pumpAndSettle();
    expect(find.text(Strings.xpNotEntered), findsNWidgets(2));

    // F08 : saisie d'XP rattachée à la partie en cours.
    await tester.tap(find.text(Strings.recordGameXp).first);
    await tester.pumpAndSettle();
    expect(find.text(Strings.gameNumber(1)), findsOneWidget);
    await tester.tap(find.byTooltip('Plus').first);
    await tester.pumpAndSettle();
    expect(find.text('20 XP → 22 XP'), findsOneWidget);
    await tester.tap(find.text(Strings.save));
    await tester.pumpAndSettle();
    expect(find.text(Strings.xpEntered), findsOneWidget);

    // F16 : clôturer la partie : l'après-partie de chaque bande s'enchaîne
    // (6 pages), puis la confirmation.
    await tapText(tester, Strings.closeGame);
    expect(find.text(Strings.closingIntro), findsOneWidget);
    await skipPostBattle(tester);
    await skipPostBattle(tester);
    await tester.tap(find.widgetWithText(FilledButton, Strings.closeGame).last); // confirmation
    await tester.pumpAndSettle();
    expect(find.text(Strings.closed), findsOneWidget);

    // Consulter « Les Griffes » après la partie 1, en lecture seule.
    await tapText(tester, 'Les Griffes');
    expect(find.text(Strings.snapshotTitle(1)), findsOneWidget);
    expect(find.text(Strings.recruitHero), findsNothing);
    expect(find.text(Strings.recordExperience), findsNothing);
    expect(find.textContaining('22 XP'), findsOneWidget);
    await goBack(tester);
    await tester.pumpAndSettle();
    await goBack(tester);
    await tester.pumpAndSettle();

    // F17 : tableau de campagne, graphique et tableau des valeurs.
    expect(find.byType(CustomPaint), findsWidgets);
    await scrollTo(tester, find.text('C'));
    // Création : Les Griffes 38 (chef 5 + 20 XP, Sorcier 5 + 8 XP), Les
    // Ombres 25. Après la partie 1 : Les Griffes 41 (chef +2 XP, Sorcier +1),
    // Les Ombres 25 (aucune XP saisie).
    Finder cell(String text) => find.descendant(of: find.byType(DataTable), matching: find.text(text));
    expect(cell('25'), findsNWidgets(2));
    expect(cell('38'), findsOneWidget);
    expect(cell('41'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('critère L5 : feuille en PDF, sauvegarde de la bande et de la campagne, import', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await WarbandRepository(db).create(
      'a',
      const WarbandState(
        typeId: 'skaven_eshin',
        name: 'Les Griffes',
        startingGold: 500,
        heroes: [WarriorState(id: 'a-chef', typeId: 'assassin_adept', startingXp: 20)],
      ),
    );
    final files = FakeFiles();
    await pumpApp(tester, db, files: files);

    // F18 : la feuille de bande en PDF, partagée.
    await tapText(tester, 'Les Griffes');
    await tester.tap(find.byTooltip(Strings.share));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text(Strings.exportPdf));
      // Construction du PDF (police lue dans les assets).
      for (var i = 0; i < 50 && files.shared.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    });
    await tester.pumpAndSettle();
    final pdf = files.shared.single;
    expect(pdf.name, 'les-griffes.pdf');
    expect(pdf.mimeType, pdfMimeType);
    expect(ascii.decode(pdf.bytes.sublist(0, 5)), '%PDF-');

    // F19 : sauvegarde de la bande.
    await tester.tap(find.byTooltip(Strings.share));
    await tester.pumpAndSettle();
    await tapText(tester, Strings.exportWarband);
    expect(files.shared.last.name, 'bande-les-griffes.json');
    await goBack(tester);
    await tester.pumpAndSettle();

    // Import d'un fichier qui n'est pas une sauvegarde : message lisible.
    files.toPick = utf8.encode('{"pas": "une sauvegarde"}');
    await tester.tap(find.byTooltip(Strings.importFile));
    await tester.pumpAndSettle();
    expect(find.text(Strings.importFailed), findsOneWidget);
    expect(find.textContaining('pas une sauvegarde de cette application'), findsOneWidget);
    await tapText(tester, Strings.ok);

    // Import de la sauvegarde sur le même téléphone : une copie.
    files.toPick = files.shared.last.bytes;
    await tester.tap(find.byTooltip(Strings.importFile));
    await tester.pumpAndSettle();
    expect(find.textContaining('importée comme copie'), findsOneWidget);
    await tapText(tester, Strings.importAction);
    expect(find.text(Strings.imported('Les Griffes (copie)')), findsOneWidget);
    expect(find.text('Les Griffes (copie)'), findsOneWidget);
    expect(find.text('Les Griffes'), findsOneWidget);

    // Sauvegarde d'une campagne, depuis son menu.
    await tester.pump(const Duration(seconds: 5)); // fin du message « importée »
    await tester.pumpAndSettle();
    await tapText(tester, Strings.campaigns);
    await tapText(tester, Strings.newCampaign);
    await tester.enterText(find.widgetWithText(TextFormField, Strings.campaignName), 'Hiver');
    await tapText(tester, 'Les Griffes');
    await tapText(tester, Strings.create);
    await tester.tap(find.descendant(of: find.byType(AppBar), matching: find.byType(PopupMenuButton<String>)));
    await tester.pumpAndSettle();
    await tapText(tester, Strings.exportCampaign);
    expect(files.shared.last.name, 'campagne-hiver.json');
    expect(utf8.decode(files.shared.last.bytes), contains('"kind": "campaign"'));
    await closeApp(tester);
  });

  testWidgets('statut (F07) : retirer un chef et des membres d\'un groupe, puis réintégrer', (tester) async {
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
    expect(find.text('380 co / 500'), findsOneWidget);
    expect(find.text('4 / 20'), findsOneWidget);

    // Deux Vermineux meurent : l'effectif baisse, l'or reste dépensé.
    await tapText(tester, '3 × Vermineux · 0 XP');
    await tapText(tester, Strings.retire);
    await tester.tap(find.byTooltip('Plus'));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, Strings.retire));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 actif, 2 retirés (Mort)'), findsOneWidget);
    await goBack(tester);
    await tester.pumpAndSettle();
    expect(find.text('1 × Vermineux · 0 XP · 2 retirés'), findsOneWidget);
    expect(find.text('380 co / 500'), findsOneWidget);
    expect(find.text('2 / 20'), findsOneWidget);

    // Le chef est renvoyé : il passe dans la section des retirés.
    await tapText(tester, 'Adepte assassin');
    expect(find.byTooltip(Strings.dismiss), findsOneWidget);
    await tapText(tester, Strings.retire);
    await tester.tap(find.text('Renvoyé'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, Strings.retire));
    await tester.pumpAndSettle();
    expect(find.textContaining('${Strings.status} : Renvoyé'), findsOneWidget);
    // Plus de progression, ni d'annulation du recrutement (son or est perdu).
    expect(find.text(Strings.statGain), findsNothing);
    expect(find.byTooltip(Strings.dismiss), findsNothing);
    await goBack(tester);
    await tester.pumpAndSettle();
    expect(find.text(Strings.noHero), findsOneWidget);
    expect(find.text('0 / 6'), findsOneWidget);
    expect(find.textContaining('Le chef de la bande (Adepte assassin) est retiré'), findsOneWidget);
    await scrollTo(tester, find.text(Strings.retiredSection));
    expect(find.text('20 XP · Renvoyé'), findsOneWidget);

    // Erreur de saisie : on le réintègre (après avoir fermé le message
    // « Annuler », qui couvre le bas de la liste).
    ScaffoldMessenger.of(tester.element(find.text(Strings.retiredSection))).hideCurrentSnackBar();
    await tester.pumpAndSettle();
    await tapText(tester, '20 XP · Renvoyé');
    await tapText(tester, Strings.reinstate);
    await tester.tap(find.widgetWithText(FilledButton, Strings.reinstate));
    await tester.pumpAndSettle();
    expect(find.textContaining('${Strings.status} : ${Strings.active}'), findsOneWidget);
    await goBack(tester);
    await tester.pumpAndSettle();
    expect(find.text(Strings.retiredSection), findsNothing);
    expect(find.text('1 / 6'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('V2-1 : sort de départ, parties libres et bouton Partager', (tester) async {
    await pumpApp(tester, AppDatabase(NativeDatabase.memory()));
    await tapText(tester, Strings.newWarband);
    await tester.tap(find.text(Strings.warbandType));
    await tester.pumpAndSettle();
    await tapText(tester, 'Skaven du Clan Eshin  ·  Grade Core');
    await tester.enterText(find.widgetWithText(TextFormField, Strings.warbandName), 'Les Griffes');
    await tapText(tester, Strings.create);
    await tapText(tester, Strings.recruitHero);
    await tapText(tester, 'Sorcier Eshin');
    await tapText(tester, Strings.recruit);

    // Sort de départ : le joueur lance son D6 et choisit le sort obtenu.
    await tapText(tester, 'Sorcier Eshin');
    await scrollTo(tester, find.text('${Strings.chooseStartingSpell} (1)'));
    await tapText(tester, '${Strings.chooseStartingSpell} (1)');
    expect(find.textContaining(Strings.startingSpell), findsWidgets);
    await tapText(tester, 'Feu de malepierre');
    await scrollTo(tester, find.textContaining('· ${Strings.startingSpell}'));
    expect(find.textContaining('· ${Strings.startingSpell}'), findsOneWidget);
    expect(find.textContaining(Strings.chooseStartingSpell), findsNothing);
    await goBack(tester);
    await tester.pumpAndSettle();

    // Partie libre : notée, sans effet sur la bande.
    final rating = find.text('13'); // 5 + 8 XP de départ du Sorcier
    expect(rating, findsOneWidget);
    await tapText(tester, Strings.freeGames);
    expect(find.text(Strings.noFreeGame), findsOneWidget);
    await tapText(tester, Strings.addFreeGame);
    await tester.enterText(find.widgetWithText(TextField, Strings.opponent), 'Paul');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Victoire'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, Strings.save));
    await tester.pumpAndSettle();
    expect(find.textContaining('contre Paul'), findsOneWidget);
    expect(find.text('Victoire'), findsOneWidget);
    await goBack(tester);
    await tester.pumpAndSettle();
    expect(find.text(Strings.freeGamesCount(1)), findsOneWidget);
    expect(find.text('13'), findsOneWidget);

    // Bouton Partager : deux choix.
    await tester.tap(find.byTooltip(Strings.share));
    await tester.pumpAndSettle();
    expect(find.text(Strings.exportPdf), findsOneWidget);
    expect(find.text(Strings.exportWarband), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('V2-3 : début de campagne, revenu, comptoir et jet de rareté, revente à moitié prix', (tester) async {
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
    expect(find.text('440 co / 500'), findsOneWidget);

    // Début de campagne (sans partie de campagne : bouton manuel).
    await tapText(tester, Strings.treasuryAndStash);
    expect(find.text(Strings.notStartedYet), findsOneWidget);
    await tapText(tester, Strings.startCampaign);
    await tester.tap(find.widgetWithText(FilledButton, Strings.startCampaign).last);
    await tester.pumpAndSettle();
    expect(find.text(Strings.notStartedYet), findsNothing);
    expect(find.text('440 co'), findsWidgets);

    // Revenu saisi.
    await tapText(tester, Strings.addIncome);
    await tester.enterText(find.byKey(const Key('goldAmount')), '25');
    await tester.enterText(find.byKey(const Key('goldLabel')), 'Malepierre');
    await tapText(tester, Strings.confirm);
    expect(find.text('465 co'), findsOneWidget);
    expect(find.text('Revenus : Malepierre'), findsOneWidget);

    // Comptoir : Griffes de combat, Rare 7. Un jet de 5 ne suffit pas.
    await tapText(tester, Strings.buyAtTradingPost);
    await scrollTo(tester, find.text('Griffes de combat (paire)'));
    await tapText(tester, 'Griffes de combat (paire)');
    await tester.enterText(find.byKey(const Key('rarityRoll')), '5');
    await tester.pumpAndSettle();
    expect(find.text(Strings.rarityTotal(5, 7)), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, '${Strings.buy} (35 co)')).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('rarityRoll')), '8');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '${Strings.buy} (35 co)'));
    await tester.pumpAndSettle();
    expect(find.text(Strings.treasuryNow(430)), findsOneWidget);
    await goBack(tester);
    await tester.pumpAndSettle();

    // Revente depuis la réserve : moitié du prix de base, arrondie en dessous.
    expect(find.text('Griffes de combat (paire)'), findsOneWidget);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tapText(tester, Strings.sellFor(17));
    expect(find.text('447 co'), findsOneWidget);
    expect(find.text(Strings.emptyStash), findsOneWidget);
    await goBack(tester);
    await tester.pumpAndSettle();

    // Objet acheté puis retiré : vendu à moitié prix (plus de remboursement).
    expect(find.text('447 co'), findsOneWidget);
    await tapText(tester, 'Adepte assassin');
    await scrollTo(tester, find.text(Strings.buyEquipment));
    await tapText(tester, Strings.buyEquipment);
    await tapText(tester, 'Épée');
    await tapText(tester, Strings.buy);
    await goBack(tester);
    await tester.pumpAndSettle();
    await scrollTo(tester, find.byTooltip('Retirer'));
    await tester.tap(find.byTooltip('Retirer').first);
    await tester.pumpAndSettle();
    await tapText(tester, Strings.sellFor(5));
    expect(find.byTooltip(Strings.dismiss), findsNothing, reason: 'plus de remboursement du recrutement');
    await goBack(tester);
    await tester.pumpAndSettle();
    expect(find.text('442 co'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('V2-4 : après la partie — blessure, hommes de main, exploration, vente', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final day = DateTime(2026, 12, 29);
    // Bande commencée, engagée dans une partie en cours.
    await WarbandRepository(db).create(
      'b',
      WarbandState(
        typeId: 'skaven_eshin',
        name: 'Les Griffes',
        startingGold: 500,
        heroes: const [
          WarriorState(id: 'chef', typeId: 'assassin_adept', name: 'Skrikk', startingXp: 20),
          WarriorState(id: 'n', typeId: 'night_runner', name: 'Ombre'),
        ],
        henchmen: const [WarriorState(id: 'v', typeId: 'verminkin', size: 3)],
        gold: [GoldEntry(date: day, kind: GoldKind.start, amount: 360)],
      ),
      createdAt: day,
    );
    final campaigns = CampaignRepository(db);
    await campaigns.create(Campaign(id: 'c', name: 'Hiver', startDate: day), ['b']);
    await campaigns.recordGame(
      CampaignGame(id: 'g', campaignId: 'c', number: 1, date: day, warbandIds: const ['b']),
      const [],
    );
    await pumpApp(tester, db);
    await tapText(tester, 'Les Griffes');
    await tapText(tester, Strings.openPostBattle);
    expect(find.text(Strings.postBattleIntro), findsOneWidget);

    // Blessure grave de Skrikk : D66 = 22, blessure à la jambe.
    await tester.tap(find.text(Strings.outOfAction).first);
    await tester.pumpAndSettle();
    // Retours de test (point 8) : le D66 se saisit dé par dé. 1 puis 3 donne
    // 13 (dans « 11-15 ») ; un 7 est refusé (17 n'existe pas sur un D66).
    FilledButton confirmButton() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, Strings.confirm));
    await tester.enterText(find.byKey(const Key('d66Tens')), '1');
    await tester.enterText(find.byKey(const Key('d66Units')), '3');
    await tester.pumpAndSettle();
    expect(confirmButton().onPressed, isNotNull);
    expect(find.textContaining(Strings.d66Result(13, null)), findsOneWidget);
    await tester.enterText(find.byKey(const Key('d66Units')), '7');
    await tester.pumpAndSettle();
    expect(confirmButton().onPressed, isNull);
    await tester.enterText(find.byKey(const Key('d66Tens')), '2');
    await tester.enterText(find.byKey(const Key('d66Units')), '2');
    await tester.pumpAndSettle();
    expect(find.text(Strings.d66Result(22, 'Blessure à la jambe')), findsOneWidget);
    await tapText(tester, Strings.confirm);
    expect(find.textContaining('Blessure à la jambe : -1 M'), findsOneWidget);
    await tapText(tester, Strings.applyResults);
    expect(find.text('Blessure à la jambe'), findsOneWidget);
    // Le message « Annuler » disparaît seul après quelques secondes.
    expect(find.byType(SnackBar), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);

    // Vermineux hors de combat : 1 et 5, un mort.
    await tester.tap(find.text(Strings.outOfAction).at(2));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('henchmenRolls')), '1 5');
    await tester.pumpAndSettle();
    expect(find.text(Strings.henchmenDead(1)), findsOneWidget);
    await tapText(tester, Strings.applyResults);
    expect(find.text('2 × Vermineux'), findsOneWidget);

    // Page 2 : expérience, puis page 3 : exploration.
    await tapText(tester, Strings.next);
    expect(find.text(Strings.stepOf(2, 6, Strings.stepExperience)), findsOneWidget);
    await tapText(tester, Strings.next);

    // Exploration : 3 3 5 → 2 fragments et le Cadavre (D6 = 3 : une dague).
    // Skrikk a été mis hors de combat : seule Ombre lance un dé.
    await scrollTo(tester, find.byKey(const Key('explorationDice')));
    expect(find.text(Strings.explorationDiceCount(1)), findsOneWidget);
    await tester.enterText(find.byKey(const Key('explorationDice')), '3 3 5');
    await tester.pumpAndSettle();
    expect(find.text(Strings.explorationTotal(11, 2)), findsOneWidget);
    expect(find.text('3 3 : Cadavre'), findsOneWidget);
    await tapText(tester, Strings.recordExploration);
    await tester.enterText(find.byKey(const Key('rollField')), '3');
    await tester.pumpAndSettle();
    await tapText(tester, Strings.confirm);
    expect(find.textContaining('Dague : 1 × Dague (réserve)'), findsOneWidget);
    await tapText(tester, Strings.applyResults);
    // Exploration enregistrée : l'assistant passe seul à la vente.
    expect(find.text(Strings.wyrdstoneStock(2)), findsOneWidget);
    // Une seule exploration par partie : la page ne propose plus la saisie.
    await tapText(tester, Strings.previous);
    expect(find.text(Strings.explorationDone), findsOneWidget);
    expect(find.byKey(const Key('explorationDice')), findsNothing);
    await tapText(tester, Strings.next);

    // Vente : 2 fragments, 4 figurines (tranche 4-6) → 55 co.
    await scrollTo(tester, find.byTooltip('Plus'));
    await tester.tap(find.byTooltip('Plus'));
    await tester.pumpAndSettle();
    await tapText(tester, Strings.sellWyrdstone(2, 55));
    expect(find.text(Strings.wyrdstoneStock(0)), findsOneWidget);
    await tapText(tester, Strings.next);
    await tapText(tester, Strings.next);
    expect(find.text(Strings.leaderPresentText), findsOneWidget);

    // Trésor : 360 + 55 ; la dague est en réserve.
    final stored = (await WarbandRepository(db).load('b'))!.state;
    expect(stored.gold.last.amount, 55);
    expect(stored.stash.single.item.item, 'dagger');
    expect(stored.warrior('chef')!.advances.single, isA<Advance>());
    await closeApp(tester);
  });

  testWidgets('retours de test : succession du chef imposée au meilleur Commandement', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final day = DateTime(2026, 12, 29);
    // Chef mort pendant la partie en cours ; Skaven noir (Cd 6) et Coureur
    // nocturne (Cd 4, plus d'XP).
    await WarbandRepository(db).create(
      'b',
      WarbandState(
        typeId: 'skaven_eshin',
        name: 'Les Griffes',
        startingGold: 500,
        heroes: [
          WarriorState(
            id: 'chef',
            typeId: 'assassin_adept',
            name: 'Skrikk',
            startingXp: 20,
            advances: [Advance.retirement(date: day, gameId: 'g', reason: RetirementReason.dead)],
          ),
          const WarriorState(id: 'b1', typeId: 'black_skaven', name: 'Croc'),
          const WarriorState(id: 'n', typeId: 'night_runner', name: 'Ombre', startingXp: 12),
        ],
        gold: [GoldEntry(date: day, kind: GoldKind.start, amount: 300)],
      ),
      createdAt: day,
    );
    final campaigns = CampaignRepository(db);
    await campaigns.create(Campaign(id: 'c', name: 'Hiver', startDate: day), ['b']);
    await campaigns.recordGame(
      CampaignGame(id: 'g', campaignId: 'c', number: 1, date: day, warbandIds: const ['b']),
      const [],
    );
    await pumpApp(tester, db);
    await tapText(tester, 'Les Griffes');
    await tapText(tester, Strings.openPostBattle);
    for (var i = 0; i < 5; i++) {
      await tapText(tester, Strings.next);
    }
    expect(find.text(Strings.stepOf(6, 6, Strings.stepSuccession)), findsOneWidget);
    expect(find.text(Strings.designateLeader), findsOneWidget, reason: 'un seul Héros peut prendre la tête');
    expect(find.textContaining(Strings.notSuccessor), findsOneWidget);
    await tapText(tester, Strings.designateLeader);
    expect((await WarbandRepository(db).load('b'))!.state.leaderId, 'b1');
    expect(find.text(Strings.leaderPresentText), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('retours de test : l\'après-partie à la clôture garde or, malepierre et objets trouvés', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final day = DateTime(2026, 12, 29);
    await WarbandRepository(db).create(
      'b',
      const WarbandState(
        typeId: 'skaven_eshin',
        name: 'Les Griffes',
        startingGold: 500,
        heroes: [
          WarriorState(id: 'chef', typeId: 'assassin_adept', name: 'Skrikk', startingXp: 20),
          WarriorState(id: 'n', typeId: 'night_runner', name: 'Ombre'),
        ],
        henchmen: [WarriorState(id: 'v', typeId: 'verminkin', size: 3)],
      ),
      createdAt: day,
    );
    await CampaignRepository(db).create(Campaign(id: 'c', name: 'Hiver', startDate: day), ['b']);
    await pumpApp(tester, db);
    // Feuille ouverte avant la partie : l'éditeur garde l'état d'avant.
    await tapText(tester, 'Les Griffes');
    expect(find.text('360 co / 500'), findsOneWidget);
    await goBack(tester);
    await tester.pumpAndSettle();
    await tapText(tester, Strings.campaigns);
    await tapText(tester, 'Hiver');
    await tapText(tester, Strings.newGame);
    await tapText(tester, Strings.save);

    // Clôture : l'assistant s'ouvre ; exploration 3 3 5 (2 fragments, une
    // dague au Cadavre), vente d'un fragment (4 figurines : 40 co).
    await tapText(tester, Strings.closeGame);
    await tapText(tester, Strings.next);
    await tapText(tester, Strings.next);
    await tester.enterText(find.byKey(const Key('explorationDice')), '3 3 5');
    await tester.pumpAndSettle();
    await tapText(tester, Strings.recordExploration);
    await tester.enterText(find.byKey(const Key('rollField')), '3');
    await tester.pumpAndSettle();
    await tapText(tester, Strings.confirm);
    await tapText(tester, Strings.applyResults);
    await tapText(tester, Strings.sellWyrdstone(1, 40));
    expect(find.text(Strings.wyrdstoneStock(1)), findsOneWidget);
    // Page 5 : la feuille de bande montre le trésor, la malepierre et la réserve.
    await tapText(tester, Strings.next);
    await tapText(tester, Strings.openWarband);
    expect(find.text('400 co'), findsOneWidget);
    expect(find.text(Strings.shards(1)), findsOneWidget);
    expect(find.text(Strings.stashCount(1)), findsOneWidget);
    await goBack(tester);
    await tester.pumpAndSettle();
    await tapText(tester, Strings.next);
    await tapText(tester, Strings.finish);
    await tester.tap(find.widgetWithText(FilledButton, Strings.closeGame).last); // confirmation
    await tester.pumpAndSettle();
    expect(find.text(Strings.closed), findsOneWidget);

    // Après la clôture : rien n'est perdu, ni en base ni dans l'instantané.
    final stored = (await WarbandRepository(db).load('b'))!.state;
    // Début, exploration (ligne à 0 co qui la marque), vente.
    expect(stored.gold.map((g) => g.amount), [360, 0, 40]);
    expect(stored.gold[1].kind, GoldKind.exploration);
    expect(stored.wyrdstone, 1);
    expect(stored.stash.single.item.item, 'dagger');
    final snapshot = (await CampaignRepository(db).snapshotsOf('b')).last.state;
    expect(snapshot, stored);
    await closeApp(tester);
  });

  testWidgets('retours de test : effet d\'une compétence au « ? » de la liste des guerriers', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final day = DateTime(2026, 12, 29);
    await WarbandRepository(db).create(
      'b',
      WarbandState(
        typeId: 'skaven_eshin',
        name: 'Les Griffes',
        startingGold: 500,
        heroes: [
          WarriorState(
            id: 'chef',
            typeId: 'assassin_adept',
            name: 'Skrikk',
            advances: [Advance.skill(date: day, listId: 'combat', skillId: 'strike_to_injure')],
          ),
        ],
      ),
      createdAt: day,
    );
    await pumpApp(tester, db);
    await tapText(tester, 'Les Griffes');
    expect(find.textContaining('Coup précis', findRichText: true), findsOneWidget);
    await tester.tap(find.byTooltip('+1 aux jets de blessure causés au corps à corps'));
    await tester.pumpAndSettle();
    expect(find.text('+1 aux jets de blessure causés au corps à corps'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9)); // fin de l'infobulle
    await closeApp(tester);
  });

  testWidgets('retours de test : règles spéciales des armes au « ? » (feuille et fiche du guerrier)', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final day = DateTime(2026, 12, 30);
    await WarbandRepository(db).create(
      'b',
      const WarbandState(
        typeId: 'skaven_eshin',
        name: 'Les Griffes',
        startingGold: 500,
        heroes: [
          WarriorState(
            id: 'chef',
            typeId: 'assassin_adept',
            name: 'Skrikk',
            equipment: [OwnedItem(item: 'sword')],
          ),
        ],
      ),
      createdAt: day,
    );
    await pumpApp(tester, db);
    await tapText(tester, 'Les Griffes');
    // Feuille de bande : l'objet, avec toutes ses règles au « ? ».
    await tester.tap(
      find.ancestor(of: find.textContaining('Épée', findRichText: true), matching: find.byType(Tooltip)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Parade : Quand l\'adversaire lance pour toucher'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));

    // Fiche du guerrier : chaque règle, avec son « ? ».
    await tapText(tester, 'Skrikk');
    expect(find.textContaining('Parade', findRichText: true), findsOneWidget);
    await tester.tap(
      find.ancestor(of: find.textContaining('Parade', findRichText: true), matching: find.byType(Tooltip)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Parade : Quand l\'adversaire lance pour toucher'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await closeApp(tester);
  });

  testWidgets('retours de test : artefact / objet de quête saisi sur la fiche et dans la réserve', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final day = DateTime(2026, 12, 30);
    await WarbandRepository(db).create(
      'b',
      WarbandState(
        typeId: 'skaven_eshin',
        name: 'Les Griffes',
        startingGold: 500,
        heroes: const [WarriorState(id: 'chef', typeId: 'assassin_adept', name: 'Skrikk')],
        gold: [GoldEntry(date: day, kind: GoldKind.start, amount: 440)],
      ),
      createdAt: day,
    );
    await pumpApp(tester, db);
    await tapText(tester, 'Les Griffes');
    await tapText(tester, 'Skrikk');
    await tapText(tester, Strings.addCustomItem);
    await tester.enterText(find.byKey(const Key('customItemName')), 'Couronne de Némésis');
    await tester.enterText(find.byKey(const Key('customItemNote')), 'Objet de quête de la campagne');
    await tester.pumpAndSettle();
    await tapText(tester, Strings.confirm);
    expect(find.text('Couronne de Némésis'), findsOneWidget);
    expect(find.text('${Strings.customItem} · Objet de quête de la campagne'), findsOneWidget);
    await goBack(tester);
    await tester.pumpAndSettle();
    // Feuille de bande : le nom, et la description au « ? ».
    expect(find.byTooltip('Objet de quête de la campagne'), findsOneWidget);
    final stored = (await WarbandRepository(db).load('b'))!.state;
    expect(stored.heroes.single.equipment.single.name, 'Couronne de Némésis');
    expect(stored.gold.single.amount, 440, reason: 'gratuit');
    await closeApp(tester);
  });

  testWidgets('retours de test : engager un franc-tireur, sa fiche, pas d\'achat d\'équipement', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final day = DateTime(2026, 12, 30);
    await WarbandRepository(db).create(
      'b',
      const WarbandState(
        typeId: 'mercenaires_reikland',
        name: 'Les Loups',
        startingGold: 500,
        heroes: [WarriorState(id: 'chef', typeId: 'captain', name: 'Hans')],
      ),
      createdAt: day,
    );
    await pumpApp(tester, db);
    await tapText(tester, 'Les Loups');
    expect(find.text(Strings.noHiredSword), findsOneWidget);
    await tapText(tester, Strings.hireSword);
    // Les Skavens seuls peuvent engager le Rat-ogre : masqué par défaut.
    expect(find.text('Rat-ogre du clan Skryre'), findsNothing);
    await tapText(tester, 'Garde du corps ogre');
    expect(find.textContaining('Peur'), findsWidgets);
    await tapText(tester, Strings.hire);
    await tester.enterText(find.widgetWithText(TextField, Strings.optionalName), 'Grok');
    await tester.pumpAndSettle();
    expect(find.text('${Strings.total} : ${Strings.co(80)}'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, Strings.hire).last);
    await tester.pumpAndSettle();
    // Retour à la feuille : le franc-tireur, hors des Héros.
    await scrollTo(tester, find.text('Grok'));
    expect(find.text('Grok'), findsOneWidget);
    final stored = (await WarbandRepository(db).load('b'))!.state;
    expect(stored.hiredSwords.single.hirePrice, 80);
    expect(stored.heroes, hasLength(1));
    await tapText(tester, 'Grok');
    expect(find.text(Strings.hiredSword), findsWidgets);
    expect(find.text(Strings.buyEquipment), findsNothing);
    await scrollTo(tester, find.text(Strings.hiredBy));
    expect(find.text('Toute bande sauf Skavens.'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('retours de test : entretien d\'un franc-tireur après la partie', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final day = DateTime(2026, 12, 30);
    await WarbandRepository(db).create(
      'b',
      WarbandState(
        typeId: 'mercenaires_reikland',
        name: 'Les Loups',
        startingGold: 500,
        heroes: const [WarriorState(id: 'chef', typeId: 'captain', name: 'Hans')],
        hiredSwords: const [WarriorState(id: 'o', typeId: 'ogre_bodyguard', name: 'Grok', hirePrice: 80)],
        gold: [GoldEntry(date: day, kind: GoldKind.start, amount: 100)],
      ),
      createdAt: day,
    );
    final campaigns = CampaignRepository(db);
    await campaigns.create(Campaign(id: 'c', name: 'Hiver', startDate: day), ['b']);
    await campaigns.recordGame(
      CampaignGame(id: 'g', campaignId: 'c', number: 1, date: day, warbandIds: const ['b']),
      const [],
    );
    await pumpApp(tester, db);
    await tapText(tester, 'Les Loups');
    await tapText(tester, Strings.openPostBattle);
    // Le franc-tireur est proposé aux blessures (D6 comme un homme de main).
    expect(find.text('Grok'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text(Strings.next));
      await tester.pumpAndSettle();
    }
    expect(find.text(Strings.upkeepTitle), findsOneWidget);
    expect(find.text('${Strings.upkeepTitle} : ${Strings.co(30)}'), findsOneWidget);
    await tapText(tester, Strings.payUpkeep);
    await tester.tap(find.widgetWithText(FilledButton, Strings.payUpkeep).last);
    await tester.pumpAndSettle();
    expect(find.text(Strings.noUpkeepDue), findsOneWidget);
    final stored = (await WarbandRepository(db).load('b'))!.state;
    expect(stored.gold.last.kind, GoldKind.upkeep);
    expect(stored.gold.last.amount, -30);
    expect(stored.gold.last.gameId, 'g');
    await closeApp(tester);
  });

  testWidgets('retours de test : accueil, « Reprendre » et thème clair ou sombre', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final day = DateTime(2026, 12, 30);
    await WarbandRepository(db).create(
      'b',
      const WarbandState(typeId: 'skaven_eshin', name: 'Les Griffes', startingGold: 500),
      createdAt: day,
    );
    final settings = MemorySettingsStore(const AppSettings(lastWarbandId: 'b'));
    await pumpApp(tester, db, settings: settings, home: true);
    expect(find.text(Strings.appTitle), findsOneWidget);
    expect(find.text(Strings.disclaimer), findsOneWidget);
    MaterialApp app() => tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app().themeMode, ThemeMode.dark, reason: 'sombre par défaut');

    // Thème clair choisi : appliqué et gardé.
    await tapText(tester, Strings.themeLight);
    expect(app().themeMode, ThemeMode.light);
    expect(settings.settings.themeMode, ThemeMode.light);

    // « Reprendre » : la dernière bande ouverte.
    await scrollTo(tester, find.text(Strings.resume));
    await tapText(tester, Strings.resume);
    expect(find.text('Les Griffes'), findsWidgets);
    await goBack(tester);
    await tester.pumpAndSettle();

    // Accès rapide aux bandes.
    await tapText(tester, Strings.myWarbands);
    expect(find.widgetWithText(AppBar, Strings.myWarbands), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('retours de test : l\'accueil propose de reprendre la partie en cours', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final day = DateTime(2026, 12, 30);
    await WarbandRepository(db).create(
      'b',
      const WarbandState(typeId: 'skaven_eshin', name: 'Les Griffes', startingGold: 500),
      createdAt: day,
    );
    final campaigns = CampaignRepository(db);
    await campaigns.create(Campaign(id: 'c', name: 'Hiver', startDate: day), ['b']);
    await campaigns.recordGame(
      CampaignGame(id: 'g', campaignId: 'c', number: 1, date: day, warbandIds: const ['b']),
      const [],
    );
    await pumpApp(tester, db, home: true);
    expect(find.text(Strings.resumeGame('Hiver', 1)), findsOneWidget);
    await tapText(tester, Strings.resumeGame('Hiver', 1));
    expect(find.text(Strings.closeGame), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('lot D : campagne partagée vue par un joueur, bande adverse en lecture seule', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final day = DateTime(2026, 12, 30);
    await WarbandRepository(db).create(
      'm',
      const WarbandState(typeId: 'skaven_eshin', name: 'Les Griffes', startingGold: 500),
      createdAt: day,
    );
    await SharedCampaignRepository(db).apply(
      SyncBundle(
        version: 4,
        campaign: Campaign(id: 'c', name: 'Soirée', startDate: day),
        games: [
          CampaignGame(
            id: 'g',
            campaignId: 'c',
            number: 1,
            date: day,
            warbandIds: const ['h', 'm'],
            reported: const ['h'],
          ),
        ],
        snapshots: const [],
        warbands: [
          SharedWarband(
            id: 'h',
            owner: 'Alice',
            ownerDevice: 'autre',
            createdAt: day,
            state: const WarbandState(typeId: 'mercenaires_reikland', name: 'Les Loups', startingGold: 500),
          ),
          SharedWarband(
            id: 'm',
            owner: 'Bruno',
            ownerDevice: 'moi',
            createdAt: day,
            state: const WarbandState(typeId: 'skaven_eshin', name: 'Les Griffes', startingGold: 500),
          ),
        ],
      ),
      deviceId: 'moi',
      hostAddress: '192.168.1.20:47474',
      shareCode: '123456',
    );
    await pumpApp(tester, db);
    // La bande reçue n'est pas dans l'onglet Bandes.
    expect(find.text('Les Griffes'), findsOneWidget);
    expect(find.text('Les Loups'), findsNothing);

    await tapText(tester, Strings.campaigns);
    await tapText(tester, 'Soirée');
    expect(find.text(Strings.shareMember), findsOneWidget);
    expect(find.textContaining(Strings.ownedBy('Alice')), findsOneWidget);

    // Partie : l'organisateur clôture ; la bande adverse a rendu son après-partie.
    await tapText(tester, '${Strings.gameNumber(1)} ${Strings.inProgress}');
    expect(find.text(Strings.hostCloses), findsOneWidget);
    expect(find.text(Strings.closeGame), findsNothing);
    expect(find.textContaining(Strings.reportDone), findsOneWidget);
    expect(find.text(Strings.sendWarband), findsOneWidget);

    // Bande adverse : lecture seule, sans action de modification.
    await tapText(tester, 'Les Loups');
    expect(find.text(Strings.ownedBy('Alice')), findsOneWidget);
    expect(find.byTooltip(Strings.warbandHistory), findsNothing);
    await closeApp(tester);
  });

  testWidgets('lot D : rejoindre une campagne, bouton actif une fois tout saisi', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await WarbandRepository(db)
        .create('m', const WarbandState(typeId: 'skaven_eshin', name: 'Les Griffes', startingGold: 500));
    await pumpApp(tester, db);
    await tapText(tester, Strings.campaigns);
    await tester.tap(find.byTooltip(Strings.joinCampaign));
    await tester.pumpAndSettle();
    ButtonStyleButton button() => tester.widget<ButtonStyleButton>(find.byKey(const Key('joinButton')));
    expect(button().onPressed, isNull);
    await tester.enterText(find.byKey(const Key('hostAddress')), '192.168.1.20:47474');
    await tester.enterText(find.byKey(const Key('shareCode')), '123456');
    await tester.pump();
    expect(button().onPressed, isNull);
    await tapText(tester, 'Les Griffes');
    expect(button().onPressed, isNotNull);
    await closeApp(tester);
  });

  testWidgets('retours de test : supprimer une bande par appui long ou par le menu de la feuille', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final day = DateTime(2026, 12, 30);
    await WarbandRepository(db).create(
      'a',
      const WarbandState(typeId: 'skaven_eshin', name: 'Les Griffes', startingGold: 500),
      createdAt: day,
    );
    await WarbandRepository(db).create(
      'b',
      const WarbandState(typeId: 'mercenaires_reikland', name: 'Les Loups', startingGold: 500),
      createdAt: day,
    );
    await CampaignRepository(db).create(Campaign(id: 'c', name: 'Hiver', startDate: day), ['b']);
    await pumpApp(tester, db);

    // Appui long sur la liste : toujours possible.
    await tester.longPress(find.text('Les Griffes'));
    await tester.pumpAndSettle();
    expect(find.text(Strings.deleteWarbandConfirm('Les Griffes')), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, Strings.deleteWarband));
    await tester.pumpAndSettle();
    expect(find.text('Les Griffes'), findsNothing);

    // Menu de la feuille : la confirmation prévient pour la campagne.
    await tapText(tester, 'Les Loups');
    await tester.tap(find.byKey(const Key('warbandMenu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.deleteWarband));
    await tester.pumpAndSettle();
    expect(find.text(Strings.deleteWarbandConfirm('Les Loups', campaign: 'Hiver')), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, Strings.deleteWarband));
    await tester.pumpAndSettle();
    expect(find.text('Les Loups'), findsNothing);
    expect(find.text(Strings.noWarband), findsOneWidget);
    await closeApp(tester);
  });
}
