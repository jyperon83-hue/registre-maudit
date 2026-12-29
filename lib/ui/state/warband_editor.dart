// Édition d'une bande : applique les actions du moteur, enregistre chaque
// changement et garde l'historique pour « annuler la dernière opération »
// (SPEC §4, règles d'ergonomie).

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/db_providers.dart';
import '../../data/rules/rules_providers.dart';
import '../../domain/engine/creation_actions.dart';
import '../../domain/engine/creation_engine.dart';
import '../../domain/engine/progression_actions.dart';
import '../../domain/engine/post_battle_engine.dart';
import '../../domain/engine/progression_engine.dart';
import '../../domain/engine/rule_violation.dart';
import '../../domain/models/warband/warband_state.dart';
import 'campaigns.dart';

/// Moteur de création. À n'utiliser qu'une fois les règles chargées (l'écran
/// d'accueil attend leur chargement).
final creationEngineProvider = Provider<CreationEngine>(
  (ref) => CreationEngine(ref.watch(rulesCatalogProvider).requireValue),
);

/// Moteur de progression (lot L3), mêmes conditions.
final progressionEngineProvider = Provider<ProgressionEngine>(
  (ref) => ProgressionEngine(ref.watch(rulesCatalogProvider).requireValue),
);

/// Moteur d'après-partie (lot V2-4), mêmes conditions.
final postBattleEngineProvider = Provider<PostBattleEngine>(
  (ref) => PostBattleEngine(ref.watch(rulesCatalogProvider).requireValue),
);

/// Une opération annulable : l'état d'avant et son libellé.
typedef UndoEntry = ({WarbandState before, String label});

class EditorState {
  const EditorState({required this.state, this.history = const []});

  final WarbandState state;

  /// Opérations annulables, la plus récente en dernier. L'historique ne dure
  /// que le temps de la session.
  final List<UndoEntry> history;

  String? get lastOperation => history.isEmpty ? null : history.last.label;
}

final warbandEditorProvider = AsyncNotifierProvider.family<WarbandEditor, EditorState, String>(
  WarbandEditor.new,
  retry: (_, _) => null,
);

class WarbandEditor extends AsyncNotifier<EditorState> {
  WarbandEditor(this.warbandId);

  final String warbandId;

  /// Nombre d'opérations annulables conservées.
  static const maxHistory = 50;

  @override
  Future<EditorState> build() async {
    final stored = await ref.watch(warbandRepositoryProvider).load(warbandId);
    if (stored == null) throw StateError('Bande introuvable');
    return EditorState(state: stored.state);
  }

  /// Applique [action] ; renvoie les règles enfreintes si elle est refusée
  /// (rien n'est alors modifié).
  ///
  /// Bande commencée : la ligne du journal d'or est rattachée à la partie en
  /// cours, s'il y en a une.
  Future<List<RuleViolation>> apply(CreationAction action, String label) => _run(
    (s) => ref
        .read(creationEngineProvider)
        .apply(s, action, date: DateTime.now(), gameId: ref.read(openGameProvider(warbandId))?.id),
    label,
  );

  /// Enregistre une saisie de progression (F08 à F11), annulable comme toute
  /// opération. Les avertissements non bloquants sont à montrer avant.
  Future<List<RuleViolation>> progress(ProgressionAction action, String label) =>
      _run((s) => ref.read(progressionEngineProvider).apply(s, action), label);

  /// Étape d'après-partie (V2-4) ou autre calcul du moteur, annulable.
  Future<List<RuleViolation>> runStep(EngineResult Function(WarbandState) step, String label) => _run(step, label);

  Future<List<RuleViolation>> _run(EngineResult Function(WarbandState) step, String label) async {
    final current = await _current();
    switch (step(current.state)) {
      case Rejected(:final violations):
        return violations;
      case Accepted(state: final next):
        await _commit(next, [...current.history, (before: current.state, label: label)]);
        return const [];
    }
  }

  /// Modification sans règle de jeu (ex. renommer).
  Future<void> edit(WarbandState Function(WarbandState) change, String label) async {
    final current = await _current();
    await _commit(change(current.state), [...current.history, (before: current.state, label: label)]);
  }

  /// Annule la dernière opération.
  Future<void> undo() async {
    final current = await _current();
    if (current.history.isEmpty) return;
    await _commit(current.history.last.before, current.history.sublist(0, current.history.length - 1));
  }

  /// État courant ; pendant un rechargement (après une partie enregistrée
  /// ou clôturée), attendre l'état relu plutôt que d'écrire l'ancien.
  Future<EditorState> _current() async => state.isLoading ? await future : state.requireValue;

  Future<void> _commit(WarbandState next, List<UndoEntry> history) async {
    // Enregistrer d'abord : l'écran ne montre que ce qui est sauvegardé.
    await ref.read(warbandRepositoryProvider).save(warbandId, next);
    final trimmed = history.length > maxHistory ? history.sublist(history.length - maxHistory) : history;
    state = AsyncData(EditorState(state: next, history: trimmed));
  }
}
