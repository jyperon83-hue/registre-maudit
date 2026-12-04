# Remarques à reprendre en fin de projet

Ce fichier liste les choix provisoires, les données à confirmer et les écarts avec la spécification, lot par lot. Ils seront relus ensemble à la fin. Une remarque tranchée est retirée de la liste et sa décision est reportée dans `docs/SPEC.md`.

## Données de règles à confirmer (aucune valeur inventée)

- **Seuils d'XP** : non renseignés dans les données. La progression étant saisie par le joueur, ils ne servent pas pour l'instant.
- **Rareté de 5 objets divers** : non renseignée.
- **Nains** : certaines valeurs sont signalées comme incertaines par la source.
- **Char de la peste** : profil composite (char, roue, cheval, gardien), sans les 9 caractéristiques. Son statut de grande créature n'est pas précisé.
- **Troll de la Horde orque** : sa race est `orque`, ce qui le fait compter dans le ratio des Gobelins (2 Gobelins de plus par Troll). Une race propre demanderait des maximums raciaux, à fournir.
- **Variantes de Mercenaires** : règles à confirmer contre le livre de règles (SPEC §7).

## Choix d'interprétation (L1, création)

- **Dague gratuite** : la première dague achetée est gratuite ; elle n'est pas ajoutée d'office.
- **Ordre des options** (mutations, bénédictions) : la première achetée est au prix normal. Le joueur choisit l'ordre ; l'application ne cherche pas l'ordre le moins cher.
- **Retraits** : retirer un guerrier, un objet ou une option est toujours possible ; l'erreur de validation s'affiche ensuite.
- **Valeur de bande d'un groupe** : chaque membre compte 5 points plus l'XP du groupe.
- **Non contrôlé** faute de règle dans la spécification : nombre d'armures, incompatibilités entre armes (arme à deux mains, griffes de combat).

## Choix d'interprétation (L3, progression)

- **Limite de +1 par caractéristique pour un homme de main** (`progression.json`) : simple avertissement, pas de blocage.
- **Listes proposées au promu** (« Le gars a du talent ») : toutes les listes des Héros de la bande, y compris les listes propres à un type (ex. Tueur de trolls pour les Nains).
- **Le promu compte toujours dans la limite de son type d'origine.**
- **Compétence ou sort déjà acquis** : refusé.
- **Restrictions écrites des compétences** (« Chef uniquement »…) : texte libre, rappelé par un avertissement.
- **Nouveau membre d'un groupe qui a de l'XP** : il reçoit l'XP du groupe sans rien payer (recrutement entre les parties hors périmètre V1).

## Choix d'interprétation (L4, campagnes)

- **Instantané « création »** (partie 0) : pris quand la bande joue sa première partie de la campagne, pas à son inscription. Une bande est souvent inscrite avant d'être complète ; l'instantané reflète ainsi la bande telle qu'elle commence à jouer.
- **Clôture d'une partie** : étape explicite, confirmée et irréversible. Elle enregistre l'instantané de chaque bande engagée et vide leur historique d'annulation (SPEC §5.4). Tant qu'une partie est en cours, les saisies d'XP, de gains, de compétences, de sorts et les promotions des bandes engagées lui sont rattachées, à la date de la partie.
- **Une seule partie en cours à la fois** dans une campagne, pour que les instantanés se suivent dans l'ordre des parties.
- **Une bande ne joue qu'une campagne à la fois.** La retirer garde ses instantanés et son nom dans les parties passées ; le retrait est refusé pendant une partie en cours où elle est engagée.
- **Bandes engagées** : au moins une (la spécification ne fixe pas de minimum). Le vainqueur, facultatif, doit être une bande engagée ; il reste modifiable après la clôture.
- **Graphique** : un point par instantané, à son numéro de partie (« C » = création). Une bande qui manque une partie n'a pas de point pour celle-ci. La valeur de chaque instantané est enregistrée avec lui : une future mise à jour des données ne change pas l'historique.
- **XP totaux d'une bande** : somme des XP de chaque figurine (un groupe compte pour chaque membre), comme dans la valeur de bande.
- **Campagne terminée** : plus de nouvelle partie ni d'inscription ; on peut la reprendre.
- **Supprimer une campagne** : supprime ses parties et ses instantanés, garde les bandes (hors campagne).

