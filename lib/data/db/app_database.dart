// Base locale SQLite (drift) : données du joueur (SPEC §5.4).
//
// Version 1 (lot L2) : bandes, guerriers, équipement et options.
// Version 2 (lot L3) : journal de progression (`advances`).
// Les tables de campagne et d'instantanés arriveront avec le lot L4, par
// migration de schéma. Chaque version est figée dans drift_schemas/ pour
// tester les migrations (test/data/db/migration_test.dart).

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

  /// XP à l'entrée dans la bande. L'XP gagnée ensuite est dans `advances`.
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

/// Entrée du journal de progression d'un guerrier (F08 à F13), dans l'ordre
/// de saisie. Les colonnes remplies dépendent de [kind] :
/// - `experience` : [xp] ;
/// - `stat` : [stat] (clé JSON, ex. `A`) et [gain] ;
/// - `skill` : [refId] (compétence) et [lists] (sa liste) ;
/// - `spell` : [refId] (sort) ;
/// - `promotion` : [lists] (listes choisies, séparées par des virgules).
@DataClassName('AdvanceRow')
class Advances extends Table {
  TextColumn get warriorId => text().references(Warriors, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  TextColumn get kind => text()();
  DateTimeColumn get date => dateTime()();

  /// Partie de campagne (lot L4), facultative.
  TextColumn get gameId => text().nullable()();
  IntColumn get xp => integer().nullable()();
  TextColumn get stat => text().nullable()();
  IntColumn get gain => integer().nullable()();
  TextColumn get refId => text().nullable()();
  TextColumn get lists => text().nullable()();

  @override
  Set<Column> get primaryKey => {warriorId, position};
}

@DriftDatabase(tables: [Warbands, Warriors, WarriorItems, WarriorOptions, Advances])
class AppDatabase extends _$AppDatabase {
  /// [executor] permet aux tests d'utiliser une base en mémoire ou un fichier.
  AppDatabase([QueryExecutor? executor]) : super(executor ?? driftDatabase(name: 'bandes'));

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      // v1 → v2 (lot L3) : journal de progression. Les guerriers existants
      // gardent leur XP de départ et commencent avec un journal vide.
      if (from < 2) await m.createTable(advances);
    },
    beforeOpen: (details) async {
      // SQLite n'applique les clés étrangères (et la suppression en
      // cascade) que si on le demande.
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
