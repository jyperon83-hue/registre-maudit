// Export de la feuille de bande en PDF (F18) : une page A4 avec les Héros et
// les groupes d'hommes de main, à l'état courant ou après une partie (F16).
//
// Seuls des noms, profils et valeurs chiffrées des règles sont repris, sans
// texte d'ambiance (SPEC §5.5).

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../widgets/item_rules.dart';
import '../../domain/engine/creation_engine.dart';
import '../../domain/engine/progression_engine.dart';
import '../../domain/models/rules/rules_catalog.dart';
import '../../domain/models/rules/stat.dart';
import '../../domain/models/rules/warband_def.dart';
import '../../domain/models/warband/warband_state.dart';
import '../../l10n/strings.dart';
import '../widgets/advance_text.dart';

/// Police du PDF : Roboto (licence Apache 2.0, assets/fonts/), qui couvre
/// le français (œ, ’, «  ») contrairement aux polices standard du PDF.
class PdfFonts {
  PdfFonts({required ByteData regular, required ByteData bold})
    : regular = pw.Font.ttf(regular),
      bold = pw.Font.ttf(bold),
      _runes = TtfParser(regular).charToGlyphIndexMap.keys.toSet();

  /// Emplacement des fichiers de police dans les assets.
  static const regularAsset = 'assets/fonts/Roboto-Regular.ttf';
  static const boldAsset = 'assets/fonts/Roboto-Bold.ttf';

  final pw.Font regular;
  final pw.Font bold;
  final Set<int> _runes;

  /// [s] sans les caractères absents de la police (emoji, idéogrammes…),
  /// remplacés par « ? ».
  String safe(String s) => String.fromCharCodes(s.runes.map((r) => _runes.contains(r) || r == 0x0A ? r : 0x3F));
}

/// Ce que montre la feuille : un état de la bande et son contexte.
class WarbandSheet {
  const WarbandSheet({required this.state, required this.date, this.rating, this.campaignName, this.gameNumber});

  final WarbandState state;

  /// Date de l'état montré : celle de l'instantané, ou aujourd'hui.
  final DateTime date;

  /// Valeur de bande enregistrée avec l'instantané ; calculée sinon.
  final int? rating;
  final String? campaignName;

  /// Partie après laquelle l'instantané a été pris (0 = création) ; `null`
  /// pour l'état courant.
  final int? gameNumber;
}

/// Nom du fichier PDF, sans caractère gênant.
String warbandPdfName(WarbandSheet sheet) {
  final suffix = switch (sheet.gameNumber) {
    null => '',
    0 => '-creation',
    final n => '-partie-$n',
  };
  return '${fileSlug(sheet.state.name)}$suffix.pdf';
}