## Choix d'interprétation (L5, export et sauvegarde)

- **Contenu déjà présent à l'import** : importé comme copie, avec de nouveaux identifiants et « (copie) » ajouté au nom de la campagne et des bandes. L'original n'est jamais écrasé ni fusionné. Pas de choix « remplacer » : à ajouter si besoin.
- **Sauvegarde d'une bande seule** : son état courant uniquement, sans ses instantanés (ils appartiennent à sa campagne). Elle est importée hors campagne. Son journal garde les références aux parties d'origine : l'historique du guerrier montre les dates, sans « Partie N ».
- **Bandes retirées d'une campagne** : incluses dans la sauvegarde de la campagne (ses parties et instantanés y renvoient), importées hors campagne.
- **Fichier refusé** s'il fait référence à une règle inconnue de l'application installée (type, objet, option, compétence, sort, liste). Un fichier venu d'une version aux règles différentes n'est donc pas importable tant que les données ne correspondent pas.
- **Dates du fichier** : heure locale sans fuseau, relues telles quelles (une partie du 4 décembre reste au 4 décembre sur un téléphone d'un autre fuseau).
- **Feuille PDF** : une page A4 en portrait. Elle montre le profil courant (gains en gras, astérisque au-delà du maximum racial), l'XP, l'équipement, les compétences, les sorts, les options et le **nom** des règles spéciales. Les effets des règles spéciales sont omis, faute de place sur une seule page. Pas d'historique de progression. Taille du texte : 7,5 points.
- **Police du PDF** : Roboto (licence Apache 2.0, reprise de Flutter), embarquée : environ 340 Ko de plus dans l'application. La licence est affichée dans « À propos > Licences des logiciels ». Un caractère absent de la police (emoji…) est remplacé par « ? ».
- **Partage** : le PDF et la sauvegarde passent par la feuille de partage du système (enregistrer dans Fichiers, envoyer, imprimer avec l'application choisie). Pas d'aperçu avant impression dans l'application.
- **Sauvegarde automatique Android** : seule la base locale est sauvegardée (cloud Google et transfert vers un nouveau téléphone), comme le prévoit le système ; elle n'a pas été testée sur un appareil réel.
- **Relecture visuelle du PDF** : le test vérifie qu'une bande remplie au maximum de chacune des 15 listes tient sur une page A4. Le rendu n'a pas été relu à l'œil (pas de lecteur PDF disponible dans l'environnement de développement) : à vérifier sur téléphone.

## Écarts avec la spécification

- **Tables** : pas de `transactions` (le trésor est toujours recalculé) ni de `warrior_skills` (compétences et sorts se déduisent du journal `advances`). Table `warrior_options` ajoutée pour les mutations et bénédictions ; table `campaign_game_warbands` pour les bandes engagées.
- **Annulation** : limitée à la session (perdue à la fermeture de l'application).
- **Statut d'un guerrier (actif ou retiré, F07, §2.5)** : pas encore fait. Il demande de décider comment un mort compte : il sort de la valeur de bande et de l'effectif, mais son coût reste dépensé, et pour un groupe il faut retirer un membre sans rendre d'or. À trancher.
- **Ajouts non prévus** : supprimer une bande, renommer une bande ou un guerrier, historique des instantanés d'une bande, tableau des valeurs sous le graphique, écran des licences des logiciels (lot L5).

## Publication (L6)

- **Identifiant de l'application** : `com.example.mordheim_app`, refusé par le Play Store. Choisir un nom de domaine.
- **Nom affiché** : « Feuille de bande », provisoire (avec ou sans « Mordheim », SPEC §7).
