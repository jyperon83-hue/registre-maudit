# Format des fichiers de règles

Les données de règles sont des fichiers JSON en lecture seule, dans `assets/rules/`. Elles sont validées à chaque démarrage. Si un fichier est invalide, l'application ne démarre pas et affiche la liste des erreurs, avec le fichier et l'emplacement de chacune.

V1 : 13 bandes Core + 1a, soit 15 listes en comptant les variantes de Mercenaires. Toutes les valeurs de jeu viennent du Mordheimer's Information Centre (mordheimer.pages.dev), qui reprend le livre de règles Mordheim, le Town Cryer et Empire in Flames. Les textes d'effet sont des résumés courts : l'application n'affiche aucun texte d'ambiance de Games Workshop.

## Arborescence

```
assets/rules/
  index.json               # bandes connues (id, nom, grade, fichier, enabled)
  common/
    equipment.json         # catalogue des objets
    skills.json            # 5 listes de compétences standard
    spells.json            # listes de sorts et prières (tables D6)
    progression.json       # seuils d'XP, tables de progression, maximums raciaux, valeur de bande
  warbands/
    <id>.json              # une bande par fichier
  schema/
    *.schema.json          # un schéma JSON par type de fichier
```

## Validation au chargement

Le chargement (`lib/data/rules/rules_loader.dart`) se fait en trois étapes. Toutes les erreurs sont collectées avant l'arrêt.

1. **Syntaxe JSON.** Une erreur donne la ligne et la colonne.
2. **Schéma.** Chaque fichier est validé contre son schéma de `assets/rules/schema/` (JSON Schema, brouillon 2020-12). Le validateur (`json_schema_validator.dart`) ne prend en charge qu'un sous-ensemble de mots-clés : `type`, `properties`, `required`, `additionalProperties`, `items`, `minItems`, `uniqueItems`, `enum`, `const`, `minimum`, `maximum`, `minLength`, `pattern`, `$ref` (local) et `$defs`. Il refuse tout autre mot-clé, pour qu'aucune contrainte ne soit ignorée en silence. Les champs inconnus sont refusés (`additionalProperties: false`), ce qui détecte les fautes de frappe.
3. **Cohérence entre fichiers** (`rules_integrity.dart`) : ce qu'un schéma ne peut pas vérifier. La liste complète figure à la fin de ce document.

Exemple de message : `warbands/skaven_eshin.json, heroes[0].cost : type attendu : entier, reçu : texte « 60 »`.

Seules les bandes `enabled: true` de l'index sont chargées. Une bande désactivée peut rester dans le dépôt sans être validée.

## Conventions générales

- **Identifiants** (`id`) : minuscules, chiffres et `_` (`^[a-z0-9_]+$`). Ils sont uniques dans leur liste et ne changent jamais : la base de données du joueur les référence.
- **Caractéristiques** : clés `M, WS, BS, S, T, W, I, A, Ld` (abréviations anglaises). Les libellés français (M, CC, CT, F, E, PV, I, A, Cd) sont dans `progression.json > characteristics`.
- **`null`** : signifie « illimité » pour `max` et `groupMax`, « automatique » pour la difficulté d'un sort, et « non renseigné » pour `rarity`.
- **Textes** : en français. `nameEn` (facultatif) garde le nom anglais d'origine, pour la recherche dans les sources.
- **Dés** : l'application ne lance jamais de dés. Les tables s'appliquent au résultat que le joueur saisit.

## `index.json`

| Champ | Type | Obligatoire | Description |
| --- | --- | --- | --- |
| `schemaVersion` | `1` | oui | Version du format. |
| `warbands[]` | liste | oui | Une entrée par bande. |
| `warbands[].id` | id | oui | Doit être égal au champ `id` du fichier de la bande. |
| `warbands[].name` | texte | oui | Nom affiché. |
| `warbands[].grade` | `core`, `1a`, `1b`, `1c`, `2a` | oui | Grade Broheim. Doit être égal au `grade` du fichier. |
| `warbands[].file` | `warbands/<id>.json` | oui | Chemin relatif à `assets/rules/`. |
| `warbands[].enabled` | booléen | oui | `false` : la bande n'est ni chargée ni proposée. |

