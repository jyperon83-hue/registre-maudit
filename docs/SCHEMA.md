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
    progression.json       # seuils d'XP, tables de progression, maximums raciaux, valeur de bande, succession du chef
    injuries.json          # blessures graves (V2-2)
    exploration.json       # exploration et vente de malepierre (V2-2)
    trading.json           # commerce et recrutement entre les parties (V2-2)
    hired_swords.json      # francs-tireurs et étiquettes de bandes (lot B)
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
| `warbands[].grade` | `core`, `1a`, `1b`, `1c`, `2a`, `2b` | oui | Grade Broheim (`2b` : supplémentaire, ex. les Fimirs). Doit être égal au `grade` du fichier. |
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
| `tags` | liste d'ids | oui | Étiquettes de la bande (`humain`, `bien`, `mal`, `chaos`…), déclarées dans `common/hired_swords.json > tags` : elles disent quels francs-tireurs la bande peut engager. Choix d'interprétation listés dans `docs/REMARQUES.md`. |
| `source` | texte | oui | Publication d'origine. |
| `startingGold` | entier ≥ 1 | oui | Budget de départ en co (500 par défaut, 600 pour Marienburg). |
| `minWarriors`, `maxWarriors` | entier ≥ 1 | oui | Effectif minimum et maximum. `min ≤ max`. |
| `maxWarriorsModifiers[]` | `{ifHas, add}` | non | L'effectif maximum augmente de `add` si la bande contient le guerrier `ifHas`, ou un guerrier qui a l'option achetable `ifHas` (ex. Char de la peste : +2 ; Don d'Abhorash : +1). |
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
| `race` | id | oui | Clé de `progression.json > racialMaximums` ou de `racesWithoutMaximums`. |
| `profile` | profil | oui | Voir « Profil » ci-dessous. |
| `equipmentList` | id ou `null` | oui | Clé de `equipmentLists`. `null` : aucun équipement. |
| `equipmentRestriction` | `{excludeCategories[], excludeItems[]}` | non | Catégories ou objets interdits malgré la liste. |
| `skillLists[]` | id | oui | Listes de compétences accessibles : standard, `specialSkills.id` ou clé de `extraSkillLists`. |
| `spellList` | id | non | Lanceur de sorts : liste utilisée. Doit figurer dans `spellLists` de la bande. |
| `startingSpells` | entier ≥ 1 | non | Sorts ou prières de départ, tirés par le joueur avant la première partie du lanceur (V2-1). Exige `spellList`. Absent : non renseigné (le joueur n'est pas invité à les choisir). |
| `specialRules[]` | règle spéciale | oui | |
| `gainsXp` | booléen | oui | |
| `xpMultiplier` | entier ≥ 2 | non | Il faut ce multiple d'XP pour progresser (ex. trolls de la Couvée de Ghurash). |
| `largeCreature` | booléen | non | Grande créature : 20 points de valeur de bande au lieu de 5 (défaut : non). |
| `options` | `{list, min}` | non | Options payantes : clé de `purchasableOptions` et nombre minimum à prendre. |
| `constraints[]` | contrainte | non | Comme pour les hommes de main (V2-5, ex. Écuyers des Chevaliers bretonniens). |
| `notes` | texte | non | |

### Homme de main (`henchmen[]`)

Mêmes champs que le Héros (contraintes comprises), sauf `isLeader`, `skillLists`, `spellList` et `startingSpells`. En plus :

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
| `maxPerUnits` | `ratio`, et `races[]` ou `unit` ou `units[]` | Au plus `ratio` de ce type par guerrier des races indiquées, ou par guerrier des types `unit`/`units[]` (lot C, ex. 0-4 Hommes d'armes par Chevalier). |
| `maxNotMoreThan` | `unit` ou `units[]` | Jamais plus de ce type que de guerriers `unit`. Avec `units[]` (au moins 2 types, jamais avec `unit`), les effectifs des types listés s'additionnent (V2-5). |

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

`{name, pricing, pricingNote?, items[]}`. `pricing` vaut `first_normal_then_double` (la première option au prix indiqué, chaque suivante au double) ou `flat` (chaque option à son prix, V2-5 : marques sacrées, cheval de guerre). Chaque option : `{id, name, cost, effect}`.

## `common/equipment.json`

`{schemaVersion, source, note?, raritySource?, items[], specialRules[]?}`. `raritySource` : source des raretés complétées en V2-2. Chaque objet :

| Champ | Type | Obligatoire | Description |
| --- | --- | --- | --- |
| `id`, `name` | | oui | |
| `category` | `corps_a_corps`, `tir`, `poudre_noire`, `armure`, `divers` | oui | |
| `cost` | entier ou `null` | oui | Prix de référence du comptoir commercial. |
| `costBrace` | entier | non | Prix de référence de la paire. |
| `costMultiplier` | entier ≥ 2 | non | Objet sans prix fixe : multiple du prix de l'arme de base au comptoir (arme en gromril : 4, livre de règles « 4 x Price » ; arme d'ithilmar : 3). Sert au prix de base d'une arme trouvée en exploration. |
| `firstFree` | booléen | non | |
| `range` | entier ou `null` | non | Portée en pas. |
| `strength` | texte | non | Ex. « Utilisateur +1 », « 4 ». |
| `save` | texte ou `null` | non | Sauvegarde d'armure. |
| `rarity` | `"commun"`, entier de 2 à 15 (Rare N) ou `null` | oui | `null` : non renseignée dans la source. Rare 13 à 15 : objets du grade 2b (canon ratling, bras pneumatique, gland magique). |
| `rarityNote` | texte | non | Exceptions de rareté ou prix selon la bande (ex. « Commune pour les Sœurs de Sigmar »). |
| `rules[]` | texte | oui | Résumés des règles de l'objet. |
| `source` | texte | non | Source d'un objet propre à une bande (V2-5). |
| `warbands[]` | id | non | Objet réservé à ces bandes au comptoir (source : « X only »). Absent : toutes les bandes. |

`specialRules[]` (retours de test, 30/12/2026) : glossaire des règles spéciales nommées, affichées avec un « ? ». Chaque entrée : `{id, name, match[], text, source}`. Une règle d'objet (`rules[]`) qui commence par un des libellés de `match` (sans tenir compte de la casse, le plus long l'emportant) reçoit la description `text`. Une règle sans entrée s'affiche seule : son texte se suffit. Contrôle : ids uniques, chaque libellé de `match` commence au moins une règle d'objet.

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
| `leaderSuccession` | Succession du chef (V2-2) : `{source, text, tieRoll, keepsSkillLists, usesLeaderEquipmentList, exceptions[]}`. Exception : `{warband, source?, successor?, collapsesWithoutSuccessor?, noSuccessor?, neverLeader?, learnMagic?, newLeader?, text}`. `successor` : type de Héros qui prend la tête en priorité (ex. Nécromancien) ; `collapsesWithoutSuccessor` : sans lui, la bande s'effondre ; `noSuccessor` : aucun Héros ne prend la tête, la bande attend `newLeader` ; `neverLeader` : types exclus (ex. Wulfen) ; `learnMagic` : le successeur peut apprendre un sort de la liste du chef d'origine au lieu de sa première progression ; `newLeader` `{type, afterGames}` : chef recrutable après `afterGames` parties depuis la mort du chef (ex. Vampire). Sans exception, aucun nouveau chef ne se recrute une fois la bande commencée. |
| `warbandRating` | `{pointsPerWarrior, pointsPerLargeCreature, plusTotalXp}`. |
| `characteristics` | Libellés français des 9 caractéristiques. |
| `racialMaximums` | `{<race>: {name, M, WS, …, Ld}}`. |
| `racesWithoutMaximums` | `{<race>: texte}` : races sans maximums publiés (animaux, créatures, squelettes) ; aucun avertissement de maximum. |

## Tables d'après-partie (V2-2)

Le joueur lance ses dés ; l'application lit le résultat dans ces tables (SPEC §6.3). Chaque fichier a `schemaVersion` et `source`.

### Résultat et effet (communs)

Une ligne de table (`TableResult`) : `{from, to, id?, name, text?, effects[]}`. `from`-`to` est la plage du dé (D6 : 1 à 6 ; D66 : 11 à 66, dizaines et unités de 1 à 6).

Un effet (`TableEffect`) a un `type` et des champs selon ce type :

| `type` | Champs | Sens |
| --- | --- | --- |
| `dead` | | Le guerrier meurt. |
| `multiple` | `roll`, `reroll[]` | Relancer `roll` fois sur la table, en relançant les résultats dont l'`id` est dans `reroll`. |
| `stat` | `stat`, `value` | Modificateur d'une caractéristique (ex. `M`, `-1`). |
| `missGames` | `games` | Parties manquées (`1`, `D3`). |
| `loseEquipment`, `captured`, `note` | | Équipement perdu, capturé, effet seulement noté. |
| `xp` | `value`, `who?` | XP gagnés ; `who` : `leader` ou `heroes`. |
| `gold`, `shards` | `roll`, `minRoll?` | Couronnes ou fragments (`D6x10`, `D3`…). `minRoll` : seulement sur un D6 ≥ cette valeur. |
| `item` | `name`, `item?`, `baseItem?`, `pair?`, `count?`, `minRoll?` | Objet trouvé, mis en réserve ; `item` : id du catalogue, absent si l'objet n'y est pas (il devient alors un objet libre à son `name`). `baseItem` : arme de base d'un objet à `costMultiplier` (ex. hache en gromril : `gromril_weapon` sur `axe`). |
| `roll` | `roll`, `results[]` | Jet secondaire et sa table. |
| `choice` | `options[]` | Choix ou issue d'un test. Option : `{name, text?, effects[], onlyFor?, notFor?}` (ids de bandes). |
| `explorationBonus` | `dice` | Dés d'exploration en plus. |

### `common/injuries.json`

`{henchmen: {roll, deadMax, text}, heroes[]}`. Un homme de main hors de combat meurt sur un D6 de 1 à `deadMax`. `heroes` : table D66 des blessures graves des Héros, chaque ligne avec un `id`.

### `common/exploration.json`

| Champ | Description |
| --- | --- |
| `dice` | `{perSurvivingHero, winnerBonus, max, text}` : dés d'exploration. |
| `shards[]` | `{min, max, shards}` : fragments selon le total des dés ; tranches contiguës à partir de 1, la dernière avec `max: null`. |
| `multiplesRule` | Texte de la règle des doubles, triples… |
| `locations[]` | `{dice, id, name, text, effects[]}` : un lieu par multiple (`[3, 3]`, `[5, 5, 5]`…). |
| `wyrdstoneSale` | `{oncePerPostBattle, text, warriorBrackets[], rows[]}`. Tranche d'effectif : `{min, max}` (la dernière `max: null`). Ligne : `{shards, orMore?, gold[]}`, une valeur d'or par tranche. |

### `common/trading.json`

| Champ | Description |
| --- | --- |
| `rareItems` | `{roll, text, onePerHero, outOfActionCannotSearch, modifiers[], variablePriceText}`. Modificateur : `{skill, value, text}`. |
| `selling` | `{fraction: {numerator, denominator}, text}` : revente à moitié prix. |
| `newHenchmen` | `{xpRoll, goldPerXp, text}` : recrues d'un groupe qui a de l'XP. |
| `noSecondLeader`, `deadEquipmentLost` | Booléens de règle. |

## `common/hired_swords.json` (francs-tireurs, lot B)

Source : pages « Hired Swords » de mordheimer.pages.dev (Core, 1a, 1b, 1c, 2a) ; textes résumés en français.

| Champ | Description |
| --- | --- |
| `rules` | `{source, text[]}` : règles générales (Livre de règles, « Hired Swords »), affichées à l'écran d'engagement. |
| `tags` | Étiquettes des bandes : id → libellé. |
| `hiredSwords[]` | Un franc-tireur (champs ci-dessous). |

| Champ d'un franc-tireur | Type | Requis | Description |
| --- | --- | --- | --- |
| `id`, `name`, `nameEn`, `grade`, `source` | | oui | Identité, grade Broheim et source (publication ; page du site). |
| `hireCost` | entier ou `null` | oui | Prix d'engagement en co ; `null` s'il ne se paie pas en or (`hireNote`, ex. Vieux prospecteur : 2 trésors). Un prix variable (Ninja : 70 + 3D6) est saisi par le joueur. |
| `upkeep` | entier ou `null` | oui | Entretien en co après chaque bataille ; `null` s'il n'y en a pas ou s'il ne se paie pas en or (`upkeepNote`). |
| `rating` | entier ou `null` | oui | Points de valeur de bande, plus 1 par point d'XP ; `null` : comme un Héros (5 + XP). |
| `race` | id ou `null` | oui | Race des maximums raciaux ; `null` si la source n'en donne pas (aucun avertissement). |
| `profile` | profil | oui | 9 caractéristiques entières. |
| `hiredBy` | objet | oui | `{any, tags[], warbands[], exceptTags[], exceptWarbands[], text}` : autorisé si `any`, ou une étiquette de `tags`, ou une bande de `warbands` ; sauf une étiquette de `exceptTags` ou une bande de `exceptWarbands`. `text` : texte de la source. |
| `costVariants[]` | | non | `{text, hireCost?, upkeep?, ifRace?, ifTags?, ifWarbands?}` : prix ou entretien différent si la bande compte un guerrier de cette race, a cette étiquette ou est cette bande (ex. Tueur de trolls : 20 co avec un Elfe). |
| `excludes` | ids | non | Francs-tireurs incompatibles (ex. Bandit de grand chemin et Garde des routes). |
| `equipment`, `equipmentNote` | | oui, non | Objets fournis (catalogue) et le reste en texte (choix, objets hors catalogue). |
| `skillLists`, `skillNote`, `specialSkills[]` | | oui, non, non | Listes de compétences, précisions, et compétences propres (`{id, name, effect, restriction}`, liste `franc_tireur_<id>`). |
| `spellList`, `startingSpells` | | non | Liste de sorts (`common/spells.json`) et nombre de sorts de départ. |
| `specialRules[]`, `companions[]` | | oui, non | Règles spéciales `{id, name, effect}` ; montures et animaux `{name, profile, note}` (affichés). |
| `gainsXp`, `startingXp`, `largeCreature` | | oui, non, non | Comme pour un guerrier. |
| `countsAsHero` | booléen | non | Remplace un Héros (Prêtre de Morr, Prêtre-loup) : compte parmi les 6 Héros et dans l'effectif. |
| `leavesAfterBattle` | booléen | non | Engagé pour une seule bataille (Ninja, Mage elfe). |
| `warbandSizeBonus` | entier | non | Effectif maximum augmenté (Éclaireur halfling : +1). |
| `notes`, `todo` | texte | non | Précisions ; donnée manquante dans la source. |

## Contrôles de cohérence (étape 3)

- Index : identifiants uniques ; `id` et `grade` identiques à ceux du fichier de la bande.
- Bande : `minWarriors ≤ maxWarriors` ; exactement un type de Héros chef, avec `min` = `max` = 1 ; identifiants de guerriers uniques ; `min ≤ max` et `groupMin ≤ groupMax` ; profil simple complet.
- Références : `race` → `racialMaximums` ; `equipmentList` → `equipmentLists` ; `item` et `excludeItems` → catalogue d'équipement ; `skillLists` → listes standard ou de la bande ; `spellList` → `spellLists` de la bande ; `spellLists` → `common/spells.json` ; `options.list` → `purchasableOptions` ; `restrictedTo`, `unit` et `units` → guerriers de la bande ; `ifHas` → guerriers ou options achetables de la bande ; `warbands` des objets → bandes de l'index ; `ladsGotTalentSkillLists` → listes standard.
- Liste d'équipement : pas d'objet en double ; `cost` ou `costMultiplier` renseigné.
- Contraintes (Héros et hommes de main) : champs requis selon le `type` ; `units` seulement pour `maxNotMoreThan`, sans `unit`.
- Sorts : la table D6 couvre 1 à 6 une seule fois ; identifiants uniques.
- Après-partie : la table D66 des Héros et chaque jet secondaire couvrent toutes les valeurs du dé une seule fois ; champs requis selon le type d'effet ; `item` → catalogue (et `pair` seulement pour un objet vendu par paire) ; `reroll` → ids de la table ; `onlyFor`, `notFor`, `leaderSuccession.exceptions[].warband` → bandes de l'index ; `successor`, `neverLeader`, `newLeader.type` → Héros de la bande, `newLeader.type` → type chef ; `collapsesWithoutSuccessor` demande `successor`, `noSuccessor` demande `newLeader`, `learnMagic` demande un chef avec une liste de sorts ; un lieu par multiple de 2 à 6 dés ; tranches de malepierre et d'effectif contiguës ; une valeur d'or par tranche d'effectif.
- Francs-tireurs : ids uniques ; `tags` des bandes → `tags` du fichier ; `hiredBy` et `costVariants` → étiquettes et bandes de l'index, `ifRace` → races ; une variante a un prix ou un entretien ; `excludes` → francs-tireurs ; `equipment` → catalogue ; `skillLists` → listes standard ; `spellList` → `common/spells.json`, et `startingSpells` demande `spellList` ; `race` → races.
- Progression : seuils strictement croissants ; tables 2D6 et seconds jets D6 complets et sans chevauchement ; champ requis selon `result` ; tranches d'outsider contiguës.

## Points à confirmer

- Valeurs signalées comme incertaines par la source pour les Nains (voir `notes` dans `chasseurs_de_tresors_nains.json`).
- Statut de grande créature du Char de la peste, non précisé par la source (voir `notes` du guerrier dans `carnaval_du_chaos.json`).

## Ajouter une bande

1. Créer `assets/rules/warbands/<id>.json` selon ce format. Ne jamais inventer une valeur : laisser une note (`notes`) pour toute donnée manquante ou incertaine.
2. Ajouter l'entrée dans `assets/rules/index.json` avec `enabled: true`.
3. Lancer `flutter test` : le test de chargement valide tous les fichiers activés. Mettre à jour la liste attendue dans `test/data/rules/rules_loader_test.dart`.
