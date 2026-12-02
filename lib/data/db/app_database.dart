// Base locale SQLite (drift) : données du joueur (SPEC §5.4).
//
// Lot L2 : bandes, guerriers, équipement et options. Les tables de campagne,
// de progression et d'instantanés arriveront avec les lots L3 et L4, par
// migration de schéma.

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// Une bande du joueur. Le trésor et la valeur de bande sont calculés par le
/// moteur de règles, pas stockés.
@DataClassName('WarbandRow')
class Warbands extends Table {
  TextColumn get id => text()();

  /// Id de la bande dans les règles (ex. `skaven_eshin`).
  TextColumn get typeId => text()();
  TextColumn get name => text()();
  IntColumn get startingGold => integer()();
  DateTimeColumn get createdAt => dateTime()();

  /// `active` ou `retired`.
  TextColumn get status => text().withDefault(const Constant('active'))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Un Héros ou un groupe d'hommes de main.
///
/// L'id est unique dans toute la base (aléatoire, voir `newId`) : une bande
/// importée (lot L5) devra recevoir de nouveaux ids de guerriers.
@DataClassName('WarriorRow')
class Warriors extends Table {
  TextColumn get id => text()();
  TextColumn get warbandId => text().references(Warbands, #id, onDelete: KeyAction.cascade)();
  TextColumn get typeId => text()();
  TextColumn get name => text()();
  BoolColumn get isHero => boolean()();

  /// Effectif du groupe (1 pour un Héros).
  IntColumn get size => integer()();
  IntColumn get xp => integer()();

  /// Ordre d'affichage dans la bande.
  IntColumn get position => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Objet porté par un guerrier (par chaque membre d'un groupe).
@DataClassName('WarriorItemRow')
class WarriorItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get warriorId => text().references(Warriors, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  TextColumn get item => text()();
  BoolColumn get pair => boolean().withDefault(const Constant(false))();
  TextColumn get baseItem => text().nullable()();
}

/// Option payante d'un guerrier (mutation, bénédiction), dans l'ordre d'achat.
@DataClassName('WarriorOptionRow')
class WarriorOptions extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get warriorId => text().references(Warriors, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  TextColumn get optionId => text()();
}

@DriftDatabase(tables: [Warbands, Warriors, WarriorItems, WarriorOptions])
class AppDatabase extends _$AppDatabase {
  /// [executor] permet aux tests d'utiliser une base en mémoire ou un fichier.
  AppDatabase([QueryExecutor? executor]) : super(executor ?? driftDatabase(name: 'bandes'));

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (details) async {
      // SQLite n'applique les clés étrangères (et la suppression en
      // cascade) que si on le demande.
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
