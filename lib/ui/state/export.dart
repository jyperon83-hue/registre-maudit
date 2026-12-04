// Export de la feuille de bande en PDF (F18), sauvegarde et restauration en
// JSON (F19).

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/backup/backup_file.dart';
import '../../data/db/backup_repository.dart';
import '../../data/db/db_providers.dart';
import '../../data/ids.dart';
import '../../data/rules/rules_providers.dart';
import '../../l10n/strings.dart';
import '../export/warband_pdf.dart';

/// Accès aux fichiers du téléphone : partager un fichier produit par
/// l'application, en choisir un à importer. Remplacé dans les tests.
abstract class FileGateway {
  Future<void> share(Uint8List bytes, {required String fileName, required String mimeType});

  /// Contenu du fichier choisi par le joueur ; `null` s'il annule.
  Future<Uint8List?> pick();
}

/// Partage par la feuille de partage du système (enregistrer dans Fichiers,
/// envoyer par message ou e-mail, imprimer…), choix par le sélecteur de
/// fichiers du système. Paquets compatibles Android et iOS (SPEC §5).
class PlatformFileGateway implements FileGateway {
  const PlatformFileGateway();

  @override
  Future<void> share(Uint8List bytes, {required String fileName, required String mimeType}) async {
    if (mimeType == pdfMimeType) {
      await Printing.sharePdf(bytes: bytes, filename: fileName);
    } else {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: mimeType, name: fileName)],
          fileNameOverrides: [fileName],
        ),
      );
    }
  }

  @override
  Future<Uint8List?> pick() async {
    // Tous types de fichiers : selon l'application qui l'a reçu, un fichier
    // JSON n'est pas toujours reconnu comme tel. Le contenu est contrôlé à la
    // lecture.
    final file = await FilePicker.pickFile(dialogTitle: Strings.importFile);
    return file?.readAsBytes();
  }
}

const pdfMimeType = 'application/pdf';
const jsonMimeType = 'application/json';

final fileGatewayProvider = Provider<FileGateway>((ref) => const PlatformFileGateway());

/// Police du PDF, lue une fois dans les assets.
final pdfFontsProvider = FutureProvider<PdfFonts>(
  (ref) async =>
      PdfFonts(regular: await rootBundle.load(PdfFonts.regularAsset), bold: await rootBundle.load(PdfFonts.boldAsset)),
);

final backupRepositoryProvider = Provider<BackupRepository>((ref) => BackupRepository(ref.watch(databaseProvider)));

/// Fichier de sauvegarde lu et contrôlé, prêt à importer.
class ImportPreview {
  const ImportPreview({required this.file, required this.asCopy});
  final BackupFile file;

  /// Une partie du contenu existe déjà sur ce téléphone : le fichier sera
  /// importé comme copie, avec de nouveaux ids et des noms suffixés.
  final bool asCopy;
}

final exportActionsProvider = Provider<ExportActions>(ExportActions.new);

class ExportActions {
  ExportActions(this.ref);
  final Ref ref;

  FileGateway get _files => ref.read(fileGatewayProvider);
  BackupRepository get _backup => ref.read(backupRepositoryProvider);

  /// Partage la feuille de bande en PDF (F18).
  Future<void> sharePdf(WarbandSheet sheet) async {
    final catalog = ref.read(rulesCatalogProvider).requireValue;
    final fonts = await ref.read(pdfFontsProvider.future);
    final bytes = await buildWarbandPdf(catalog, fonts, sheet);
    await _files.share(bytes, fileName: warbandPdfName(sheet), mimeType: pdfMimeType);
  }

  /// Partage la sauvegarde d'une bande (F19).
  Future<void> exportWarband(String warbandId) async {
    final file = await _backup.exportWarband(warbandId);
    await _share(file, 'bande-${fileSlug(file.title)}.json');
  }

  /// Partage la sauvegarde d'une campagne complète (F19).
  Future<void> exportCampaign(String campaignId) async {
    final file = await _backup.exportCampaign(campaignId);
    await _share(file, 'campagne-${fileSlug(file.title)}.json');
  }

  Future<void> _share(BackupFile file, String name) =>
      _files.share(Uint8List.fromList(utf8.encode(file.encode())), fileName: name, mimeType: jsonMimeType);

  /// Fait choisir un fichier au joueur et le contrôle. `null` s'il annule ;
  /// [BackupException] si le fichier est illisible, incohérent ou utilise
  /// des types inconnus des règles installées.
  Future<ImportPreview?> pickImport() async {
    final bytes = await _files.pick();
    if (bytes == null) return null;
    final String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      throw const BackupException('Ce fichier n\'est pas un fichier texte JSON.');
    }
    return preview(text);
  }

  /// Contrôle le texte d'un fichier de sauvegarde.
  Future<ImportPreview> preview(String text) async {
    final file = BackupFile.decode(text);
    final unknown = file.unknownRules(ref.read(rulesCatalogProvider).requireValue);
    if (unknown.isNotEmpty) throw BackupException(unknown.join('\n'));
    return ImportPreview(file: file, asCopy: await _backup.conflicts(file));
  }

  /// Importe le fichier ; renvoie ce qui a été enregistré (avec les ids et
  /// noms de la copie le cas échéant).
  Future<BackupFile> import(ImportPreview preview) async {
    final file = preview.asCopy ? preview.file.withNewIds(newId, suffix: Strings.copySuffix) : preview.file;
    await _backup.import(file);
    return file;
  }
}
