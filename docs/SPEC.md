# Cahier des charges — Application mobile de gestion de bandes Mordheim

Dec 2, 2026 · @Jean Yves

## 1. Contexte et objectif

L'objectif est une application mobile Android (iOS envisagé plus tard) qui remplace la feuille de bande papier de Mordheim : créer une bande conforme aux règles, puis la faire évoluer partie après partie pendant une campagne.

Mordheim est un jeu d'escarmouche Games Workshop (1999). Chaque joueur recrute une bande avec un budget de départ, joue des scénarios, puis gère sa bande entre les parties : blessures, expérience, revenus, achats. Cette gestion est fastidieuse sur papier et sujette aux erreurs de calcul. L'application doit les automatiser.

L'esprit visé est celui des applications de gestion d'équipes Blood Bowl : une fiche par bande, un historique, et des règles appliquées automatiquement.

**Cible** : application publique, publiée sur le Google Play Store (compte développeur déjà créé), puis éventuellement l'App Store dans une version ultérieure.

**Réalisation** : le développement sera confié à Claude Code. Ce document sert de spécification de référence ; il sera déposé dans le dépôt de code (par exemple `docs/SPEC.md`), avec un `CLAUDE.md` qui renvoie vers lui.

## 2. Règles Mordheim à implémenter

L'application doit appliquer quatre blocs de règles : la création de bande, l'équipement, la progression et la séquence post-bataille. Les valeurs ci-dessous viennent du livre de règles (version révisée de 2005) ; les règles propres à chaque bande les surchargent.

### 2.1 Création de bande

| Règle | Valeur par défaut | Surchargeable par la bande |
| --- | --- | --- |
| Budget de départ | 500 couronnes d'or (co) | Oui (ex. Marienburg : 600 co) |
| Effectif minimum | 3 figurines | Non |
| Effectif maximum | Défini par la bande (15 à 20 selon les listes) | Oui |
| Chef | Exactement 1 | Non |
| Héros au total | 6 maximum, chef inclus | Oui, plus limite par type (0-1, 0-2…) |
| Hommes de main | Achetés par groupes de 1 à 5, équipement identique dans le groupe | Oui (certains types sans limite, certains sans XP) |
| Or non dépensé | Versé au trésor de la bande | Non |

Chaque figurine a un profil à 9 caractéristiques : M, CC, CT, F, E, PV, I, A, Cd. Chaque race a des maximums (ex. Humain 4/6/6/4/4/3/6/4/9, Nain 3/7/6/4/5/3/5/4/10).

### 2.2 Équipement

- Corps à corps : 2 armes maximum, plus une dague gratuite.
- Tir : 2 armes différentes maximum ; une paire de pistolets compte pour une arme.
- Armures : selon la liste d'équipement de la bande.
- Chaque type de guerrier n'accède qu'à sa liste d'équipement (ex. liste Héros / liste Tireurs).
- Objets rares : achetables à la création ; ensuite seulement via un jet de rareté.
- Les hommes de main n'utilisent pas l'équipement spécial trouvé en campagne, sauf exception.

### 2.3 Expérience et progression

- +1 XP pour chaque survivant d'une bataille, plus les XP du scénario (chef vainqueur, ennemis mis hors de combat…). Le joueur saisit le total gagné ; l'application propose +1 de survie par défaut.
- **Progression saisie par le joueur (décision du 2 décembre 2026).** Le joueur suit lui-même les seuils d'XP, lance ses dés et consulte la table de progression du livre de règles. Il saisit ensuite le résultat dans l'application :
  - soit un gain de caractéristique (ex. un Nain obtient +1 A : le joueur saisit +1 en A) ;
  - soit une nouvelle compétence ou un nouveau sort, choisi dans les listes autorisées pour ce guerrier.
- L'application ne détecte pas les seuils et n'applique pas les tables de progression. Elle enregistre chaque gain, recalcule le profil courant (profil de base + gains) et la valeur de bande.
- Un gain saisi pour un groupe d'hommes de main s'applique à tout le groupe.
- Maximums raciaux : si un gain dépasse le maximum de la race, l'application affiche un avertissement mais n'empêche pas la saisie.

L'application ne lance aucun dé.

### 2.4 Séquence post-bataille

Hors périmètre V1, sauf l'attribution de l'expérience (étape 2), traitée en 2.3. **V2 (décision du 29 décembre 2026)** : exploration, vente de malepierre (revenus), recrutement et achats entre les parties, succession du chef. Le joueur lance ses dés et saisit le résultat ; l'application applique la table correspondante (lot V2-4, §6.3).

