# Données de règles — format des fichiers JSON

Données de référence en lecture seule pour l'application (V1 : 13 bandes Core + 1a, soit 15 listes).
Toutes les valeurs de jeu proviennent du Mordheimer's Information Centre (mordheimer.pages.dev). Ce site reprend le livre de règles Mordheim, le Town Cryer et Empire in Flames.
Les textes d'effet sont des résumés courts : l'application ne doit afficher aucun texte d'ambiance de Games Workshop.

## Arborescence

```
assets/rules/
  index.json                 # liste des bandes disponibles (id, nom, grade, fichier, enabled)
  common/
    equipment.json           # catalogue des objets (id, nom, catégorie, prix de référence, rareté, profil)
    skills.json              # 5 listes de compétences standard
    spells.json              # 7 listes de sorts et prières (table D6 + difficulté)
    progression.json         # seuils d'XP, tables de progression, maximums raciaux, valeur de bande
  warbands/
    <id>.json                # une bande par fichier
```

## Conventions

- **Profils** : clés `M, WS, BS, S, T, W, I, A, Ld` (libellés FR dans `progression.json > characteristics`).
- **Limites** : `min` / `max` par type de guerrier ; `max: null` = illimité.
- **Hommes de main** : `groupMin` / `groupMax` (1 à 5 ; `null` = pas de limite, ex. Nurglings).
- **Prix** : le prix payé est celui de la **liste d'équipement de la bande** (`equipmentLists.<id>.items[].cost`), pas celui du catalogue commun.
  - `firstFree: true` : le premier exemplaire est gratuit (dague).
  - `costBrace` : prix de la paire (pistolets).
  - `restrictedTo` : ids des guerriers autorisés à prendre l'objet.
  - `costMultiplier` : prix = multiple du prix de l'arme choisie (armes en gromril).
- **Restrictions d'équipement par guerrier** : `equipmentRestriction.excludeCategories` (`tir`, `poudre_noire`, `armure`…) ou `excludeItems`.
- **Expérience** :
  - `gainsXp: false` : animaux, démons, morts-vivants sans esprit, grandes créatures concernées.
  - `xpMultiplier: 2` : il faut deux fois plus d'XP pour progresser (Ogre d'Ostland).
  - `canBecomeHero: false` : exclu de « Le gars a du talent ».
- **Valeur de bande** : `largeCreature: true` compte pour 20 points au lieu de 5.
- **Compétences** : `skillLists` contient des ids de `common/skills.json`, l'id de `specialSkills` de la bande ou une clé de `extraSkillLists`.
- **Options payantes** (mutations, bénédictions) : `purchasableOptions`, avec `pricing: first_normal_then_double`. Elles sont référencées par `options.list` sur le guerrier, `options.min` donnant le nombre minimum.
- **Contraintes** : `constraints[]` (`requires`, `maxPerUnits`, `maxNotMoreThan`), avec un texte `text` lisible.
- **Dés** : l'application ne lance jamais de dés. Les tables de `progression.json` et `spells.json` s'appliquent au résultat saisi par le joueur.

## Points à confirmer (voir le cahier des charges)

- Seuils d'XP des Héros et des Hommes de main (`progression.json > heroThresholds / henchmenThresholds`).
- Rareté de certains objets divers (`rarity: null`).
- Valeurs signalées comme incertaines par la source pour les Nains (voir `notes` dans `chasseurs_de_tresors_nains.json`).
