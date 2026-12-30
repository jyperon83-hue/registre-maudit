# CLAUDE.md — Application de gestion de bandes Mordheim

## Spécification de référence
- La spécification complète est dans `docs/SPEC.md` (cahier des charges).
- Lis `docs/SPEC.md` en entier avant de commencer un lot.
- En cas de conflit entre ce fichier et `docs/SPEC.md`, c'est `docs/SPEC.md` qui fait foi.

## Projet en bref
- App Flutter (Dart 3), **Android uniquement en V1**, code compatible iOS (aucune dépendance propre à Android).
- Périmètre V1 : **création de bande** + **progression en expérience** + **campagnes avec historique** (instantané de bande par partie).
- V1 : 13 bandes Core + 1a (15 listes avec les variantes de Mercenaires). V2-5 : les 23 bandes du grade 1b (25 listes avec les variantes de Tiléens et d'Amazones). Plus les Fimirs (grade 2b), à la demande de l'utilisateur.
- Interface et données **en français uniquement**.
- Fonctionne **entièrement hors ligne**.

## Interdits
- **Aucun lancer de dés virtuel** : le joueur saisit toujours le résultat de ses propres dés.
- **Pas de calcul de progression** : l'application ne détecte pas les seuils d'XP et n'applique pas les tables de progression. Le joueur saisit lui-même le gain obtenu (ex. +1 A, une compétence, un sort) ; un dépassement de maximum racial donne un avertissement non bloquant.
- **Tables d'après-partie (V2, SPEC §6.3)** : pour les blessures graves, l'exploration et la vente de malepierre, le joueur saisit son jet et l'application applique la table (données JSON sourcées). Le jet vient toujours du joueur.
- Ne jamais inventer une valeur de règle (coût, profil, limite, seuil) : si une donnée manque, la signaler et laisser un `TODO` explicite.
- Aucun logo, illustration, police ou texte d'ambiance Games Workshop dans l'application.

## Architecture
- `assets/rules/` : données de règles en JSON (lecture seule). Un fichier par bande dans `warbands/`, tables communes dans `common/`, schémas JSON dans `schema/`, liste des bandes activées dans `index.json`. Format documenté champ par champ dans `docs/SCHEMA.md` : le tenir à jour à chaque changement de schéma.
- `lib/data/rules/` : chargement des règles au démarrage (`RulesLoader`) : syntaxe JSON, puis schéma (validateur maison, sous-ensemble de JSON Schema, messages en français), puis cohérence entre fichiers (`rules_integrity.dart`). Toutes les erreurs sont collectées et affichées.
- `lib/domain/models/rules/` : modèles typés et immuables des règles (`freezed`). Le domaine est en Dart pur : n'y importer aucun paquet Flutter.
- `lib/domain/engine/` : moteur de règles en Dart pur, sans dépendance à l'interface. Il prend un état et une action, et renvoie un nouvel état ou une liste d'erreurs.
- Moteur de création (`creation_engine.dart`) : `apply(état, action)` renvoie `Accepted(nouvel état)` ou `Rejected(violations)`. Une action est refusée si elle introduit une règle enfreinte (limites, budget, équipement, contraintes) ; retirer quelque chose reste toujours possible. `validate(état)` donne toutes les erreurs de la bande (F06). Coûts, trésor (budget − dépenses) et valeur de bande sont **calculés**, jamais stockés dans `WarbandState`.
- `lib/domain/models/warband/` : état de la bande du joueur (choix et saisies uniquement), sérialisable en JSON pour les instantanés. Chaque guerrier a son XP de départ (`startingXp`) et un **journal de progression** (`advances` : XP, gain de caractéristique, compétence, sort, promotion). XP totale, gains, compétences et sorts se déduisent du journal.
- Moteur de progression (`progression_engine.dart`, lot L3) : contrôle et enregistre les saisies du joueur (F08 à F11), sans dé ni table. Refus : compétence hors des listes autorisées, sort hors liste, guerrier sans XP (`gainsXp: false`), promotion impossible. Avertissements non bloquants dans `Accepted.warnings` : maximum racial, limite de progression d'un homme de main, restriction écrite d'une compétence. Le profil courant = profil de base + gains (`currentStat`).
- Un homme de main promu (« Le gars a du talent ») passe dans `heroes` en gardant son type d'homme de main : tester « est un Héros » avec `WarbandState.isHero(id)`, jamais avec `WarriorDef.isHero`. Il compte toujours dans les limites de son type.
- Moteur de campagne (`campaign_engine.dart`, lot L4) : règles de gestion des campagnes (une seule partie en cours, bandes engagées inscrites, vainqueur parmi elles, retrait impossible pendant une partie en cours) et séries du graphique de valeur de bande. Modèles dans `lib/domain/models/campaign/`.
- Une partie est **en cours** jusqu'à sa clôture : les saisies de progression des bandes engagées y sont rattachées (`gameId`, via `openGameProvider`). L'instantané « création » (partie 0) d'une bande est pris à sa première partie de la campagne ; la clôture prend l'instantané de chaque bande engagée et vide leur historique d'annulation (`ui/state/campaigns.dart`).
- `lib/data/db/` : base SQLite via `drift` (`app_database.dart`, `warband_repository.dart`). Une bande est enregistrée **en entier dans une transaction** à chaque action. Les ids de guerriers sont uniques dans toute la base (`newId()`). Tout changement de schéma : incrémenter `schemaVersion`, écrire la migration, figer le schéma dans `drift_schemas/` et compléter `test/data/db/migration_test.dart` (procédure dans `README.md`). Version actuelle : 7 (v3 : campagnes, parties, instantanés ; v4 : parties libres ; v5 : journal d'or et réserve ; v6 : chef désigné et malepierre ; v7 : objets libres). Une table créée par une étape l'est avec ses colonnes actuelles : une étape qui ajoute une colonne à une table plus ancienne doit tester `from` (voir v7). `campaign_repository.dart` lit et écrit campagnes, parties et instantanés ; `free_game_repository.dart` les parties libres (V2-1, notées seulement, hors de `WarbandState`).
- `lib/ui/state/warband_editor.dart` : contrôleur d'édition (Riverpod) : applique les actions de création (`apply`) et de progression (`progress`), enregistre, garde l'historique d'annulation (le temps de la session).
- `lib/ui/` : écrans et widgets Flutter, état géré avec Riverpod. Thèmes sombre (défaut, noir et vert) et clair dans `ui/theme/app_theme.dart` ; réglages de l'appareil (thème, dernière bande ouverte) dans `ui/state/settings.dart` (`settingsStoreProvider`, fichier JSON ; `MemorySettingsStore` dans les tests). Écran principal `home_screen.dart` : onglets Accueil (`WelcomeScreen`), Bandes, Campagnes ; `pumpApp` ouvre l'onglet Bandes sauf `home: true`.
- Le profil courant d'un guerrier est **calculé** (profil de base + progressions), jamais stocké en dur.
- Trésor entre les parties (V2-3) : `WarbandState.gold` (journal d'or) et `stash` (réserve). Une bande est commencée (`started`) dès sa ligne `start`, ajoutée par `StartWarband` à sa première partie de campagne (`recordGame`) ou par le bouton « Commencer la campagne ». Ensuite `CreationEngine.apply` inscrit chaque dépense au journal (`_settle`), le trésor est la somme du journal, l'équipement retiré est vendu à moitié prix ou mis en réserve, et un objet rare demande un `RarityRoll`. Prix d'une action pour l'affichage : `costOf` (différence de trésor), jamais `totalCost`.
- Après la partie (V2-4) : `post_battle_engine.dart` (Dart pur, sans dé) lit les tables d'après-partie et applique des effets déjà résolus (`ResolvedEffect`) ; les jets secondaires et choix sont demandés au joueur par `ui/screens/post_battle_screen.dart` (`_Resolver`). Blessure grave : `Advance.injury` (le profil courant en tient compte) ; mort : `Advance.retirement`. Malepierre gardée : `WarbandState.wyrdstone`. Chef désigné : `WarbandState.leaderId`, lu par `CreationEngine.currentLeader` (un Héros actif du type chef passe avant). Succession (`succession.dart`, partagé par les trois moteurs) : successeur imposé par la règle (`successionCandidates`), exceptions de bande dans `progression.json` (Nécromancien, bande effondrée, Wulfen exclu, nouveau chef recrutable après N parties, magie apprise) ; aucun nouveau chef recruté une fois la bande commencée, sauf exception. L'écran est un assistant de 6 pages ; « Clôturer la partie » l'enchaîne pour chaque bande engagée avant la confirmation (l'instantané reflète donc l'après-partie). Il s'ouvre aussi depuis l'écran de la partie ou la feuille de bande pendant une partie.
- Objets libres (retours de test) : `OwnedItem.customId` avec `name`/`note` (artefact, objet de quête, trouvaille hors catalogue), gratuits, hors liste et hors limites ; actions `AddCustomItem`, `DiscardFromStash`. Nom affiché : `itemLabel` (`ui/widgets/item_rules.dart`). Règles spéciales de l'équipement : glossaire `equipment.json > specialRules`, `RulesCatalog.itemRuleFor`, widgets `ItemRules`/`ItemHint`. Exploration : une par partie (`PostBattleEngine.explored`, ligne `GoldKind.exploration`).
- Sorts de départ (V2-1) : `startingSpells` du type (données), `Advance.spell(starting: true)`, action `AddStartingSpell`, reste à choisir : `ProgressionEngine.missingStartingSpells`.
- Statut d'un guerrier (F07) : un mort ou renvoyé est une entrée `Advance.retirement` du journal (`count` figurines, motif). `size` reste le nombre de figurines achetées (leur or reste dépensé) ; effectif, limites, valeur de bande et XP totaux utilisent `activeSize`, `activeHeroes`, `activeWarriors`. Tester le statut avec `WarriorState.isRetired`. Retirer : `RetireWarrior` (moteur de progression) ; réintégrer : `ReinstateWarrior` (moteur de création, refusé s'il fait dépasser une limite).
- Un instantané de bande (`warband_snapshots`) n'est **jamais modifié** après son enregistrement. Il se consulte en lecture seule avec `WarbandScreen(snapshot:)` et `WarriorScreen(frozen:)`.
- Export et sauvegarde (lot L5) :
  - Feuille de bande en PDF (F18) : `lib/ui/export/warband_pdf.dart`, une page A4, police Roboto embarquée (`assets/fonts/`, les polices standard du PDF n'ont pas « œ » ni « ’ »). Le test `test/ui/export/warband_pdf_test.dart` vérifie qu'une bande remplie au maximum de chaque liste tient sur une page : le relancer après tout changement de mise en page (`PDF_OUT=dossier` écrit les PDF pour les relire).
  - Sauvegarde JSON (F19) : format dans `lib/data/backup/backup_file.dart`, documenté dans `docs/SAUVEGARDE.md` (le tenir à jour). Export et import (une transaction) dans `lib/data/db/backup_repository.dart`. Un contenu déjà présent est importé comme copie avec de nouveaux ids (`withNewIds`), jamais écrasé.
  - Partage et choix de fichiers par `fileGatewayProvider` (`lib/ui/state/export.dart`) : `printing`, `share_plus`, `file_picker`, compatibles iOS. Les tests le remplacent par `FakeFiles` (`test/support/fake_files.dart`).
  - Sauvegarde automatique Android : `android/app/src/main/res/xml/` (dossier `app_flutter/` de la base).
- Bandes du grade 1b (V2-5) : objets propres à une bande dans le catalogue commun, avec `source` et `warbands` (objet réservé au comptoir : `CreationEngine.tradingPostItems`) ; options à prix fixe (`pricing: flat`) ; contraintes sur plusieurs types (`units`) et sur les Héros ; races sans maximums (`racesWithoutMaximums`). Filtre par grade à la création de bande (`create_warband_screen.dart`). Les listes de bandes de test sont dans `test/support/rules_sources.dart` (`v1Warbands`, `grade1bWarbands`).
- Les choix provisoires, données à confirmer et écarts avec la spécification sont listés dans `docs/REMARQUES.md`, à relire avec l'utilisateur en fin de projet : y ajouter chaque nouveau point plutôt que d'interrompre un lot.

## Commandes
- Dépendances : `flutter pub get`
- Génération de code (freezed, json_serializable, drift) : `dart run build_runner build --delete-conflicting-outputs`. Le code généré n'est pas versionné : lancer cette commande après `flutter pub get` et après chaque modification d'un modèle.
- Analyse : `flutter analyze`
- Formatage : `dart format lib test` (largeur 120, réglée dans `analysis_options.yaml`)
- Tests : `flutter test`
- Couverture : `flutter test --coverage` (objectif : ≥ 80 % sur `lib/domain/engine`)
- Build Android : `flutter build appbundle --release` (APK de test : `flutter build apk --debug`)

## Méthode de travail
- Travailler **lot par lot** (L0 à L5 faits, puis V2-1 à V2-5 de `docs/SPEC.md` §6.3, puis L6). Ne pas commencer le lot suivant sans validation.
- Dépôt GitHub privé `jyperon83-hue/registre-maudit` (remote `origin`) : pousser `main` après chaque lot ; APK de test sur la branche `apk` (une autre machine de l'utilisateur teste dans un émulateur).
- `flutter analyze` et `flutter test` doivent passer avant de déclarer un lot terminé.
- Un commit par étape logique, avec un message explicite.
- Tests d'interface : écran de téléphone de 6 pouces (réglé dans `pumpApp`), base `AppDatabase(NativeDatabase.memory())` (ou un fichier temporaire pour tester la persistance) injectée via `databaseProvider`. Ne pas utiliser `tester.pageBack()` (infobulle anglaise) : taper `find.byType(BackButton)`. Les listes sont construites à la demande : `scrollTo` avant de chercher un élément bas dans la page. Toute action qui dépense de l'or ou retire un guerrier passe par une confirmation, et `runAction` propose « Annuler ».
- `test/architecture_test.dart` vérifie qu'aucun hasard n'est utilisé hors des identifiants (aucun dé) et que le domaine n'importe pas Flutter.
- Tests de données : `test/support/rules_sources.dart` fournit une copie en mémoire des vraies règles, modifiable par test (`editJson`).
- Commenter le code. Chaque règle de jeu implémentée cite sa source en commentaire, par exemple `// Livre de règles : table de progression des Héros`.
- En fin de lot, présenter un résumé : ce qui est fait, ce qui reste, les écarts avec la spécification (et les reporter dans `docs/REMARQUES.md`).
