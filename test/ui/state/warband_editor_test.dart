import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/db/app_database.dart';
import 'package:mordheim_app/data/db/db_providers.dart';
import 'package:mordheim_app/data/db/warband_repository.dart';
import 'package:mordheim_app/data/rules/rules_providers.dart';
import 'package:mordheim_app/domain/engine/creation_actions.dart';
import 'package:mordheim_app/domain/engine/progression_actions.dart';
import 'package:mordheim_app/domain/engine/rule_violation.dart';
import 'package:mordheim_app/domain/models/rules/stat.dart';
import 'package:mordheim_app/domain/models/warband/warband_state.dart';
import 'package:mordheim_app/ui/state/warband_editor.dart';

import '../../support/rules_sources.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late ProviderContainer container;
  late AppDatabase db;
  late WarbandEditor editor;
  final day = DateTime(2026, 12, 4);

  WarbandState current() => container.read(warbandEditorProvider('b')).requireValue.state;
  Future<WarbandState> stored() async => (await WarbandRepository(db).load('b'))!.state;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        rulesSourceProvider.overrideWithValue(MemoryRulesSource.real()),
        databaseProvider.overrideWithValue(db),
      ],
    );
    await container.read(rulesCatalogProvider.future);
    await WarbandRepository(db).create('b', const WarbandState(typeId: 'skaven_eshin', name: 'B', startingGold: 500));
    // Garde le contrôleur en vie pendant le test.
    container.listen(warbandEditorProvider('b'), (_, _) {});
    await container.read(warbandEditorProvider('b').future);
    editor = container.read(warbandEditorProvider('b').notifier);
    await editor.apply(const RecruitHero(id: 'chef', typeId: 'assassin_adept'), 'Recrutement');
    await editor.apply(const RecruitHenchmen(id: 'v', typeId: 'verminkin', size: 3), 'Recrutement');
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  test('critère L3 : annulation de la dernière opération (état courant et base)', () async {
    await editor.progress(RecordExperience(gains: const {'chef': 2, 'v': 1}, date: day), 'Expérience');
    await editor.progress(AddStatGain(warriorId: 'chef', stat: Stat.a, date: day), '+1 A');
    expect(current().warrior('chef')!.statGains, {Stat.a: 1});
    expect((await stored()).warrior('chef')!.statGains, {Stat.a: 1});
    expect(container.read(warbandEditorProvider('b')).requireValue.lastOperation, '+1 A');

    await editor.undo();
    expect(current().warrior('chef')!.statGains, isEmpty);
    expect(current().warrior('chef')!.totalXp, 22); // l'XP, saisie avant, reste
    expect((await stored()).warrior('chef')!.statGains, isEmpty);

    await editor.undo();
    expect(current().warrior('chef')!.totalXp, 20);
    expect((await stored()).warrior('v')!.totalXp, 0);
  });

  test('une promotion s\'annule : le groupe retrouve son membre', () async {
    await editor.progress(
      PromoteHenchman(groupId: 'v', newId: 'p', skillLists: const ['combat', 'speed'], date: day),
      'Le gars a du talent',
    );
    expect(current().heroes.map((h) => h.id), ['chef', 'p']);
    expect(current().warrior('v')!.size, 2);
    await editor.undo();
    expect(current().heroes.map((h) => h.id), ['chef']);
    expect((await stored()).warrior('v')!.size, 3);
  });

  test('une saisie refusée ne change rien et n\'entre pas dans l\'historique', () async {
    final before = container.read(warbandEditorProvider('b')).requireValue;
    final violations = await editor.progress(
      AddSkill(warriorId: 'v', listId: 'combat', skillId: 'x', date: day),
      'Compétence',
    );
    expect(violations.single.code, ViolationCode.notAHero);
    final after = container.read(warbandEditorProvider('b')).requireValue;
    expect(after.state, before.state);
    expect(after.history, hasLength(before.history.length));
  });
}
