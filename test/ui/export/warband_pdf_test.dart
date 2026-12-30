// Critère d'acceptation du lot L5 (SPEC §6) : la feuille de bande en PDF est
// lisible sur une page A4 (F18).

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/rules/rules_loader.dart';
import 'package:mordheim_app/domain/engine/progression_engine.dart';
import 'package:mordheim_app/domain/models/rules/rules_catalog.dart';
import 'package:mordheim_app/domain/models/rules/stat.dart';
import 'package:mordheim_app/domain/models/rules/warband_def.dart';
import 'package:mordheim_app/domain/models/warband/advance.dart';
import 'package:mordheim_app/domain/models/warband/warband_state.dart';
import 'package:mordheim_app/ui/export/warband_pdf.dart';
import 'package:pdf/pdf.dart';

import '../../support/rules_sources.dart';

late RulesCatalog catalog;
late PdfFonts fonts;
final day = DateTime(2026, 12, 4);

/// Bande la plus chargée possible pour sa liste : 6 Héros (types répétés
/// jusqu'à 6), chacun avec 4 objets, 4 compétences, ses sorts, des gains ; des
/// groupes de 5 hommes de main jusqu'à l'effectif maximum, tous équipés.
/// Les limites de recrutement ne sont pas contrôlées : seule la mise en page
/// compte ici.
WarbandState fullWarband(WarbandDef def) {
  final progression = ProgressionEngine(catalog);
  List<OwnedItem> items(WarriorDef type) => [
    for (final e in def.equipmentLists[type.equipmentList]?.items.take(4) ?? const <Never>[]) OwnedItem(item: e.item),
  ];
  var state = WarbandState(typeId: def.id, name: 'Les Rôdeurs de la Porte Est', startingGold: def.startingGold);
  final heroes = <WarriorState>[];
  for (var i = 0; heroes.length < 6; i++) {
    final type = def.heroes[i % def.heroes.length];
    heroes.add(WarriorState(id: 'h$i', typeId: type.id, name: 'Héros numéro $i dit le Long', equipment: items(type)));
  }
  state = state.copyWith(heroes: heroes);
  // Compétences, sorts et gains, choisis dans les listes autorisées.
  state = state.copyWith(
    heroes: [
      for (final h in state.heroes)
        h.copyWith(
          advances: [
            Advance.experience(date: day, xp: 12),
            Advance.stat(date: day, stat: Stat.a, value: 1),
            Advance.stat(date: day, stat: Stat.ws, value: 1),
            for (final listId in progression.allowedSkillLists(state, h).take(2))
              for (final skill in catalog.skillList(def, listId)!.skills.take(2))
                Advance.skill(date: day, skillId: skill.id, listId: listId),
            if (progression.spellList(state, h) case final list?)
              for (final spell in list.spells.take(3)) Advance.spell(date: day, spellId: spell.id),
          ],
        ),
    ],
  );
  final henchmen = <WarriorState>[];
  var models = 6;
  for (var i = 0; models < def.maxWarriors; i++) {
    final type = def.henchmen[i % def.henchmen.length];
    final size = (def.maxWarriors - models).clamp(1, 5);
    henchmen.add(
      WarriorState(
        id: 'g$i',
        typeId: type.id,
        name: 'Groupe $i',
        size: size,
        equipment: items(type),
        advances: [Advance.experience(date: day, xp: 4)],
      ),
    );
    models += size;
  }
  // Deux francs-tireurs que la bande peut engager (lot B).
  final hired = catalog.hiredSwordsFor(def).take(2);
  return state.copyWith(
    henchmen: henchmen,
    hiredSwords: [
      for (final (i, h) in hired.indexed)
        WarriorState(
          id: 'f$i',
          typeId: h.id,
          name: 'Franc-tireur $i',
          hirePrice: h.hireCost,
          advances: [Advance.experience(date: day, xp: 5)],
        ),
    ],
  );
}

Future<int> pageCount(WarbandSheet sheet) async {
  final doc = buildWarbandDocument(catalog, fonts, sheet, generatedAt: day);
  await doc.save();
  return doc.document.pdfPageList.pages.length;
}

void main() {
  setUpAll(() async {
    catalog = await RulesLoader(MemoryRulesSource.real()).load();
    ByteData font(String path) => ByteData.sublistView(File(path).readAsBytesSync());
    fonts = PdfFonts(regular: font(PdfFonts.regularAsset), bold: font(PdfFonts.boldAsset));
  });

  test('chaque bande remplie au maximum tient sur une page A4', () async {
    expect(catalog.warbands, hasLength(v1Warbands.length + grade1bWarbands.length + extraWarbands.length));
    for (final def in catalog.warbands) {
      final sheet = WarbandSheet(state: fullWarband(def), date: day, campaignName: 'Campagne d\'hiver');
      expect(await pageCount(sheet), 1, reason: def.id);
      final doc = buildWarbandDocument(catalog, fonts, sheet, generatedAt: day);
      final bytes = await doc.save();
      final page = doc.document.pdfPageList.pages.single;
      expect(page.pageFormat.width, closeTo(PdfPageFormat.a4.width, 0.1), reason: def.id);
      expect(page.pageFormat.height, closeTo(PdfPageFormat.a4.height, 0.1), reason: def.id);
      // Fichiers à ouvrir pour relire la mise en page : PDF_OUT=dossier.
      if (Platform.environment['PDF_OUT'] case final dir?) {
        File('$dir/${def.id}.pdf').writeAsBytesSync(bytes);
      }
    }
  });

  test('instantané : valeur enregistrée et partie dans le nom du fichier', () async {
    final def = catalog.warband('skaven_eshin')!;
    final sheet = WarbandSheet(state: fullWarband(def), date: day, rating: 123, gameNumber: 2);
    expect(await pageCount(sheet), 1);
    expect(warbandPdfName(sheet), 'les-rodeurs-de-la-porte-est-partie-2.pdf');
    expect(warbandPdfName(WarbandSheet(state: sheet.state, date: day, gameNumber: 0)), endsWith('-creation.pdf'));
    expect(
      warbandPdfName(
        WarbandSheet(
          state: sheet.state.copyWith(name: '🐀'),
          date: day,
        ),
      ),
      'bande.pdf',
    );
  });

  test('caractères hors de la police remplacés ; le français est couvert', () async {
    expect(fonts.safe('Œuvre « l’Été » – Sœurs'), 'Œuvre « l’Été » – Sœurs');
    expect(fonts.safe('Rats 🐀 渋谷'), 'Rats ? ??');
    final def = catalog.warband('skaven_eshin')!;
    final state = fullWarband(def).copyWith(name: 'Œuvre « l’Été » – 🐀 渋谷');
    expect(await pageCount(WarbandSheet(state: state, date: day)), 1);
  });

  test('bande vide : une page', () async {
    final def = catalog.warband('horde_orque')!;
    final state = WarbandState(typeId: def.id, name: 'Vide', startingGold: 500);
    expect(await pageCount(WarbandSheet(state: state, date: day)), 1);
  });
}
