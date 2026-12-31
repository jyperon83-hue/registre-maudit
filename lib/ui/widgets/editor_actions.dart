import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/engine/creation_actions.dart';
import '../../domain/engine/creation_engine.dart';
import '../../domain/engine/progression_actions.dart';
import '../../domain/engine/rule_violation.dart';
import '../../domain/models/warband/warband_state.dart';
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
  return _report(context, ref, warbandId, violations, label);
}

/// Enregistre une saisie de progression, avec « Annuler ».
Future<bool> runProgression(
  BuildContext context,
  WidgetRef ref,
  String warbandId,
  ProgressionAction action,
  String label,
) async {
  final editor = ref.read(warbandEditorProvider(warbandId).notifier);
  final violations = await editor.progress(action, label);
  if (!context.mounted) return violations.isEmpty;
  return _report(context, ref, warbandId, violations, label);
}

/// Enregistre une étape d'après-partie (V2-4), avec « Annuler ».
Future<bool> runStep(
  BuildContext context,
  WidgetRef ref,
  String warbandId,
  EngineResult Function(WarbandState) step,
  String label,
) async {
  final editor = ref.read(warbandEditorProvider(warbandId).notifier);
  final violations = await editor.runStep(step, label);
  if (!context.mounted) return violations.isEmpty;
  return _report(context, ref, warbandId, violations, label);
}

bool _report(BuildContext context, WidgetRef ref, String warbandId, List<RuleViolation> violations, String label) {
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
        // Avec un bouton, Flutter laisse sinon le message affiché sans limite.
        persist: false,
        action: SnackBarAction(
          label: Strings.undo,
          onPressed: () => ref.read(warbandEditorProvider(warbandId).notifier).undo(),
        ),
      ),
    );
}
