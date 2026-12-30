# Format du fichier de sauvegarde (F19)

Un fichier de sauvegarde contient une bande seule, ou une campagne complète avec ses bandes, ses parties et ses instantanés. C'est un fichier JSON en UTF-8, indenté pour rester lisible.

Le code est dans `lib/data/backup/backup_file.dart` (lecture, écriture, contrôles) et `lib/data/db/backup_repository.dart` (export depuis la base, import en une transaction).

## Racine

| Champ | Type | Contenu |
| --- | --- | --- |
| `format` | texte | Toujours `feuille-de-bande/sauvegarde`. Tout autre fichier est refusé. |
| `version` | entier | Version du format, actuellement `6` (la version 2 ajoute les retraits au journal, la version 3 les parties libres et les sorts de départ, la version 4 le journal d'or et la réserve, la version 5 les blessures graves, le chef désigné et la malepierre gardée, la version 6 les francs-tireurs et leur entretien ; les fichiers des versions précédentes restent lisibles). Un fichier d'une version plus récente que l'application est refusé, avec une invitation à mettre l'application à jour. |
| `kind` | texte | `warband` (une bande) ou `campaign` (une campagne complète). |
| `exportedAt` | date | Date et heure de l'export. |
| `campaign` | objet | Campagne, présente seulement pour `campaign`. |
| `warbands` | liste | Bandes (voir ci-dessous). Une seule pour `warband`. |
| `games` | liste | Parties de la campagne, vide pour `warband`. |
| `snapshots` | liste | Instantanés de la campagne, vide pour `warband`. |
| `freeGames` | liste | Parties libres des bandes du fichier (version 3) : `id`, `warbandId`, `date`, `opponent`, `result` (`win`, `loss`, `draw` ou `null`), `notes`. Absent dans les versions 1 et 2. |

Les dates sont au format ISO 8601, en heure locale et sans fuseau (ex. `2026-12-04T00:00:00.000`), comme dans l'état sérialisé des instantanés. Elles sont relues telles quelles, sans conversion de fuseau.

## Bande (`warbands[]`)

| Champ | Type | Contenu |
| --- | --- | --- |
| `id` | texte | Identifiant de la bande. |
| `createdAt` | date | Date de création. |
| `campaignId` | texte ou `null` | Campagne du fichier où la bande est inscrite. `null` pour une bande hors campagne, ou retirée de la campagne exportée. |
| `state` | objet | État complet de la bande, au format de `WarbandState` (le même que dans les instantanés). |

`state` contient le type de bande (`typeId`), le nom, l'or de départ, les Héros (`heroes`) et les groupes d'hommes de main (`henchmen`). Chaque guerrier a :

- son id ;
- son type ;
- son nom ;
- sa taille de groupe ;
- son XP de départ ;
- son équipement ;
- ses options ;
- son journal de progression (`advances`, dont la clé `kind` vaut `experience`, `stat`, `skill`, `spell`, `promotion` ou `retirement`, avec la partie de rattachement `gameId`).

Une entrée `spell` porte `starting: true` pour un sort de départ (version 3).

Depuis la version 4, `state` contient aussi :

- `gold` : le journal d'or, dans l'ordre de saisie. Chaque ligne a `date`, `gameId` (partie de rattachement ou `null`), `kind` (`start`, `income`, `sale`, `purchase`, `recruitment`, `adjustment` ou `exploration` : exploration enregistrée pour la partie, montant 0), `amount` (en couronnes, négatif pour une dépense) et `label`. Une bande dont le journal contient une ligne `start` est commencée : son trésor est la somme de `amount`.
- `stash` : la réserve, chaque objet avec `item` (même format que l'équipement) et `baseCost` (prix de base, dont la revente rend la moitié).
- Objet libre (artefact, objet de quête, trouvaille hors catalogue) : `item` vaut `objet_libre`, avec `name` (nom saisi) et `note` (description, facultative). Son `baseCost` est 0 : il ne se vend pas, il se retire.

Les deux sont absents, donc vides, dans les fichiers plus anciens.

Depuis la version 5 (V2-4) :

- le journal d'un guerrier peut contenir des entrées `injury` (blessure grave) : `name` (résultat de la table), `stat` et `value` (caractéristique perdue, facultatives), `text` (effet à retenir) ;
- `state.leaderId` : id du Héros désigné chef après la mort ou le départ du chef (`null` sinon) ; il suit les nouveaux ids à l'import d'une copie ;
- `state.wyrdstone` : fragments de malepierre gardés, non vendus (0 par défaut).

Depuis la version 6 (francs-tireurs) :

- `state.hiredSwords` : francs-tireurs engagés, au même format que les guerriers (`typeId` : id de `common/hired_swords.json`), avec `hirePrice` (prix d'engagement payé) ; vide par défaut ;
- une ligne du journal d'or peut avoir `kind` `upkeep` (entretien après une partie) et `warriorId` (franc-tireur concerné, nouvel id à l'import d'une copie).

Une entrée `retirement` (version 2) marque des figurines mortes ou renvoyées : `count` (1 pour un Héros, nombre de membres pour un groupe) et `reason` (`dead` ou `dismissed`). La taille du groupe (`size`) compte toujours les figurines achetées ; les figurines encore dans la bande sont `size` moins la somme des `count`.

Une campagne exporte deux sortes de bandes :

- ses bandes inscrites ;
- les bandes qui y ont joué avant d'en être retirées, parce que ses parties et ses instantanés y font référence.

## Campagne, parties et instantanés

- `campaign` : `id`, `name`, `startDate`, `notes`, `status` (`ongoing` ou `finished`). Les champs de campagne partagée (lot D : `sharedRole`, `shareCode`, `hostAddress`, `syncVersion`) sont écrits vides : une campagne partagée se sauvegarde et s'importe comme une campagne locale, ses bandes reçues comme des bandes ordinaires.
- `games[]` : `id`, `campaignId`, `number`, `date`, `warbandIds` (bandes engagées), `winnerId` (ou `null`), `closedAt` (`null` pour une partie en cours : elle reste en cours après l'import). `reported` (lot D, facultatif) : bandes qui ont terminé leur après-partie dans une campagne partagée.
- `snapshots[]` : `warbandId`, `campaignId`, `gameId` (`null` pour la création), `gameNumber` (0 = création), `date`, `rating` (valeur de bande enregistrée), `state` (état figé de la bande).

## Contrôles à l'import

Le fichier est refusé, avec un message en français, dans ces cas :

1. Ce n'est pas du JSON, ou pas une sauvegarde de cette application.
2. Sa version est plus récente que celle que l'application sait lire.
3. Un champ manque ou a le mauvais type.
4. Il est incohérent :
   - partie ou instantané d'une autre campagne ;
   - bande engagée absente du fichier ;
   - vainqueur qui n'est pas une bande engagée ;
   - instantané dont la partie ne correspond pas ;
   - doublons.
5. Il fait référence à une règle que l'application installée ne connaît pas : type de bande ou de guerrier, objet, option, compétence, sort ou liste de compétences.

## Import d'un contenu déjà présent

Le fichier est importé comme **copie** si une campagne, une bande, une partie ou un guerrier du fichier existe déjà sur le téléphone, par exemple quand on réimporte sa propre sauvegarde.

Dans ce cas, l'import :

- donne de nouveaux identifiants à la campagne, aux bandes, aux parties et aux guerriers, y compris dans les instantanés et dans le journal de progression ;
- ajoute « (copie) » au nom de la campagne et des bandes ;
- ne touche pas à l'original.

Les instantanés de la copie gardent le nom de la bande à l'époque.

L'import est une seule transaction : en cas d'échec, rien n'est écrit.

## Faire évoluer le format

- Ajouter un champ facultatif ne change pas la version.
- Pour un changement incompatible :
  1. Incrémenter `BackupFile.version`.
  2. Garder la lecture des versions précédentes.
  3. Tester l'import d'un fichier de chaque version.
