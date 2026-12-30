// Base locale SQLite (drift) : données du joueur (SPEC §5.4).
//
// Version 1 (lot L2) : bandes, guerriers, équipement et options.
// Version 2 (lot L3) : journal de progression (`advances`).
// Version 3 (lot L4) : campagnes, parties, bandes engagées, instantanés, et
// rattachement d'une bande à une campagne (`warbands.campaign_id`).
// Chaque version est figée dans drift_schemas/ pour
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

  /// Campagne de rattachement (F02, F14), facultative.
  TextColumn get campaignId => text().nullable().references(Campaigns, #id, onDelete: KeyAction.setNull)();

  /// Héros désigné chef après une succession (V2-4), facultatif.
  TextColumn get leaderId => text().nullable()();

  /// Fragments de malepierre gardés (V2-4).
  IntColumn get wyrdstone => integer().withDefault(const Constant(0))();

  /// Lot D (campagne partagée) : propriétaire d'une bande reçue d'un autre
  /// téléphone (nom du joueur), en lecture seule. `null` : bande du joueur.
  TextColumn get owner => text().nullable()();

  /// Lot D : appareil propriétaire d'une bande reçue (identifiant).
  TextColumn get ownerDevice => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Une campagne (F14).
@DataClassName('CampaignRow')
class Campaigns extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  DateTimeColumn get startDate => dateTime()();
  TextColumn get notes => text().withDefault(const Constant(''))();

  /// `ongoing` ou `finished`.
  TextColumn get status => text().withDefault(const Constant('ongoing'))();

  /// Lot D : `host` (organisateur) ou `member` (joueur) d'une campagne
  /// partagée en réseau local ; `null` pour une campagne locale.
  TextColumn get sharedRole => text().nullable()();

  /// Lot D : code de la campagne partagée (6 chiffres).
  TextColumn get shareCode => text().nullable()();

  /// Lot D : adresse de l'organisateur (`hôte:port`), pour un joueur.
  TextColumn get hostAddress => text().nullable()();

  /// Lot D : version de la campagne partagée (incrémentée par l'organisateur
  /// à chaque changement, dernière reçue pour un joueur).
  IntColumn get syncVersion => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Une partie de campagne (F15).
@DataClassName('CampaignGameRow')
class CampaignGames extends Table {
  TextColumn get id => text()();
  TextColumn get campaignId => text().references(Campaigns, #id, onDelete: KeyAction.cascade)();
  IntColumn get number => integer()();
  DateTimeColumn get date => dateTime()();
  TextColumn get winnerId => text().nullable().references(Warbands, #id, onDelete: KeyAction.setNull)();

  /// `null` tant que la partie est en cours.
  DateTimeColumn get closedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
    {campaignId, number},
  ];
}

/// Bandes engagées dans une partie.
@DataClassName('CampaignGameWarbandRow')
class CampaignGameWarbands extends Table {
  TextColumn get gameId => text().references(CampaignGames, #id, onDelete: KeyAction.cascade)();
  TextColumn get warbandId => text().references(Warbands, #id, onDelete: KeyAction.cascade)();

  /// Lot D : date à laquelle la bande a terminé son après-partie et l'a
  /// envoyée ; la partie partagée se clôture quand toutes l'ont fait.
  DateTimeColumn get reportedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {gameId, warbandId};
}

/// Instantané d'une bande (F16) : jamais modifié après son insertion.
@DataClassName('WarbandSnapshotRow')
class WarbandSnapshots extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get warbandId => text().references(Warbands, #id, onDelete: KeyAction.cascade)();
  TextColumn get campaignId => text().references(Campaigns, #id, onDelete: KeyAction.cascade)();

  /// `null` pour l'instantané de création.
  TextColumn get gameId => text().nullable().references(CampaignGames, #id, onDelete: KeyAction.cascade)();

  /// 0 = création, sinon numéro de la partie.
  IntColumn get gameNumber => integer()();
  DateTimeColumn get date => dateTime()();
  IntColumn get rating => integer()();

  /// État complet de la bande, en JSON (`WarbandState.toJson`).
  TextColumn get state => text()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {warbandId, campaignId, gameNumber},
  ];
}

/// Un Héros ou un groupe d'hommes de main.
///
/// L'id est unique dans toute la base (aléatoire, voir `newId`) : une bande
/// déjà présente est importée comme copie, avec de nouveaux ids de guerriers
/// (`BackupFile.withNewIds`, lot L5).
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

  /// Franc-tireur (v8, lot B) : rangé dans `WarbandState.hiredSwords`.
  BoolColumn get hiredSword => boolean().withDefault(const Constant(false))();

  /// Prix d'engagement payé, pour un franc-tireur (v8).
  IntColumn get hirePrice => integer().nullable()();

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

  /// Objet libre (v7) : nom et description saisis.
  TextColumn get name => text().nullable()();
  TextColumn get note => text().nullable()();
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
/// - `spell` : [refId] (sort), [gain] = 1 pour un sort de départ (V2-1) ;
/// - `promotion` : [lists] (listes choisies, séparées par des virgules) ;
/// - `retirement` : [gain] (nombre de figurines retirées) et [refId] (motif :
///   `dead` ou `dismissed`). Ajout sans changement de schéma ;
/// - `injury` (V2-4) : [refId] (nom du résultat), [stat] et [gain]
///   (caractéristique perdue, facultatives), [lists] (texte de l'effet).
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

/// Partie libre (V2-1) : notée seulement, sans effet sur la bande.
@DataClassName('FreeGameRow')
class FreeGames extends Table {
  TextColumn get id => text()();
  TextColumn get warbandId => text().references(Warbands, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get date => dateTime()();
  TextColumn get opponent => text().withDefault(const Constant(''))();

  /// `win`, `loss`, `draw` ou `null`.
  TextColumn get result => text().nullable()();
  TextColumn get notes => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Ligne du journal d'or d'une bande (V2-3), dans l'ordre de saisie.
/// [kind] : nom d'un `GoldKind` (`start`, `income`, `sale`, `purchase`,
/// `recruitment`, `upkeep`, `adjustment`, `exploration`).
@DataClassName('GoldEntryRow')
class WarbandGold extends Table {
  TextColumn get warbandId => text().references(Warbands, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  DateTimeColumn get date => dateTime()();
  TextColumn get gameId => text().nullable()();
  TextColumn get kind => text()();
  IntColumn get amount => integer()();
  TextColumn get label => text().withDefault(const Constant(''))();

  /// Franc-tireur dont c'est l'entretien (v8, `upkeep`).
  TextColumn get warriorId => text().nullable()();

  @override
  Set<Column> get primaryKey => {warbandId, position};
}

/// Objet de la réserve d'une bande (V2-3) et son prix de base.
@DataClassName('StashItemRow')
class WarbandStash extends Table {
  TextColumn get warbandId => text().references(Warbands, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  TextColumn get item => text()();
  BoolColumn get pair => boolean().withDefault(const Constant(false))();
  TextColumn get baseItem => text().nullable()();

  /// Objet libre (v7) : nom et description saisis.
  TextColumn get name => text().nullable()();
  TextColumn get note => text().nullable()();
  IntColumn get baseCost => integer()();

  @override
  Set<Column> get primaryKey => {warbandId, position};
}

@DriftDatabase(
  tables: [
    Warbands,
    Warriors,
    WarriorItems,
    WarriorOptions,
    Advances,
    Campaigns,
    CampaignGames,
    CampaignGameWarbands,
    WarbandSnapshots,
    FreeGames,
    WarbandGold,
    WarbandStash,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// [executor] permet aux tests d'utiliser une base en mémoire ou un fichier.
  AppDatabase([QueryExecutor? executor]) : super(executor ?? driftDatabase(name: 'bandes'));

  @override
  int get schemaVersion => 9;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      // Chaque étape ne s'exécute que si la version cible l'inclut (les tests
      // de migration montent version par version).
      // v1 → v2 (lot L3) : journal de progression. Les guerriers existants
      // gardent leur XP de départ et commencent avec un journal vide.
      if (from < 2 && to >= 2) await m.createTable(advances);
      // v2 → v3 (lot L4) : campagnes. Les bandes existantes restent hors
      // campagne.
      if (from < 3 && to >= 3) {
        await m.createTable(campaigns);
        await m.createTable(campaignGames);
        await m.createTable(campaignGameWarbands);
        await m.createTable(warbandSnapshots);
        await m.addColumn(warbands, warbands.campaignId);
      }
      // v3 → v4 (lot V2-1) : parties libres.
      if (from < 4 && to >= 4) await m.createTable(freeGames);
      // v4 → v5 (lot V2-3) : journal d'or et réserve. Les bandes existantes
      // ne sont pas commencées : leur trésor reste budget − dépenses.
      if (from < 5 && to >= 5) {
        await m.createTable(warbandGold);
        await m.createTable(warbandStash);
      }
      // v5 → v6 (lot V2-4) : chef désigné et malepierre gardée.
      if (from < 6 && to >= 6) {
        await m.addColumn(warbands, warbands.leaderId);
        await m.addColumn(warbands, warbands.wyrdstone);
      }
      // v7 : objets libres (artefacts, objets de quête, trouvailles).
      if (from < 7 && to >= 7) {
        await m.addColumn(warriorItems, warriorItems.name);
        await m.addColumn(warriorItems, warriorItems.note);
        // Avant v5, la réserve vient d'être créée avec ces colonnes.
        if (from >= 5) {
          await m.addColumn(warbandStash, warbandStash.name);
          await m.addColumn(warbandStash, warbandStash.note);
        }
      }
      // v8 (lot B) : francs-tireurs et leur entretien.
      if (from < 8 && to >= 8) {
        await m.addColumn(warriors, warriors.hiredSword);
        await m.addColumn(warriors, warriors.hirePrice);
        // Avant v5, le journal d'or vient d'être créé avec cette colonne.
        if (from >= 5) await m.addColumn(warbandGold, warbandGold.warriorId);
      }
      // v9 (lot D) : campagne partagée en réseau local. Les tables existantes
      // reçoivent leurs nouvelles colonnes (aucune n'est créée plus haut avec).
      if (from < 9 && to >= 9) {
        if (from >= 1) {
          await m.addColumn(warbands, warbands.owner);
          await m.addColumn(warbands, warbands.ownerDevice);
        }
        if (from >= 3) {
          await m.addColumn(campaigns, campaigns.sharedRole);
          await m.addColumn(campaigns, campaigns.shareCode);
          await m.addColumn(campaigns, campaigns.hostAddress);
          await m.addColumn(campaigns, campaigns.syncVersion);
          await m.addColumn(campaignGameWarbands, campaignGameWarbands.reportedAt);
        }
      }
    },
    beforeOpen: (details) async {
      // SQLite n'applique les clés étrangères (et la suppression en
      // cascade) que si on le demande.
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
