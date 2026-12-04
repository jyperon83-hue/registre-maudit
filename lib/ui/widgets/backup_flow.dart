import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/backup/backup_file.dart';
import '../../l10n/strings.dart';
import '../state/export.dart';
import 'dialogs.dart';

/// Importer une sauvegarde (F19) : choix du fichier, contrôle, résumé à
/// confirmer, puis enregistrement. Une bande ou une campagne déjà présente
/// est importée comme copie, sans toucher à l'original.
Future<void> importBackup(BuildContext context, WidgetRef ref) async {
  final actions = ref.read(exportActionsProvider);
  final ImportPreview? preview;
  try {
    preview = await actions.pickImport();
  } on BackupException catch (e) {
    if (context.mounted) await showMessage(context, title: Strings.importFailed, message: e.message);
    return;
  }
  if (preview == null || !context.mounted) return;
  final file = preview.file;
  final ok = await confirmAction(
    context,
    title: Strings.importTitle(file.kind.label),
    message: Strings.importSummary(
      title: file.title,
      warbands: file.warbands.length,
      games: file.games.length,
      snapshots: file.snapshots.length,
      campaign: file.kind == BackupKind.campaign,
      asCopy: preview.asCopy,
    ),
    confirmLabel: Strings.importAction,
  );
  if (!ok || !context.mounted) return;
  final done = await actions.import(preview);
  if (context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(Strings.imported(done.title))));
  }
}

/// Lance un export ; une erreur (fichier impossible à partager…) est
/// affichée au lieu d'être perdue.
Future<void> runExport(BuildContext context, Future<void> Function() export) async {
  try {
    await export();
  } catch (e) {
    if (context.mounted) await showMessage(context, title: Strings.exportFailed, message: '$e');
  }
}