## `warbands/<id>.json` — une bande

Schéma : `schema/warband.schema.json`.

| Champ | Type | Obligatoire | Description |
| --- | --- | --- | --- |
| `schemaVersion` | `1` | oui | |
| `id` | id | oui | Identifiant de la bande. |
| `name`, `nameEn` | texte | `name` oui | Nom français, et nom anglais facultatif. |
| `family` | id | non | Regroupe les variantes d'une même bande (ex. `mercenaires` pour Reikland, Middenheim et Marienburg). |
| `grade` | grade | oui | Voir l'index. |
| `source` | texte | oui | Publication d'origine. |
| `startingGold` | entier ≥ 1 | oui | Budget de départ en co (500 par défaut, 600 pour Marienburg). |
| `minWarriors`, `maxWarriors` | entier ≥ 1 | oui | Effectif minimum et maximum. `min ≤ max`. |
| `maxWarriorsModifiers[]` | `{ifHas, add}` | non | L'effectif maximum augmente de `add` si la bande contient le guerrier `ifHas` (ex. Char de la peste : +2). |
| `notes[]` | texte | non | Remarques sur les données (valeurs incertaines…). |
| `specialRules[]` | règle spéciale | oui | Règles de la bande. Peut être vide. |
| `specialSkills` | liste de compétences avec `id`, ou `null` | oui | Liste de compétences propre à la bande. Son `id` est utilisable dans `skillLists`. |
| `extraSkillLists` | `{<id>: {name, skills}}` | non | Listes de compétences supplémentaires de la bande. |
| `spellLists[]` | id | oui | Listes de sorts de `common/spells.json` utilisées par la bande. |
| `heroes[]` | Héros | oui (≥ 1) | Types de Héros. |
| `henchmen[]` | homme de main | oui | Types d'hommes de main. |
| `equipmentLists` | `{<id>: {name, items[]}}` | oui | Listes d'équipement de la bande, avec le prix payé à la création. |
| `purchasableOptions` | `{<id>: liste d'options}` | non | Options payantes (mutations, bénédictions). |

**Règle spéciale** : `{id, name, effect}`. `effect` est un résumé court de l'effet de jeu.

### Héros (`heroes[]`)