/// Version d'un nom utilisable dans un nom de fichier.
String fileSlug(String name) {
  const accents = {'à': 'a', 'â': 'a', 'ä': 'a', 'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'î': 'i'};
  const more = {'ï': 'i', 'ô': 'o', 'ö': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ÿ': 'y', 'œ': 'oe', 'æ': 'ae'};
  final lower = name.toLowerCase().split('').map((c) => accents[c] ?? more[c] ?? c).join();
  final slug = lower.replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return slug.isEmpty ? 'bande' : slug;
}

/// Feuille de bande en PDF. [generatedAt] est imprimé en pied de page.
Future<Uint8List> buildWarbandPdf(RulesCatalog catalog, PdfFonts fonts, WarbandSheet sheet, {DateTime? generatedAt}) =>
    buildWarbandDocument(catalog, fonts, sheet, generatedAt: generatedAt).save();

/// Document PDF de la feuille de bande (une page A4 visée).
pw.Document buildWarbandDocument(RulesCatalog catalog, PdfFonts fonts, WarbandSheet sheet, {DateTime? generatedAt}) {
  final creation = CreationEngine(catalog);
  final progression = ProgressionEngine(catalog);
  final state = sheet.state;
  final def = catalog.warband(state.typeId)!;

  const base = 7.5;
  final small = pw.TextStyle(fontSize: base - 1, color: PdfColors.grey700);
  final bold = pw.TextStyle(fontSize: base, fontWeight: pw.FontWeight.bold);
  final gridColor = PdfColors.grey500;
  var overMaximum = false;

  pw.Widget text(String s, {pw.TextStyle? style, pw.TextAlign? align}) => pw.Text(
    fonts.safe(s),
    style: style ?? const pw.TextStyle(fontSize: base),
    textAlign: align,
  );

  pw.Widget cell(pw.Widget child, {bool center = false}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 2.5, vertical: 2),
    child: center ? pw.Center(child: child) : child,
  );

  // Profil courant : profil de base + gains saisis (SPEC §5.4). En gras une
  // caractéristique améliorée ; un astérisque au-delà du maximum racial
  // (avertissement non bloquant, SPEC §2.3).
  List<pw.Widget> profileCells(WarriorState w, WarriorDef type) {
    final gains = w.statGains;
    final over = progression.statsOverMaximum(state, w);
    overMaximum |= over.isNotEmpty;
    return [
      for (final s in Stat.values)
        cell(
          text(
            '${progression.currentStat(state, w, s) ?? (gains[s] == null ? type.profile.display(s) : '${type.profile.display(s)}+${gains[s]}')}'
            '${over.contains(s) ? '*' : ''}',
            style: (gains[s] ?? 0) != 0 ? bold : null,
            align: pw.TextAlign.center,
          ),
          center: true,
        ),
    ];
  }

  String equipment(WarriorDef type, WarriorState w) {
    // Franc-tireur : équipement fourni par sa fiche, plus ses objets libres.
    if (catalog.hiredSwords[type.id] case final hs? when state.isHiredSword(w.id)) {
      return [
        for (final id in hs.equipment) catalog.equipment[id]?.name ?? id,
        for (final o in w.equipment) itemLabel(catalog, o),
      ].join(', ');
    }
    if (type.equipmentList == null && w.equipment.isEmpty) return Strings.noEquipmentAllowed;
    return [for (final o in w.equipment) itemLabel(catalog, o)].join(', ');
  }

  /// Compétences, sorts, options et règles spéciales (noms seulement).
  pw.Widget rules(WarriorDef type, WarriorState w) {
    final lines = <(String, String)>[
      if (w.skills.isNotEmpty)
        (Strings.skills, w.skills.map((s) => skillName(catalog, def, s.listId, s.skillId)).join(', ')),
      if (w.spells.isNotEmpty)
        (
          Strings.spells,
          w.spells
              .map(
                (s) =>
                    progression.spellList(state, w)?.spells.where((x) => x.id == s.spellId).firstOrNull?.name ??
                    spellName(catalog, type, s.spellId),
              )
              .join(', '),
        ),
      if (type.options case final opts? when w.options.isNotEmpty)
        (
          def.purchasableOptions[opts.list]?.name ?? Strings.options,
          w.options
              .map((id) => def.purchasableOptions[opts.list]?.items.where((o) => o.id == id).firstOrNull?.name ?? id)
              .join(', '),
        ),
      if (type.specialRules.isNotEmpty) (Strings.specialRules, type.specialRules.map((r) => r.name).join(', ')),
    ];
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        for (final (label, value) in lines)
          pw.RichText(
            text: pw.TextSpan(
              style: const pw.TextStyle(fontSize: base),
              children: [
                pw.TextSpan(text: fonts.safe('$label : '), style: bold),
                pw.TextSpan(text: fonts.safe(value)),
              ],
            ),
          ),
      ],
    );
  }

  pw.Widget table(String title, List<WarriorState> warriors, {required bool heroes}) {
    final header = [
      cell(text(title, style: bold)),
      for (final s in Stat.values) cell(text(s.label, style: bold), center: true),
      cell(text('XP', style: bold), center: true),
      cell(text(Strings.equipment, style: bold)),
      cell(text('${Strings.skills}, ${Strings.specialRules.toLowerCase()}', style: bold)),
    ];
    return pw.Table(
      border: pw.TableBorder.all(color: gridColor, width: 0.5),
      columnWidths: {
        0: const pw.FixedColumnWidth(96),
        for (var i = 1; i <= Stat.values.length; i++) i: const pw.FixedColumnWidth(16),
        Stat.values.length + 1: const pw.FixedColumnWidth(20),
        Stat.values.length + 2: const pw.FlexColumnWidth(4),
        Stat.values.length + 3: const pw.FlexColumnWidth(5),
      },
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: header,
        ),
        if (warriors.isEmpty)
          pw.TableRow(children: [cell(text('-')), for (var i = 0; i < Stat.values.length + 3; i++) cell(text(''))]),
        for (final w in warriors)
          if (def.warrior(w.typeId) case final type?)
            pw.TableRow(
              verticalAlignment: pw.TableCellVerticalAlignment.top,
              children: [
                cell(
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      text(
                        [if (w.name.isNotEmpty) w.name else type.name, if (!heroes) '× ${w.activeSize}'].join(' '),
                        style: bold,
                      ),
                      if (w.name.isNotEmpty) text(type.name, style: small),
                      if (heroes && type.isLeader) text('Chef', style: small),
                      if (w.promotion != null) text(Strings.promotedHero, style: small),
                    ],
                  ),
                ),
                ...profileCells(w, type),
                cell(text(type.gainsXp ? '${w.totalXp}' : '-', align: pw.TextAlign.center), center: true),
                cell(text(equipment(type, w))),
                cell(rules(type, w)),
              ],
            ),
      ],
    );
  }

  final when = switch (sheet.gameNumber) {
    null => 'État au ${Strings.date(sheet.date)}',
    final n => '${Strings.snapshotTitle(n)} (${Strings.date(sheet.date)})',
  };
  pw.Widget figure(String label, String value) => pw.Padding(
    padding: const pw.EdgeInsets.only(right: 18),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        text(label, style: small),
        text(
          value,
          style: pw.TextStyle(fontSize: base + 3, fontWeight: pw.FontWeight.bold),
        ),
      ],
    ),
  );

  final doc = pw.Document(
    title: state.name,
    creator: Strings.appTitle,
    theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
  );
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      footer: (context) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          text(Strings.disclaimer, style: small),
          text('${Strings.appTitle} · ${Strings.date(generatedAt ?? DateTime.now())}', style: small),
        ],
      ),
      build: (context) => [
        text(state.name, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 2),
        text(
          [def.name, if (sheet.campaignName case final c?) '${Strings.campaign} : $c', when].join(' · '),
          style: const pw.TextStyle(fontSize: base + 1),
        ),
        pw.SizedBox(height: 8),
        pw.Row(
          children: [
            figure(Strings.rating, '${sheet.rating ?? creation.rating(state)}'),
            figure(Strings.treasury, Strings.co(creation.treasury(state))),
            figure(Strings.models, '${creation.modelCount(state)} / ${creation.maxWarriors(state)}'),
            figure(Strings.totalXp, '${state.totalXp}'),
            if (state.wyrdstone > 0) figure(Strings.wyrdstone, Strings.shards(state.wyrdstone)),
            if (state.stash.isNotEmpty) figure(Strings.stash, Strings.stashCount(state.stash.length)),
          ],
        ),
        pw.SizedBox(height: 10),
        // La feuille montre la bande en jeu : sans les morts ni les renvoyés.
        table(Strings.heroes, state.activeHeroes, heroes: true),
        pw.SizedBox(height: 10),
        table(Strings.henchmen, state.henchmen.where((w) => !w.isRetired).toList(), heroes: false),
        if (state.activeHiredSwords.isNotEmpty) ...[
          pw.SizedBox(height: 10),
          table(Strings.hiredSwords, state.activeHiredSwords, heroes: true),
        ],
        pw.SizedBox(height: 6),
        text(
          'Profil courant : profil de base + gains saisis (en gras).'
          '${overMaximum ? ' * : au-delà du maximum racial.' : ''}',
          style: small,
        ),
      ],
    ),
  );
  return doc;
}
