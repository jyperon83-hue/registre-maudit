# Le Registre maudit — gestion de bandes Mordheim

Application mobile (Flutter, Android en V1) qui remplace la feuille de bande papier de Mordheim : créer une bande conforme aux règles, puis la faire progresser partie après partie pendant une campagne. Elle fonctionne entièrement hors ligne et ne lance jamais de dés : le joueur saisit les résultats de ses propres dés.

> Application non officielle, non affiliée à Games Workshop.

- Spécification : [docs/SPEC.md](docs/SPEC.md)
- Format des données de règles : [docs/SCHEMA.md](docs/SCHEMA.md)
- Format du fichier de sauvegarde : [docs/SAUVEGARDE.md](docs/SAUVEGARDE.md)
- Consignes de développement : [CLAUDE.md](CLAUDE.md)
- Remarques à reprendre en fin de projet : [docs/REMARQUES.md](docs/REMARQUES.md)

## Installation

Prérequis : Flutter stable (Dart ≥ 3.13) et le SDK Android (API 26 ou plus).

```sh
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # code généré (freezed, json_serializable)
```

Le code généré (`*.g.dart`, `*.freezed.dart`) n'est pas versionné. Relancer `build_runner` après chaque modification d'un modèle annoté.

## Lancement

```sh
flutter run                 # sur un appareil ou un émulateur Android
flutter analyze             # analyse statique
flutter test                # tests
flutter build apk --debug   # APK installable
```

## Arborescence

```
assets/rules/      données de règles en JSON (lecture seule) et leurs schémas
assets/fonts/      police du PDF (Roboto, licence Apache 2.0)
lib/data/rules/    chargement et validation des données de règles
lib/data/db/       base locale (drift) : bandes, journal, campagnes, instantanés, import/export
lib/data/backup/   fichier de sauvegarde JSON (F19)
drift_schemas/     schéma figé de chaque version de la base (tests de migration)
lib/domain/models/ modèles (définitions de règles, bandes du joueur)
lib/domain/engine/ moteurs de création (L1), de progression (L3) et de campagne (L4), en Dart pur
lib/ui/            écrans et widgets (Riverpod) ; lib/ui/export/ : feuille de bande en PDF (F18)
lib/l10n/          textes en français
test/              tests
```

## Modifier la base locale

1. Modifier les tables dans `lib/data/db/app_database.dart`, incrémenter `schemaVersion` et écrire l'étape de migration dans `onUpgrade`.
2. Régénérer le code : `dart run build_runner build --delete-conflicting-outputs`.
3. Figer le nouveau schéma, puis générer les aides de test :

   ```sh
   dart run drift_dev schema dump lib/data/db/app_database.dart drift_schemas/drift_schema_vN.json
   dart run drift_dev schema generate drift_schemas/ test/data/db/generated/
   ```

4. Compléter `test/data/db/migration_test.dart` : schéma migré identique à une base neuve, données de la version précédente retrouvées intactes.

## Ajouter une bande

1. Créer `assets/rules/warbands/<id>.json` au format décrit dans [docs/SCHEMA.md](docs/SCHEMA.md).
2. L'ajouter à `assets/rules/index.json` avec `enabled: true`.
3. Lancer `flutter test`. Une erreur indique le fichier, l'emplacement et la cause. L'application affiche les mêmes messages au démarrage si un fichier est invalide.

Aucune modification du code n'est nécessaire.