| Champ | Type | Obligatoire | Description |
| --- | --- | --- | --- |
| `id`, `name`, `nameEn` | | `id` et `name` oui | |
| `type` | `"hero"` | oui | |
| `min`, `max` | entier | oui | Nombre de Héros de ce type dans la bande (ex. 0-2). |
| `isLeader` | booléen | oui | Chef de la bande. Exactement un type de Héros par bande, avec `min` = `max` = 1. |
| `cost` | entier ≥ 0 | oui | Coût de recrutement en co. |
| `startingXp` | entier ≥ 0 | oui | Expérience de départ. |
| `race` | id | oui | Clé de `progression.json > racialMaximums`. |
| `profile` | profil | oui | Voir « Profil » ci-dessous. |
| `equipmentList` | id ou `null` | oui | Clé de `equipmentLists`. `null` : aucun équipement. |
| `equipmentRestriction` | `{excludeCategories[], excludeItems[]}` | non | Catégories ou objets interdits malgré la liste. |
| `skillLists[]` | id | oui | Listes de compétences accessibles : standard, `specialSkills.id` ou clé de `extraSkillLists`. |
| `spellList` | id | non | Lanceur de sorts : liste utilisée. Doit figurer dans `spellLists` de la bande. |
| `startingSpells` | entier ≥ 1 | non | Sorts ou prières de départ, tirés par le joueur avant la première partie du lanceur (V2-1). Exige `spellList`. Absent : non renseigné (le joueur n'est pas invité à les choisir). |
| `specialRules[]` | règle spéciale | oui | |
| `gainsXp` | booléen | oui | |
| `options` | `{list, min}` | non | Options payantes : clé de `purchasableOptions` et nombre minimum à prendre. |
| `notes` | texte | non | |

### Homme de main (`henchmen[]`)

Mêmes champs que le Héros, sauf `isLeader`, `skillLists`, `spellList` et `startingSpells`. En plus :

| Champ | Type | Obligatoire | Description |
| --- | --- | --- | --- |
| `type` | `"henchman"` | oui | |
| `max` | entier ou `null` | oui | `null` = illimité. |
| `groupMin`, `groupMax` | entier ≥ 1 ; `groupMax` peut être `null` | oui | Taille d'un groupe (1 à 5 en général). `null` = pas de limite (ex. Nurglings). |
| `largeCreature` | booléen | oui | Compte pour 20 points de valeur de bande au lieu de 5. |
| `canBecomeHero` | booléen | oui | `false` : exclu de « Le gars a du talent ». |
| `xpMultiplier` | entier ≥ 2 | non | Il faut ce multiple d'XP pour progresser (Ogre). |
| `ladsGotTalentSkillLists` | `{only[]}` ou `{exclude[]}` | non | Restreint les listes de compétences proposées en cas de promotion. |
| `constraints[]` | contrainte | non | Voir ci-dessous. |

**Contraintes** (`constraints[]`) : `text` (obligatoire) est le message affiché.

| `type` | Champs requis | Sens |
| --- | --- | --- |
| `requires` | `unit` | Ce type exige la présence du guerrier `unit` dans la bande. |
| `maxPerUnits` | `ratio`, `races[]` | Au plus `ratio` de ce type par guerrier des races indiquées. |
| `maxNotMoreThan` | `unit` | Jamais plus de ce type que de guerriers `unit`. |

### Profil

Objet `{M, WS, BS, S, T, W, I, A, Ld}` d'entiers de 0 à 10.

- `M` peut être un jet de dés écrit sous forme de texte (`"2D6"`, ex. Squig des cavernes).
- Un **profil composite** ajoute des éléments nommés, chacun avec des caractéristiques partielles (ex. Char de la peste : `cart`, `wheel`, `horse`, `guardian`). Un profil composite peut n'avoir aucune caractéristique propre. Un profil simple doit avoir les 9.

### Ligne de liste d'équipement (`equipmentLists.<id>.items[]`)

Le prix payé est celui de la liste de la bande, pas celui du catalogue commun.

| Champ | Type | Obligatoire | Description |
| --- | --- | --- | --- |
| `item` | id | oui | Objet de `common/equipment.json`. |
| `cost` | entier ou `null` | oui | Prix en co. `null` seulement avec `costMultiplier`. |
| `firstFree` | booléen | non | Le premier exemplaire est gratuit (dague). |
| `costBrace` | entier | non | Prix de la paire (pistolets). |
| `costMultiplier` | entier ≥ 1 | non | Prix = multiple du prix de l'arme choisie (armes en gromril). |
| `restrictedTo[]` | id | non | Guerriers de la bande autorisés à prendre l'objet. |
| `note` | texte | non | |

### Options payantes (`purchasableOptions.<id>`)

`{name, pricing, pricingNote?, items[]}`. `pricing` vaut `first_normal_then_double` : la première option est au prix indiqué, chaque suivante au double. Chaque option : `{id, name, cost, effect}`.

## `common/equipment.json`

`{schemaVersion, source, note?, items[]}`. Chaque objet :

| Champ | Type | Obligatoire | Description |
| --- | --- | --- | --- |
| `id`, `name` | | oui | |
| `category` | `corps_a_corps`, `tir`, `poudre_noire`, `armure`, `divers` | oui | |
| `cost` | entier ou `null` | oui | Prix de référence du comptoir commercial. |
| `costBrace` | entier | non | Prix de référence de la paire. |
| `firstFree` | booléen | non | |
| `range` | entier ou `null` | non | Portée en pas. |
| `strength` | texte | non | Ex. « Utilisateur +1 », « 4 ». |
| `save` | texte ou `null` | non | Sauvegarde d'armure. |
| `rarity` | `"commun"`, entier (Rare N) ou `null` | oui | `null` : non renseignée dans la source. |
| `rules[]` | texte | oui | Résumés des règles de l'objet. |

## `common/skills.json`

`{schemaVersion, source, note?, lists}`. `lists` : `{<id>: {name, skills[]}}` ; compétence : `{id, name, effect, restriction?}`. Les listes standard sont `combat`, `shooting`, `academic`, `strength` et `speed`.

## `common/spells.json`

`{schemaVersion, source, note?, lists}`. `lists` : `{<id>: {name, isPrayer, spells[]}}`. Sort : `{d6, id, name, difficulty}`. `d6` est le résultat du dé (1 à 6) et chaque liste couvre 1 à 6 exactement une fois. `difficulty` vaut `null` pour un sort automatique.

## `common/progression.json`

| Champ | Description |
| --- | --- |
| `heroThresholds[]`, `henchmenThresholds[]` | Seuils d'XP, strictement croissants. Non utilisés en V1 : le joueur suit lui-même les seuils (SPEC §2.3). |
| `survivalXp` | XP de survie (+1). |
| `heroAdvanceTable[]`, `henchmanAdvanceTable[]` | Tables 2D6, non utilisées en V1 (gains saisis par le joueur). Ligne : `{min, max, result, label, stat?, choices?, split?}`. Les plages couvrent 2 à 12 sans trou ni chevauchement. |
| `result` | `new_skill`, `stat` (exige `stat`), `choice` (exige `choices[]`), `split` (exige `split[]` : second jet D6, plages 1 à 6 → caractéristique), `lads_got_talent`. |
| `henchmanMaxIncreasePerStat` | Un homme de main ne gagne qu'une fois +1 par caractéristique. |
| `ladsGotTalent` | `{maxHeroes, skillListsToChoose, immediateHeroAdvance, rerollIfMaxHeroes}`. |
| `statCapRule` | Texte de la règle des maximums raciaux. |
| `underdogBonus[]` | `{min, max, xp}` : tranches contiguës à partir de 0, seule la dernière a `max: null`. |
| `warbandRating` | `{pointsPerWarrior, pointsPerLargeCreature, plusTotalXp}`. |
| `characteristics` | Libellés français des 9 caractéristiques. |
| `racialMaximums` | `{<race>: {name, M, WS, …, Ld}}`. |

## Contrôles de cohérence (étape 3)

- Index : identifiants uniques ; `id` et `grade` identiques à ceux du fichier de la bande.
- Bande : `minWarriors ≤ maxWarriors` ; exactement un type de Héros chef, avec `min` = `max` = 1 ; identifiants de guerriers uniques ; `min ≤ max` et `groupMin ≤ groupMax` ; profil simple complet.
- Références : `race` → `racialMaximums` ; `equipmentList` → `equipmentLists` ; `item` et `excludeItems` → catalogue d'équipement ; `skillLists` → listes standard ou de la bande ; `spellList` → `spellLists` de la bande ; `spellLists` → `common/spells.json` ; `options.list` → `purchasableOptions` ; `restrictedTo`, `ifHas` et `unit` → guerriers de la bande ; `ladsGotTalentSkillLists` → listes standard.
- Liste d'équipement : pas d'objet en double ; `cost` ou `costMultiplier` renseigné.
- Contraintes : champs requis selon le `type`.
- Sorts : la table D6 couvre 1 à 6 une seule fois ; identifiants uniques.
- Progression : seuils strictement croissants ; tables 2D6 et seconds jets D6 complets et sans chevauchement ; champ requis selon `result` ; tranches d'outsider contiguës.

## Points à confirmer

- Rareté non renseignée (`rarity: null`) pour certains objets divers : `blessed_water`, `holy_relic`, `hunting_arrows`, `squig_prodder`, `mad_cap_mushrooms`.
- Valeurs signalées comme incertaines par la source pour les Nains (voir `notes` dans `chasseurs_de_tresors_nains.json`).
- Statut de grande créature du Char de la peste, non précisé par la source (voir `notes` du guerrier dans `carnaval_du_chaos.json`).

## Ajouter une bande

1. Créer `assets/rules/warbands/<id>.json` selon ce format. Ne jamais inventer une valeur : laisser une note (`notes`) pour toute donnée manquante ou incertaine.
2. Ajouter l'entrée dans `assets/rules/index.json` avec `enabled: true`.
3. Lancer `flutter test` : le test de chargement valide tous les fichiers activés. Mettre à jour la liste attendue dans `test/data/rules/rules_loader_test.dart`.
