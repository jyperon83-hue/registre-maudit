# Feuille de bande — gestion de bandes Mordheim

Application mobile (Flutter, Android en V1) qui remplace la feuille de bande papier de Mordheim : créer une bande conforme aux règles, puis la faire progresser partie après partie pendant une campagne. Elle fonctionne entièrement hors ligne et ne lance jamais de dés : le joueur saisit les résultats de ses propres dés.

> Application non officielle, non affiliée à Games Workshop.

- Spécification : [docs/SPEC.md](docs/SPEC.md)
- Format des données de règles : [docs/SCHEMA.md](docs/SCHEMA.md)
- Consignes de développement : [CLAUDE.md](CLAUDE.md)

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
lib/data/rules/    chargement et validation des données de règles
lib/data/db/       base locale (drift), à partir du lot L2
lib/domain/models/ modèles (définitions de règles, bandes du joueur)
lib/domain/engine/ moteur de règles en Dart pur, à partir du lot L1
lib/ui/            écrans et widgets (Riverpod)
lib/l10n/          textes en français
test/              tests
```

## Ajouter une bande

1. Créer `assets/rules/warbands/<id>.json` au format décrit dans [docs/SCHEMA.md](docs/SCHEMA.md).
2. L'ajouter à `assets/rules/index.json` avec `enabled: true`.
3. Lancer `flutter test`. Une erreur indique le fichier, l'emplacement et la cause. L'application affiche les mêmes messages au démarrage si un fichier est invalide.

Aucune modification du code n'est nécessaire.