### 2.5 Blessures graves

En V1, le joueur peut seulement marquer un guerrier comme retiré de la bande (mort ou renvoyé). **V2** : table des blessures graves des Héros (D66) et des hommes de main (D6), appliquée à partir du jet saisi par le joueur (lot V2-4).

### 2.6 Valeur de bande

Valeur = 5 points par guerrier (20 par grande créature, ex. Rat-Ogre) + total des XP. Elle sert au bonus d'outsider et doit être recalculée à chaque modification.

Sources : [Starting a Warband](https://mordheimer.pages.dev/docs/warbands/starting-a-warband), [Campaigns](https://mordheimer.pages.dev/docs/campaigns), [Experience](https://mordheimer.pages.dev/docs/campaigns/experience), [Income](https://mordheimer.pages.dev/docs/campaigns/income).

## 3. Catalogue des bandes jouables

Le site Broheim recense 70 bandes, classées par grade de fiabilité. La V1 vise les 13 bandes du livre de règles (Core) et du grade 1a, soit 15 listes en comptant les 3 variantes de Mercenaires, toutes jugées officielles lors de la révision des règles de 2005. Les grades 1b à 2a seront ajoutés ensuite, sous forme de fichiers de données, sans modifier le code.

Les données de 14 bandes sont déjà modélisées en JSON (Skaven du Clan Eshin, Culte des Possédés, Chasseurs de trésors nains, etc.). Ce fichier existant sert de point de départ, sans nouveau document source. Les Ostermarkers (grade 1b), non saisis, sont hors périmètre V1.

| Grade | Signification |
| --- | --- |
| Core | Livre de règles Mordheim |
| 1a | Publié par GW/Fanatic, déclaré officiel en 2005 |
| 1b | Publié par GW/Fanatic, non officiel, qualité professionnelle |
| 1c | Expérimental, validé par des auteurs de bandes 1a/1b |
| 2a | Créé et testé par des fans, compatible avec le grade 1 |

### 3.1 Périmètre V1 : Core et 1a (13 bandes)

| Bande | Race | Source | Grade |
| --- | --- | --- | --- |
| Culte des Possédés | Humain du Chaos | Livre de règles | Core |
| Mercenaires de Reikland | Humain | Livre de règles | Core |
| Mercenaires de Middenheim | Humain | Livre de règles | Core |
| Mercenaires de Marienburg | Humain | Livre de règles | Core |
| Sœurs de Sigmar | Humain | Livre de règles | Core |
| Skaven (Clan Eshin) | Skaven | Livre de règles | Core |
| Morts-vivants | Mort-vivant | Livre de règles | Core |
| Chasseurs de sorcières | Humain | Livre de règles | Core |
| Averlanders | Humain | Town Cryer 10 | 1a |
| Hommes-bêtes pillards | Homme-bête | Empire in Flames | 1a |
| Carnaval du Chaos | Humain du Chaos / Démon | Empire in Flames | 1a |
| Chasseurs de trésors nains | Nain | Town Cryer 4 | 1a |
| Kislevites | Humain | Town Cryer 16 | 1a |
| Horde orque | Orques et gobelins | Town Cryer 6 | 1a |
| Ostlanders | Humain | Town Cryer 11 | 1a |

Les trois Mercenaires partagent une liste de base et diffèrent par une règle spéciale (Reikland : +1 CT pour les Tireurs ; Middenheim : +1 F pour le Capitaine et les Champions ; Marienburg : 600 co de départ et bonus aux jets de rareté — à vérifier sur le livre de règles). Le modèle de données doit gérer ces variantes d'une même bande.

### 3.2 Grade 1b (23 bandes, lot 2)

| Bande | Race | Source |
| --- | --- | --- |
| Amazones (Lustrie) | Humain | Town Cryer 15 |
| Amazones (Mordheim) | Humain | Town Cryer 23 |
| Pilleurs de tombes arabiens | Humain | Town Cryer 20 |
| Orques noirs | Orques et gobelins | Nemesis Crown |
| Chevaliers bretonniens | Humain | Town Cryer 8 |
| Elfes noirs | Elfe noir | Town Cryer 12 |
| Rôdeurs nains | Nain | Nemesis Crown |
| Gobelins des forêts | Gobelin | Nemesis Crown |
| École d'artillerie de Nuln | Humain | Nemesis Crown |
| Bandits du Hochland | Humain | Nemesis Crown |
| Chasseurs cornus | Humain | Nemesis Crown |
| Éclaireurs impériaux | Humain | Nemesis Crown |
| Hommes-lézards | Homme-lézard | Town Cryer 11 |
| Mootlanders | Halfling | Citadel Journal 36 |
| Explorateurs nordiques | Humain du Chaos | Town Cryer 13 |
| Ostermarkers | Humain | Fanatic Online 19 |
| Hors-la-loi de la forêt de Stirwood | Humain | Town Cryer 29 |
| Pirates | Humain | Town Cryer 9 |
| Gladiateurs (Pit Fighters) | Toutes | Town Cryer 21 |
| Guerriers fantômes | Haut-elfe | Town Cryer 10 |
| Skaven du Clan Pestilens | Skaven | Town Cryer 29 |
| Tiléens (Miragliano, Remas, Trantio) | Humain | Town Cryer 14 |
| Gardiens des tombes | Mort-vivant | Town Cryer 18 |

### 3.3 Grades 1c et 2a (lot 3, optionnel)

- **1c (14 bandes)** : Moines guerriers de Cathay, Nains du Chaos (Black Dwarfs), Garde de la chapelle bretonnienne, Cour des Plaisirs profanes, Pillards lustriens, Mangeurs d'hommes, Maraudeurs du Chaos, Caravanes marchandes, Gobelins de la nuit (2 versions), Explorateurs nordiques (Cathay), Cavalcade maudite, Morts sans repos, Fils d'Hashut.
- **2a (19 bandes)** : Arpenteurs de rêves (Culte de Morr), Druchii, Culte des Tueurs nains, Pilleurs de tombes, Halflings, Maîtres de l'horreur, Mazzalupo, Nécrarques, Expédition nipponne, Chasseurs ogres, Ordre de la Jument, Hors-la-loi de Stirwood Redux, Protectorat de Sigmar, Skaven du Clan Moulder, Snotlings, Société des sorciers, Survivants de Strigos, Chasseurs de vampires de Sylvanie, Elfes sylvains d'Athel Loren.

Le grade doit être stocké avec chaque bande, pour permettre un filtre « bandes autorisées dans ma campagne ».

Source : [liste des bandes, Mordheimer's Information Centre](https://mordheimer.pages.dev/docs/warbands) (grades Broheim). Les noms français de ce tableau sont des traductions de travail ; dans l'application, les noms sont ceux des fichiers JSON existants.

## 4. Exigences fonctionnelles

La V1 couvre exclusivement deux usages : créer une bande conforme aux règles, puis la faire progresser en expérience. L'application ne lance jamais de dés : le joueur saisit le résultat de ses propres dés.

| ID | Fonction | Description | Priorité |
| --- | --- | --- | --- |
| F01 | Liste de mes bandes | Accueil : bandes créées avec nom, type, campagne, valeur de bande, trésor | V1 |
| F02 | Créer une bande | Choix du type de bande, nom, budget de départ proposé selon la bande ; rattachement facultatif à une campagne | V1 |
| F03 | Recruter un Héros | Types disponibles avec coût et limite (0-1, 0-2…) ; bouton grisé si limite ou budget atteint | V1 |
| F04 | Recruter un groupe d'hommes de main | Groupe de 1 à 5, ajout ou retrait de membres, équipement commun au groupe | V1 |
| F05 | Équiper | Liste d'équipement propre au type de guerrier ; contrôle 2 armes de mêlée + dague gratuite, 2 armes de tir ; coût multiplié par la taille du groupe | V1 |
| F06 | Validation de la bande | Contrôle en temps réel : 1 chef, 3 figurines minimum, effectif maximum, 6 Héros maximum, trésor jamais négatif ; message clair pour chaque erreur | V1 |
| F07 | Fiche guerrier | Profil courant (M, CC, CT, F, E, PV, I, A, Cd), XP, équipement, compétences, sorts, règles spéciales, statut (actif ou retiré) | V1 |
| F08 | Saisie de l'expérience | Après une partie, saisie des XP gagnés par chaque Héros et groupe ; +1 de survie proposé par défaut, valeur modifiable ; saisie rattachée à une partie de campagne. Les seuils de progression sont suivis par le joueur, pas par l'application | V1 |
| F09 | Progression | Saisie manuelle d'un gain de caractéristique (ex. +1 A) par le joueur, pour un Héros ou tout un groupe d'hommes de main ; profil courant recalculé ; avertissement non bloquant si un maximum racial est dépassé | V1 |
| F10 | « Le gars a du talent » | Promotion manuelle, à l'initiative du joueur, d'un homme de main en Héros (si moins de 6 Héros) ; choix de 2 listes de compétences | V1 |
| F11 | Compétences et sorts | Saisie par le joueur d'une nouvelle compétence, choisie dans les listes autorisées pour ce Héros, ou d'un nouveau sort de sa liste | V1 |
| F12 | Valeur de bande | Recalcul automatique : 5 par guerrier, 20 par grande créature, plus les XP | V1 |
| F13 | Historique de progression | Journal par guerrier : XP gagnés, gains de caractéristiques, compétences et sorts obtenus, avec date et partie ; dernière opération annulable | V1 |
| F14 | Campagnes | Créer une campagne (nom, date de début, notes), y inscrire plusieurs bandes de départ, en ajouter ou en retirer en cours de campagne | V1 |
| F15 | Parties de campagne | Enregistrer une partie : numéro, date, bandes engagées, vainqueur facultatif ; elle sert de repère temporel à la saisie d'XP (F08) | V1 |
| F16 | État de la bande dans le temps | Instantané complet de la bande enregistré à sa création puis après chaque partie ; consultation de la bande « après la partie N », en lecture seule | V1 |
| F17 | Tableau de campagne | Vue d'ensemble : bandes inscrites, parties jouées, valeur de bande et XP totaux de chaque bande, et un graphique de l'évolution de la valeur de bande partie après partie | V1 |
| F18 | Export de la feuille de bande | PDF au format feuille de bande (Héros + hommes de main), à l'état courant ou à une partie donnée | V1 |
| F19 | Sauvegarde et restauration | Export et import JSON d'une bande ou d'une campagne complète (bandes, parties, instantanés) ; sauvegarde automatique Android (Auto Backup) activée | V1 |

**Hors périmètre V1** : lancers de dés virtuels (jamais prévus), blessures graves, exploration et vente de malepierre, revenus, recrutement et achats entre les parties, objets rares, épées à louer, règles maison, synchronisation d'une campagne entre plusieurs téléphones.

**Règles d'ergonomie**

- Utilisable d'une main, pendant une partie, sur un téléphone de 6 pouces.
- Toute action qui dépense de l'or ou tue un guerrier demande une confirmation et peut être annulée (annuler la dernière opération).
- Interface et données en français uniquement.

## 5. Exigences techniques

L'application est développée en Flutter, avec un seul code source pour Android et iOS. Elle fonctionne entièrement hors ligne. La V1 ne cible qu'Android, mais le code ne doit contenir aucune dépendance propre à Android (paquets compatibles iOS, pas de code natif Kotlin sans équivalent iOS), pour pouvoir générer une version iOS sans réécriture. Le principe structurant est la séparation entre **données de règles** (fichiers JSON, en lecture seule), **moteur de règles** (Dart pur, testé) et **données du joueur** (base locale).

### 5.1 Stack

| Composant | Choix | Justification |
| --- | --- | --- |
| Framework | Flutter (Dart 3) | Android et iOS avec un seul code |
| Gestion d'état | Riverpod | Testable, standard Flutter actuel |
| Base locale | SQLite via `drift` | Requêtes typées, migrations de schéma |
| Données de règles | Fichiers JSON dans `assets/rules/` | Ajout d'une bande sans modifier le code |
| Modèles | `freezed` + `json_serializable` | Objets immuables, (dé)sérialisation générée |
| Export PDF | Paquet `pdf` + `printing` | Feuille de bande partageable |
| Tests | `flutter_test`, tests unitaires du moteur | Chaque règle chiffrée couverte |
| Cibles | Android 8.0+ (API 26) en V1 ; iOS 15+ ultérieurement | iOS non livré en V1 mais rendu possible par Flutter |

### 5.2 Architecture du code

```
lib/
  data/
    rules/        # chargement et validation des JSON de règles
    db/           # schéma drift : bandes, guerriers, transactions, parties
  domain/
    models/       # Warband, Warrior, HenchmenGroup, Equipment, Skill, Spell
    engine/       # moteur de règles : validation, coûts, XP, progression
  ui/
    screens/      # liste des bandes, création, fiche, saisie d'XP et progression
    widgets/
  l10n/           # textes FR
assets/rules/
  common/         # équipements, compétences, sorts, maximums raciaux, valeur de bande
  warbands/       # un fichier JSON par bande
test/
  engine/         # tests unitaires du moteur
```

Le moteur de règles ne dépend d'aucun élément d'interface. Il prend un état de bande et une action, et renvoie un nouvel état ou une liste d'erreurs.

### 5.3 Modèle de données de règles (une bande)

Chaque bande est décrite par un fichier JSON. Le format reprend le modèle déjà défini (Guerrier, Bande, Équipement, Magie) ; Claude Code doit le formaliser en schéma JSON et le valider au démarrage.

```json
{
  "id": "skaven_eshin",
  "name": "Skaven du Clan Eshin",
  "grade": "core",
  "source": "Livre de règles",
  "race": "skaven",
  "startingGold": 500,
  "minWarriors": 3,
  "maxWarriors": 20,
  "skillLists": ["combat", "shooting", "academic", "strength", "speed", "skaven_special"],
  "heroes": [
    {
      "id": "assassin_adept",
      "name": "Adepte Assassin",
      "min": 1, "max": 1, "isLeader": true,
      "cost": 60, "startingXp": 20,
      "profile": { "M": 6, "WS": 4, "BS": 4, "S": 4, "T": 3, "W": 1, "I": 5, "A": 1, "Ld": 7 },
      "equipmentList": "eshin_heroes",
      "skillLists": ["combat", "shooting", "academic", "strength", "speed", "skaven_special"],
      "specialRules": ["leader", "perfect_killer"]
    }
  ],
  "henchmen": [
    {
      "id": "giant_rat", "name": "Rat géant",
      "min": 0, "max": null, "cost": 15,
      "gainsXp": false, "largeCreature": false
    }
  ],
  "equipmentLists": { "eshin_heroes": ["dagger", "sword", "fighting_claws", "blowpipe"] },
  "spellList": "magic_of_the_horned_rat",
  "specialRules": []
}
```

Les valeurs de l'exemple illustrent le format ; les valeurs de référence sont celles des fichiers déjà saisis.

### 5.4 Modèle de données joueur (base locale)

| Table | Contenu principal |
| --- | --- |
| `campaigns` | id, nom, date de début, notes, statut (en cours ou terminée) |
| `campaign_games` | id, campagne, numéro de partie, date, bandes engagées, vainqueur facultatif |
| `warbands` | id, campagne (facultatif), nom, type de bande (référence JSON), trésor, date de création, statut (active ou retirée) |
| `warriors` | id, bande, type, nom, est Héros, groupe d'hommes de main, effectif du groupe, XP, statut (actif ou retiré) |
| `warrior_items` | guerrier, objet, quantité |
| `warrior_skills` | guerrier, compétence ou sort, partie d'acquisition |
| `advances` | guerrier, partie, date, XP gagnés, gain saisi (caractéristique et valeur, ou compétence, ou sort) |
| `transactions` | bande, date, type (recrutement, achat d'équipement), montant, libellé |
| `warband_snapshots` | bande, partie (0 = création), date, valeur de bande, état complet de la bande sérialisé en JSON |

Un instantané est une copie figée de la bande : il n'est jamais modifié après coup. Annuler la dernière opération (F13) n'agit que sur l'état courant, avant l'enregistrement de l'instantané de la partie.

Le profil courant d'un guerrier est **calculé** : profil de base (JSON) + progressions. Il n'est jamais saisi en dur, pour garder la traçabilité.

### 5.5 Exigences non fonctionnelles

- Hors ligne complet ; aucune donnée envoyée sur Internet en V1. Le lot D échange des données seulement sur le réseau local (Wi-Fi commun ou partage de connexion), sans serveur extérieur ni Internet.
- Démarrage en moins de 2 secondes sur un téléphone milieu de gamme.
- Aucune perte de données : écriture transactionnelle, migrations de schéma testées.
- Pas de texte ni d'illustration copiés des livres GW dans l'application publiée : noms, coûts et profils uniquement, sans les textes d'ambiance (point de vigilance pour la publication sur les stores).

## 6. Lotissement, livrables et critères d'acceptation

Le développement avance en 6 lots courts. Chaque lot se termine par une version installable et des tests verts ; on ne passe au lot suivant qu'après validation de l'utilisateur.

| Lot | Contenu | Critères d'acceptation |
| --- | --- | --- |
| L0 — Socle | Projet Flutter, structure de dossiers, `CLAUDE.md`, schéma JSON des bandes, chargement et validation des JSON existants | `flutter analyze` sans erreur ; les 13 bandes V1 se chargent ; un fichier invalide produit une erreur lisible |
| L1 — Moteur de création | Calcul des coûts, limites Héros et hommes de main, équipement autorisé, validation de bande (Dart pur) | Tests unitaires : bande valide, chef manquant, 7 Héros, budget dépassé, arme hors liste, groupe de 6 refusés |
| L2 — Écrans de création | F01 à F07 + persistance SQLite | Créer une bande Skaven de 500 co sur téléphone, fermer l'app, la retrouver intacte |
| L3 — Expérience et progression | F08 à F13 : saisie d'XP, saisie manuelle des gains de caractéristiques, compétences et sorts, « Le gars a du talent », historique | Tests unitaires : un gain saisi (ex. +1 A) modifie le profil courant d'un Héros et de tout un groupe ; avertissement au-delà du maximum racial ; compétence hors des listes autorisées refusée ; annulation de la dernière opération ; aucun dé lancé par l'application |
| L4 — Campagnes et historique | F14 à F17 : campagnes, parties, instantanés, tableau de campagne | Campagne de 4 bandes sur 5 parties : l'état de chaque bande après la partie 2 est consultable et identique à ce qu'il était ; le graphique montre 6 points par bande (création + 5 parties) |
| L5 — Export et sauvegarde | F18 et F19 : PDF, import/export JSON d'une bande ou d'une campagne | Export d'une campagne puis import sur un autre téléphone : bandes, parties et instantanés identiques ; PDF lisible sur une page A4 |
| L6 — Publication | Icône, nom, mention « non officielle », politique de confidentialité, build signé, fiche Play Store | Build release installé en test interne Play Console |

Les fonctions hors périmètre (section 4) et les bandes des grades 1b à 2a feront l'objet de versions ultérieures.

### 6.3 Lots V2 (décidés le 29 décembre 2026, avant la publication L6)

Les données des nouvelles règles sont saisies depuis les sites cités dans ce document (Mordheimer's Information Centre, Broheim), avec leur source ; aucune valeur n'est inventée.

| Lot | Contenu | Critères d'acceptation |
| --- | --- | --- |
| V2-1 — Petits ajouts | Partage de bande simplifié (bouton « Partager » : PDF ou fichier de bande) ; parties libres notées (date, adversaire, résultat, notes), sans effet sur la bande ; sorts de départ des lanceurs de sorts, choisis par le joueur après son jet de dé, demandés à la première partie du lanceur | Une partie libre enregistrée ne change ni la bande ni sa valeur, et survit à une sauvegarde puis un import ; un sorcier engagé dans sa première partie sans sort est signalé, et son sort de départ choisi n'a pas besoin d'XP |
| V2-2 — Données des tables | Tables des blessures graves, d'exploration, de vente de malepierre, règles de rareté et de commerce, succession du chef, rareté manquante des objets | Les nouveaux fichiers se chargent et sont validés (schéma et cohérence) ; chaque valeur cite sa source |
| V2-3 — Trésor et achats entre les parties | Journal d'or de la bande (revenus, ventes, achats, recrutements) ouvert à la première partie sur le trésor restant ; trésor = somme du journal (avant : budget − dépenses) ; réserve d'équipement ; recrues d'un groupe expérimenté (2D6, +2 co par XP) ; vente à moitié prix une fois la bande commencée ; objets rares avec jet de rareté saisi | Tests : revenu ajouté au trésor ; objet revendu à moitié prix ; objet rare refusé si le jet est insuffisant ; aucun dé lancé |
| V2-4 — Séquence d'après-partie | Assistant à la clôture d'une partie : blessures graves, XP, exploration, vente, achats, succession du chef | Tests : chaque résultat de la table D66 produit l'effet attendu ; homme de main mort sur 1-2 ; malepierre et revenus conformes aux tables ; nouveau chef désigné reconnu par la validation ; l'instantané de la partie reflète l'après-partie |
| V2-5 — Bandes du grade 1b | Les 23 bandes de §3.2, filtre des bandes par grade à la création | Les 23 bandes se chargent ; une bande remplie au maximum de chaque liste tient sur une page A4 |

### 6.4 Lot D : campagne partagée en réseau local (décidé le 30 décembre 2026)

Un joueur (l'organisateur) ouvre une campagne en réseau local : son téléphone en garde la référence (parties, instantanés) et la sert sur le Wi-Fi commun ou le partage de connexion d'un téléphone. Les autres joueurs voient la campagne ouverte, entrent son code à 6 chiffres et y inscrivent leur bande. Chaque téléphone garde une copie complète de la campagne ; chaque joueur ne modifie que ses propres bandes, celles des autres sont visibles en entier, en lecture seule.

| Étape | Contenu | Critères d'acceptation |
| --- | --- | --- |
| D1 — Données et synchronisation | Base v9 : bande distante (lecture seule), campagne partagée (rôle, code, adresse) ; paquet de synchronisation (campagne, parties, instantanés, bandes) et sa fusion, en Dart pur | Tests : une bande distante reçue est créée puis remplacée par sa version suivante ; une bande locale n'est jamais écrasée par un paquet reçu ; parties et instantanés fusionnés sans doublon ; migration v8 → v9 testée |
| D2 — Transport | Serveur HTTP local sur le téléphone de l'organisateur, découverte mDNS (Bonjour), code de campagne, saisie manuelle de l'adresse en secours ; aucun serveur extérieur | Tests (boucle locale) : un joueur rejoint avec le bon code, est refusé avec un mauvais ; il reçoit la campagne et envoie sa bande |
| D3 — Écrans et déroulé | Ouvrir ou rejoindre une campagne, état de la connexion ; n'importe quel joueur déclare une partie (l'organisateur la contrôle et la diffuse) ; chaque joueur fait l'après-partie de sa bande, envoyée à la fin ; la partie se clôture quand toutes les bandes engagées l'ont envoyée (ou par l'organisateur, avec la dernière version reçue) ; bandes adverses consultables en lecture seule | Parcours testé : deux appareils simulés, une partie déclarée par un joueur, après-partie de chacun, instantanés identiques sur les deux copies |

### 6.1 Livrables attendus de Claude Code

- Code source dans un dépôt Git, un commit par étape logique, messages explicites.
- `CLAUDE.md` à la racine : commandes (build, test, lint), architecture, conventions, renvoi vers ce cahier des charges.
- Schéma JSON des fichiers de bande, documenté champ par champ.
- Tests unitaires du moteur de règles, avec un taux de couverture du dossier `domain/engine` d'au moins 80 %.
- Code commenté : chaque règle de jeu implémentée référence sa source dans un commentaire (ex. `// Livre de règles : table de progression des Héros`).
- `README.md` : installation, lancement, ajout d'une nouvelle bande.

### 6.2 Règles de travail pour Claude Code

- Lire ce document et le `CLAUDE.md` avant chaque lot.
- Ne jamais inventer une valeur de règle (coût, profil, limite) : si une donnée manque, la signaler et laisser un `TODO` explicite.
- Lancer `flutter analyze` et `flutter test`, et les faire passer, avant de déclarer un lot terminé.
- Présenter un résumé en fin de lot : ce qui est fait, ce qui reste, les écarts par rapport à la spécification.

## 7. Points ouverts

Huit décisions sont prises ; les autres points restent à trancher avant ou pendant le lot L0.

**Décisions prises**

| Sujet | Décision |
| --- | --- |
| Périmètre fonctionnel | V1 : création de bande et progression en expérience. **V2 (29 décembre 2026)** : séquence d'après-partie (blessures graves, exploration, revenus, recrutement et achats, succession du chef), parties libres, sorts de départ, bandes 1b (§6.3). Toujours aucun lancer de dés virtuel. |
| Tables d'après-partie | Décision du 29 décembre 2026 : le joueur lance ses dés et saisit le résultat ; l'application applique les tables des blessures graves, d'exploration et de vente de malepierre. La progression (seuils d'XP, table de progression) reste saisie à la main. |
| Trésor après le début de campagne | Lot V2-3 : à la première partie (automatique en campagne, bouton « Commencer la campagne » sinon), le trésor restant ouvre un journal d'or ; chaque achat, vente, recrutement, revenu ou ajustement y est une ligne, annulable. Plus de remboursement : objet retiré vendu à moitié prix ou mis en réserve, guerrier retiré de la bande (mort ou renvoyé). |
| Sorts de départ | Décision du 29 décembre 2026 : le joueur lance son dé et choisit le sort obtenu dans la liste ; l'application le demande à la première partie du lanceur de sorts. |
| Parties libres | Décision du 29 décembre 2026 : une partie hors campagne est seulement notée (date, adversaire, résultat) ; elle ne modifie pas la bande. |
| Progression | Saisie manuelle (2 décembre 2026) : le joueur suit les seuils d'XP et lance les dés ; il saisit le gain obtenu (caractéristique, compétence ou sort). L'application ne détecte pas les seuils et n'applique pas les tables de progression. |
| Campagnes et historique | Les bandes et leur évolution sont sauvegardées dans le temps (un instantané par partie). Une campagne regroupe plusieurs bandes de départ. |
| Périmètre des bandes | V1 limitée aux 13 bandes Core + 1a (15 listes avec les variantes de Mercenaires). Les autres bandes déjà saisies restent dans le dépôt mais ne sont pas activées en V1. |
| Sources des bandes | Aucun nouveau document source : Claude Code part des fichiers JSON existants. Les Ostermarkers (grade 1b) sont hors périmètre. |
| Campagne partagée (lot D, 30/12/2026) | Réseau local seulement (Wi-Fi commun ou partage de connexion). N'importe quel joueur déclare une partie ; une bande est envoyée aux autres à la fin de son après-partie (et à chaque reconnexion) ; les bandes adverses sont visibles en entier, en lecture seule. |
| Fimirs (retours de test, 29/12/2026) | Ajoutés à la demande de l'utilisateur, hors des grades prévus : « Lords of the Marsh », grade 2b (supplémentaire) sur Broheim. Le grade `2b` est ajouté au format. |
| Sources des bandes 1b (V2-5, 29/12/2026) | 22 bandes saisies depuis mordheimer.pages.dev, les Ostermarkers depuis Fanatic Online 19 (Broheim) : liste des Mercenaires du livre de règles et règles propres. Trous signalés dans `docs/REMARQUES.md`. |
| Langue | Français, pour l'interface comme pour les données (noms des bandes, guerriers, équipements, compétences). |
| Plateforme | Android uniquement en V1. iOS n'est pas développé ni publié pour l'instant, mais le code reste compatible pour le faire plus tard. |
| Diffusion | Application publique, publiée sur le Google Play Store, avec les données des bandes intégrées (stratégie B ci-dessous). Le risque de retrait est accepté. |

**Risque majeur lié à la publication publique**

Les règles de propriété intellectuelle de Games Workshop (mises à jour en 2021) interdisent aux particuliers de créer des jeux ou des applications basés sur leurs personnages et univers sans licence ([Spikey Bits](https://spikeybits.com/lookout-youtube-gw-just-updated-their-ip-guidelines/)). Les anciennes règles pour les sites de fans interdisaient déjà d'afficher des règles ou des profils copiés de leurs publications ([Dakka Dakka](https://www.dakkadakka.com/dakkaforum/posts/blog/799841.page)). Une application publique qui embarque les noms, profils et coûts des bandes Mordheim s'expose donc à un retrait du Play Store sur demande de GW. Trois stratégies sont possibles :

| Stratégie | Principe | Risque | Impact sur le projet |
| --- | --- | --- | --- |
| A — Moteur générique + données importées | L'app publiée ne contient aucune donnée GW ; le joueur importe ses fichiers de bande JSON | Faible | Le format JSON et l'import (F19) deviennent centraux ; nom et visuels sans référence à Mordheim |
| B — Données GW intégrées | L'app publiée contient les 13 bandes | Élevé (retrait possible) | Aucun changement technique |
| C — Demande de licence | Contacter GW pour une autorisation | Faible si accordée | Délai et issue incertains |

**Stratégie retenue : B.** Pour limiter l'exposition sans changer ce choix, Claude Code applique ces règles :

- Mention visible « Application non officielle, non affiliée à Games Workshop » sur l'écran d'accueil, dans l'écran À propos et sur la fiche Play Store.
- Aucun logo, illustration, police ou texte d'ambiance GW ; seulement les noms, profils, coûts et limites nécessaires au calcul.
- Application gratuite, sans publicité ni achat intégré.
- Les données de règles restent dans des fichiers JSON séparés du code, avec l'import de bandes (F19) : en cas de demande de retrait, on bascule vers la stratégie A sans réécrire l'application.

Ces mesures réduisent le risque sans l'éliminer. Je ne suis pas juriste ; les règles officielles de GW sont à relire avant publication.

**Reste à trancher**

- [ ] Campagne sur un seul téléphone (l'organisateur gère toutes les bandes) ou bandes réparties sur les téléphones des joueurs ? La V1 propose le premier cas, plus l'échange de bandes par fichier JSON (F19) ; le second cas exige une synchronisation.
- [ ] Synchronisation entre téléphones (version ultérieure) : faut-il un back-end (Firebase, Supabase) ou un simple partage de fichiers JSON suffit-il ?
- [x] Nom de l'application : **« Le Registre maudit »** (décision du 29 décembre 2026). Sans le mot « Mordheim » ni terme propre au jeu, pour ne pas être refusé par le Play Store. La description de la fiche peut indiquer « compatible avec les règles de Mordheim ». La mention « application non officielle, non affiliée à Games Workshop » reste obligatoire.
- [ ] Règles des variantes de Mercenaires : confirmer contre le livre de règles.
