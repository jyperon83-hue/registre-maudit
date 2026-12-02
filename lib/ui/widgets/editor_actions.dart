import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/engine/creation_actions.dart';
import '../../l10n/strings.dart';
import '../state/warband_editor.dart';
import 'dialogs.dart';

/// Applique une action à la bande, puis affiche soit le refus, soit un
/// message avec « Annuler » (annuler la dernière opération).
Future<bool> runAction(
  BuildContext context,
  WidgetRef ref,
  String warbandId,
  CreationAction action,
  String label,
) async {
  final editor = ref.read(warbandEditorProvider(warbandId).notifier);
  final violations = await editor.apply(action, label);
  if (!context.mounted) return violations.isEmpty;
  if (violations.isNotEmpty) {
    showRuleErrors(context, violations);
    return false;
  }
  showUndoSnack(context, ref, warbandId, label);
  return true;
}

void showUndoSnack(BuildContext context, WidgetRef ref, String warbandId, String label) {
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(label),
        action: SnackBarAction(
          label: Strings.undo,
          onPressed: () => ref.read(warbandEditorProvider(warbandId).notifier).undo(),
        ),
      ),
    );
}
