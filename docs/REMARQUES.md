# Remarques à reprendre en fin de projet

Ce fichier liste les choix provisoires, les données à confirmer et les écarts avec la spécification, lot par lot. Ils seront relus ensemble à la fin. Une remarque tranchée est retirée de la liste et sa décision est reportée dans `docs/SPEC.md`.

## Données de règles à confirmer (aucune valeur inventée)

- **Seuils d'XP** : non renseignés dans les données. La progression étant saisie par le joueur, ils ne servent pas pour l'instant.
- **Rareté de 5 objets divers** : complétée en V2-2 (voir ci-dessous).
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

## Choix d'interprétation (statut des guerriers, F07, SPEC §2.5)

- **Un retrait est une entrée datée du journal** (`retirement`) : motif « Mort » ou « Renvoyé », nombre de figurines (1 pour un Héros, 1 ou plus pour un groupe), rattachée à la partie en cours. Pas de colonne `statut` dans `warriors` (écart avec SPEC §5.3) : le statut se déduit du journal, comme l'XP. Pas de changement de schéma de la base ; le format de sauvegarde passe en version 2 (un fichier de version 1 reste lisible).
- **L'or n'est jamais rendu** : la taille d'un groupe compte toujours les figurines achetées, et le coût des retirés reste dans les dépenses. Annuler le recrutement (bouton renommé « Annuler le recrutement », ex-« Renvoyer ») est refusé dès qu'une figurine est retirée. Réduire un groupe ne rend que l'or des membres encore actifs.
- **Un retiré ne compte plus** dans l'effectif, la limite de 6 Héros, les limites par type, les ratios (ex. Gobelins par Orque), la valeur de bande ni les XP totaux. Sa place est donc libre pour un nouveau recrutement ou une promotion.
- **Un retiré est figé** : plus de saisie d'XP, de gain, de compétence, de sort ni de promotion. Son équipement et ses options ne se modifient plus (son équipement est perdu avec lui : le retirer rendrait son or). Il n'apparaît plus dans la saisie d'expérience ni sur la feuille PDF ; sa fiche reste consultable dans la section « Retirés de la bande ».
- **Réintégrer** efface le dernier retrait (correction d'une erreur de saisie, en plus de « Annuler » pendant la session). Refusé si la bande dépasse alors une limite (ex. un autre Héros a pris la place).
- **Chef mort ou renvoyé** : la validation l'indique (« la bande n'a plus de chef »), sans désigner de successeur. La succession du chef n'est pas gérée (hors périmètre V1) : à décider si l'on veut permettre de désigner le nouveau chef.
- **« Le gars a du talent » dans un groupe qui a des morts** : le promu ne reprend pas les retraits du groupe ; les morts restent dans le groupe, avec leur coût. Un groupe dont le dernier vivant est promu reste affiché parmi les retirés.
- **Feuille PDF** : les retirés n'y figurent pas, même pas leur nom.

## Écarts avec la spécification

- **Tables** : pas de `transactions` (le trésor est toujours recalculé) ni de `warrior_skills` (compétences et sorts se déduisent du journal `advances`). Table `warrior_options` ajoutée pour les mutations et bénédictions ; table `campaign_game_warbands` pour les bandes engagées.
- **Annulation** : limitée à la session (perdue à la fermeture de l'application).
- **Ajouts non prévus** : supprimer une bande, renommer une bande ou un guerrier, historique des instantanés d'une bande, tableau des valeurs sous le graphique, écran des licences des logiciels (lot L5).

## V2 (lots V2-1 à V2-5, décidés le 29 décembre 2026)

- Retours de test de l'APK : à recevoir de l'utilisateur.

### V2-1 (petits ajouts)

- **Sorts de départ** : 1 pour les 8 lanceurs dont la règle le dit ou qui sont des sorciers (page Magie du livre de règles : « Each wizard starts with one randomly determined spell », mordheimer.pages.dev/docs/magic). **Prêtre de Taal (Ostlanders) : non renseigné** (`startingSpells` absent, TODO) : ni sa fiche ni la page Magie ne le précisent pour les prières ; l'appli ne propose donc rien pour lui. À confirmer.
- **Moment du choix** : le rappel apparaît quand la bande est engagée dans une partie en cours (feuille de bande et écran de la partie). Le bouton « Choisir un sort de départ » reste aussi disponible sur la fiche du lanceur, dès le recrutement.
- **Sort de départ** : entrée `spell` du journal marquée `starting`, sans XP ; rattachée à la partie en cours s'il y en a une. Les sorts suivants restent des progressions (F11).
- **Parties libres** : table à part (`free_games`, base v4), pas dans l'état de la bande : elles n'entrent ni dans les instantanés ni dans l'annulation. Supprimer une bande supprime ses parties libres. Elles voyagent avec la sauvegarde de la bande ou de la campagne (format v3).
- **Partage** : le menu d'export de la feuille de bande est remplacé par un bouton « Partager » (PDF ou fichier de bande). L'export de la campagne reste dans le menu de la campagne.

### V2-2 (tables d'après-partie, données)

Sources : mordheimer.pages.dev (pages Campaigns et Trading Post), citées dans chaque fichier.

- **Objets hors catalogue** : 13 objets trouvés en exploration n'existent pas dans `equipment.json` (Porte-bonheur, Carte de Mordheim, Lance de cavalerie, Armure en ithilmar, Cape elfique, Artefact magique, Hache en gromril, Marteau en gromril, Hache à deux mains en gromril, Fiole d'Ombre pourpre, Flasque de poudre noire de qualité, Épée et dague ornées, Gemme de 10 co). « Bouclier ou rondache » laisse le choix entre deux objets du catalogue ; « Hache à deux mains » est reliée à l'arme à deux mains. Ils sont gardés **par leur nom seulement** : l'appli les notera dans le journal sans profil ni prix. Les ajouter au catalogue demandera leurs données sourcées.
- **Champignons fous** : prix contradictoire, 30 + 3D6 co au comptoir, 25 co dans la liste de la Horde orque. La liste de la bande fait foi pour elle ; noté dans `rarityNote`.
- **Raretés complétées** : eau bénite Rare 6, relique sainte Rare 8, flèches de chasse Rare 8, aiguillon à squig commun (Gobelins), champignons fous Rare 9 ; exceptions par bande dans `rarityNote`.
- **Vendu aux arènes** (blessure 65) : saisi comme un choix gagné / perdu ; le combat lui-même se joue sur table, l'appli n'en saisit que l'issue.
- **Table de vente de la malepierre** : lue sur l'image de la source (le texte de la page ne la contient pas). À relire contre le livre de règles.
- **Succession du chef** : règle générale (meilleur Cd, puis XP, puis D6) et 4 exceptions (Morts-vivants, Sœurs de Sigmar, Culte des Possédés, Carnaval du Chaos). La compétence « Chef » reste le texte de la règle spéciale du chef de chaque bande.
- **Prêtre de Taal** : toujours sans nombre de prières de départ (V2-1).

### V2-3 (trésor et achats entre les parties)

- **Début de campagne** : à la première partie de campagne de la bande (automatique), ou par le bouton « Commencer la campagne » de l'écran Trésor (parties libres, bande importée). Une bande déjà commencée le reste dans une autre campagne.
- **Arrondi de la revente** : la moitié du prix est arrondie à l'inférieur (ex. 35 co → 17 co). La source ne précise pas l'arrondi. À confirmer.
- **Plus de remboursement après le début** : annuler un recrutement, réduire un groupe ou retirer une option est refusé ; on retire le guerrier de la bande (mort ou renvoyé). Une erreur de saisie se corrige par « Annuler » (le temps de la session) ou par un ajustement du trésor.
- **Jet de rareté** : un jet par Héros et pas de recherche pour un Héros mis hors de combat (règles du livre) ne sont **pas contrôlés** ; seul le résultat est comparé à la rareté. Le +2 de Connaissance de la rue est appliqué si le Héros qui cherche est choisi. Les autres modificateurs propres aux bandes (texte des règles spéciales) ne le sont pas : la case « Commun pour ma bande » permet de passer le jet, avec la note de rareté affichée.
- **Recrues d'un groupe** : le 2D6 est saisi à chaque ajout ; la règle d'un seul jet entre deux parties, partagé entre tous les groupes, n'est pas contrôlée.
- **Groupes avec des figurines retirées** : un achat est payé pour les membres actifs seulement, une revente rend la moitié pour les membres actifs ; l'équipement des morts est perdu avec eux.
- **Comptoir** : tout le catalogue s'achète pour la réserve ; un guerrier ne reçoit ensuite de la réserve que ce que permet sa liste d'équipement.

### V2-4 (après la partie)

- **Héros hors de combat** : l'appli ne sait pas qui a été mis hors de combat ; le joueur ouvre la blessure grave des Héros concernés. Le nombre de dés d'exploration affiché compte tous les Héros actifs (+1 au vainqueur) : retirez vous-même ceux qui sont tombés.
- **Effets appliqués automatiquement** : mort, caractéristique perdue, parties manquées (notées), équipement perdu, capture et effets à noter (journal du guerrier), XP, or, fragments, objets du catalogue trouvés (mis en réserve au prix de base du comptoir), XP du chef. **À reporter soi-même** (liste affichée après l'exploration) : objets hors catalogue, XP « à répartir entre les Héros », dés d'exploration en plus, effets visant un Héros d'un lieu (ex. un Héros tué au puits).
- **Parties manquées, capture** : seulement notées au journal ; l'appli n'empêche pas le guerrier de jouer.
- **Blessures multiples** : un résultat à relancer (mort, blessures multiples, capture) est refusé et redemandé.
- **Vente de malepierre** : une seule vente par après-partie (règle) n'est pas contrôlée ; l'effectif pris en compte est l'effectif actif au moment de la vente (après les morts).
- **Succession** : le successeur garde son type (profil, listes de compétences et d'équipement) ; la règle « utilise la liste d'équipement du chef » et la compétence Chef ne sont pas appliquées par l'appli. Il est reconnu comme chef par la validation.

### V2-5 (bandes du grade 1b)

- **Sources** : 22 bandes depuis mordheimer.pages.dev (pages des bandes, de la magie et du catalogue, consultées le 29/12/2026) ; les Ostermarkers depuis Fanatic Online 19 (Broheim). Les ids de fichiers gardent les noms de travail (ex. `rangers_nains`), les noms affichés suivent SPEC §3.2.
- **Contrôles non automatisés** : les `notes` de chaque bande listent les règles que l'appli ne contrôle pas (ex. armes réservées à un guerrier, montures, règles de déroute) ; le joueur les applique.
- **Filtre par grade** : à la création, tous les grades sont proposés par défaut ; le filtre n'est pas enregistré (pas encore de « bandes autorisées » par campagne).
- **Raretés inconnues** : objets propres aux bandes sans rareté dans la source (hache de jet, munitions des Pirates, styles des Gladiateurs, char squelette) ; ils restent achetables par la liste de la bande.
- Amazones (Lustrie), Amazones (Mordheim) : la liste des Rituels amazones est sur une page à part du site (magic/amazon-rituals) ; saisie.
- Bonus de rareté propres à une bande (Bédouin « Marchand du désert » +1) : non appliqués automatiquement, comme les autres règles de bande ; le joueur les compte dans son jet.
- Objets réservés (champ `warbands` du catalogue) : seuls les objets dont la source dit « X only » sont filtrés au comptoir.
- Elfes noirs : la Sorcière n'a pas de nombre de sorts de départ dans la source (TODO, comme le Prêtre de Taal).
- Rôdeurs nains : les runes mineures n'ont pas de table D6 numérotée (« déterminée au hasard ») ; numéros D6 dans l'ordre de la liste de la source. Les runes sont saisies comme une liste de sorts (difficulté = 2D6 à atteindre).
- Bandits du Hochland : la « liste des Héros bandits » citée pour le Prince n'est pas sur le site ; il utilise la liste des bandits (TODO). Hache de jet : ni règles ni rareté sur le site (TODO). Fourrageurs et Savent à qui vendre ne sont pas automatisés.
- Hommes-lézards : le Prêtre skink n'a pas de nombre de sorts de départ dans la source (TODO). Attaques « 1+1 » des Saurus : A = 1 plus la morsure en règle spéciale. Une seule Marque sacrée par Héros, à son recrutement (non contrôlé).
- Chasseurs cornus : le Prêtre de Taal n'a pas de nombre de prières de départ (TODO). La page des Prières de Taal dit qu'elles « fonctionnent comme les Prières de Sigmar » (le Prêtre-guerrier commence avec une prière) : piste pour la décision en attente.
- Guerriers fantômes : le Tisseur d'ombre n'a pas de nombre de sorts de départ dans la source (TODO).
- Skaven du Clan Pestilens : le Sorcier pestilent n'a pas de nombre de sorts de départ dans la source (TODO).
- Gardiens des tombes : le Prêtre liche n'a pas de nombre de sorts de départ (TODO). Char squelette : 200 + 10D6 co, la part aléatoire s'ajoute en ajustement d'or. Squelettes et scorpions en race `animal` (pas de maximums publiés). Le dé d'exploration supplémentaire n'est pas automatique.
- Ostermarkers : absents de mordheimer.pages.dev ; saisis depuis Fanatic Online 19 (PDF sur Broheim) : liste des Mercenaires du livre de règles sans règle de ville, plus relance des tests seul/déroute et chien de guerre du Capitaine (gratuité non précisée : prix de base 25 co, TODO).

### Retours de test (29/12/2026)

- **Après-partie à la clôture** : « Clôturer la partie » ouvre l'assistant d'après-partie (6 pages) pour chaque bande engagée, puis demande la confirmation. Quitter l'assistant sans « Terminer » annule la clôture. L'assistant reste accessible avant la clôture (écran de la partie, feuille de bande).
- **« La vente de malepierre ne s'ajoute pas au trésor »** : non reproduit. Le trésor, la malepierre gardée et les objets trouvés étaient bien enregistrés (test de régression du parcours complet ajouté). La malepierre gardée n'était visible que dans l'après-partie et les objets trouvés seulement dans « Trésor et réserve » : ils sont maintenant sur la feuille de bande et dans le PDF, et le trésor sur l'écran de campagne. La valeur de bande ne compte pas l'or (livre de règles) : à confirmer avec l'utilisateur que c'était bien la cause.
- **Hallebarde** : retour à préciser par l'utilisateur (« la hallebarde doit donner une option : laquelle ? »).
- **Fimirs** (grade 2b, « Lords of the Marsh ») : saisis depuis le PDF de Broheim. Manquent : la liste des Rituels de Dhar (supplément « Bazaar of Books ») pour le second sort du Draich (un seul sort de départ demandé, TODO) et la difficulté de la Brume mystique (TODO). Non contrôlés : Guerrier fimir comptant pour 2 figurines, « Monstrueux » aux blessures, une mutation par Héros. Grande créature (valeur de bande) non précisée : non cochée.
- **Tri des bandes** : ordre alphabétique sans accents, tous grades mêlés.

### Retours de test (30/12/2026) — succession du chef

- **Successeur imposé** : seul le Héros au meilleur Commandement, puis au plus d'XP, peut être désigné (avant : n'importe quel Héros). En cas d'égalité parfaite, l'appli ne propose que les Héros à égalité ; le joueur les départage avec son D6. Les Héros qui manquent la prochaine partie (blessure) restent candidats (confirmé par l'utilisateur le 30/12/2026).
- **Nouveau chef recruté** : refusé une fois la bande commencée (« On ne peut pas recruter de nouveau chef »), sauf exception de bande. Avant, la limite ne comptait pas le chef mort et permettait d'en racheter un.
- **Morts-vivants** : sans Nécromancien, la bande s'effondre (aucun successeur, l'appli le signale ; la bande n'est pas supprimée). Le Vampire se rachète « après la partie suivante » : compté comme au moins une partie différente de celle de la mort, rattachée à une saisie de la bande ou à la partie en cours. Le Vampire racheté reprend la tête (un Héros actif du type chef passe avant le chef désigné).
- **Hommes-lézards** : règle trouvée dans Town Cryer 11 (mordheimer) : un nouveau Prêtre skink se recrute après au moins une partie, et reprend la tête. Décision de l'utilisateur (30/12/2026) : entre-temps, le Héros au meilleur Commandement mène la bande (règle générale). L'option `noSuccessor` du format reste disponible, sans bande qui l'utilise.
- **Apprendre la magie** (Sœurs de Sigmar, Culte des Possédés, Carnaval du Chaos) : le successeur peut prendre un sort de la liste du chef d'origine tant qu'il n'a saisi aucune autre progression depuis la mort du chef ; une fois un sort appris, il garde la liste.
- **Chefs lanceurs de sorts sans règle de succession dans la source** : Amazones (2 listes), Rôdeurs nains, Fimirs (TODO). La règle générale s'applique : le successeur ne lance pas les sorts du chef d'origine (l'appli l'indique).
- **Nordiques** : le Wulfen est maintenant exclu de la succession (avant : texte affiché seulement).

### Retours de test (30/12/2026) — lot A

- **Règles spéciales de l'équipement** : glossaire de 27 règles nommées (`equipment.json > specialRules`), traduit du livre de règles et des suppléments sur mordheimer (pages weapons-armour). Affichées avec un « ? » sur la fiche du guerrier, dans la liste d'achat, dans la réserve et, sur la feuille de bande, au « ? » de chaque objet. Les règles déjà détaillées dans leur libellé (ex. « +1 pour toucher ») n'ont pas de « ? ».
- **Hallebarde** : la source (livre de règles) ne lui donne que « Deux mains » (+1 en Force). « Frappe en dernier » est la règle de l'arme à deux mains (+2 en Force), déjà saisie. Pas de changement des données.
- « Frappe en premier » : la condition change selon l'arme (premier tour, quand il est chargé…) ; la description reste générale et renvoie au libellé de l'objet.
- Eau bénite, relique sacrée, arcs et armure légère n'ont aucune règle saisie (`rules` vide) : à compléter si besoin.
- **Exploration** : une seule par partie, marquée par une ligne « Exploration » à 0 co du journal d'or (`GoldKind.exploration`) ; « Annuler » juste après l'enregistrement la supprime. Après l'enregistrement, l'assistant passe seul à la vente.
- **Objets trouvés** : tous arrivent maintenant dans la réserve. Reliés au catalogue : lance de cavalerie, armure en ithilmar, cape elfique, poudre noire de qualité (`superior_blackpowder`), haches et marteau en gromril (`gromril_weapon` sur l'arme de base, prix de base 4 × l'arme, livre de règles). Hors catalogue, ils deviennent des objets libres à leur nom (carte de Mordheim, porte-bonheur, gemmes, fioles d'Ombre pourpre, artefact magique, épée et dague ornées) : sans prix, à vendre par un ajustement d'or si la règle le permet. « D3 boucliers ou rondaches » : choix d'un seul type pour le lot (interprétation, la source ne dit pas si on peut mélanger).
- **« 11-15 doit couvrir 11 à 15 »** : non reproduit. Les données et la recherche prennent tout l'intervalle (13 donne « Mort ») et la saisie accepte tous les D66. Test ajouté sur chaque valeur de chaque table et sous-table (blessures, exploration) et sur la saisie d'un 13. Exemple de jet demandé à l'utilisateur. Exemple reçu : 17 refusé. Ce n'est pas un défaut de la table, car 17 n'existe pas sur un D66 (chaque dé va de 1 à 6 ; « 16-21 » ne contient que 16 et 21). Corrigé côté saisie (choix de l'utilisateur) : un D66 se saisit en deux champs, un par dé, et le résultat s'affiche avec son nom avant validation. Test ajouté : blessures cumulées (multiples dans une partie, puis à la partie suivante).
- **Artefact / objet de quête** : objet libre saisi (nom, description), gratuit, sans jet de rareté, hors liste d'équipement et hors limites d'armes, donné à un guerrier (fiche) ou mis en réserve (Trésor et réserve). Un seul exemplaire suffit pour un groupe. Base de données v7 (colonnes `name`, `note`).

- **Thème** : sombre noir et vert « malepierre » par défaut, clair au choix (accueil, réglage gardé dans `settings.json` du dossier de l'application, hors de la base et hors des sauvegardes). Couleurs seulement : aucun logo, police ni illustration Games Workshop. Le PDF reste noir sur blanc.
- **Accueil** : nouvel onglet « Accueil » (titre, « Reprendre » vers la partie en cours ou la dernière bande ouverte, accès aux bandes, nouvelle bande, campagnes, parties libres d'une bande, import, thème, À propos). La mention « non officielle » reste en bas de l'écran principal. Pas de numéro de version affiché (aucun paquet pour le lire) : à ajouter en L6.

### Retours de test (30/12/2026) — lot B : francs-tireurs

- **Données** : 72 francs-tireurs dans `common/hired_swords.json` (Broheim, pages « Hired Swords » des grades 1a, 1b et 2b ; profils et valeurs vérifiés contre les tableaux de la source), plus 8 listes de sorts nouvelles dans `spells.json`. Runes de compagnon (`journeyman_runes`) : la source ne numérote pas ; numéros D6 dans l'ordre de la source (interprétation).
- **Qui peut engager** : par étiquettes de bande (`tags`), choix d'interprétation à relire : Mercenaires (3 listes) humain/mercenaires/bien ; Possédés, Carnaval : humain/chaos/mal ; Hommes-bêtes : homme_bete/chaos/mal ; Fimirs : chaos/mal ; Nordiques : humain/nordique ; Bandits, Pirates : humain ; Gladiateurs : aucune ; Hommes-lézards : homme_lezard ; Mootlanders : halfling/bien ; Morts-vivants, Gardiens : mort_vivant/mal ; Elfes noirs : elfe/mal ; Guerriers fantômes : elfe/bien ; autres bandes humaines : humain/bien. « Mercenaires » au sens strict désigne les 3 listes de mercenaires.
- **TODO** (données absentes de la source) : compétences spéciales de l'Éclaireur (pathfinder) ; prières de départ du Prêtre guerrier et du Prêtre d'Ulric ; Porteur de lanterne gobelin (« May be Hired: ? », personne ne peut l'engager) ; règles spéciales du Fossoyeur.
- **Non engageables** faute de bande correspondante : Golem d'os, Éclaireur hobgobelin. Race non renseignée (pas de maximum racial) : Rat-ogre, Golem d'os, Centaure du Chaos, Hobgobelin, Gnoblar ninja, Furie du Chaos.
- **Entretien** payé après chaque partie (étape 5 de l'après-partie), sauf la partie où il a été engagé ; refusé si l'or manque (on peut le laisser partir). Entretien non payé en or (malepierre du Rat-ogre, trésors du prospecteur) : enregistré à 0 co avec la note de la source, à régler à la main.
- **Prix variables** (« prix à négocier », etc.) : saisis par le joueur à l'engagement. Variantes de prix selon la race, l'étiquette ou la bande appliquées automatiquement.
- **Valeur de bande** : valeur du franc-tireur (`rating`) + son XP ; un franc-tireur qui compte comme Héros : 5 + XP.
- **Non contrôlés** (texte affiché seulement) : exception Maître d'armes de l'Assassin impérial ; Guerrier fantôme et francs-tireurs mauvais ; Hobgobelin et francs-tireurs peaux-vertes ; Répurgateur et lanceurs de sorts ; Gnoblar ninja et peur.
- Équipement fourni : fixe (pas d'achat ni d'option), objets libres permis. Blessures : D6 comme un homme de main (interprétation, sauf règle propre affichée). Base de données v8, sauvegarde version 6.

### Retours de test (30/12/2026) — lot C : bandes du grade 2b

Source : les PDF des suppléments sur Broheim (page « Warbands », grade 2b), cités dans `source` de chaque bande. Chaque bande garde ses remarques de données dans `notes` (affichées avec la liste). Choix communs :

- **Chef élu** (Chevaliers errants, Perdus) : la source n'a pas de type chef ; un type « … (chef) » au même profil et au même coût, plus les autres du même type.
- **XP de départ aléatoire** (D6+7, 15+D6) : la partie fixe est saisie, le joueur ajoute son D6 comme gain d'XP. Les seuils franchis ainsi ne donnent pas de progression quand la source le dit.
- **Caractéristique « - »** dans la source : saisie à 0 (Banshee, Furet du lierre).
- **Prix de départ seulement** (« *Starting Price Only ») : prix de la liste à la création, noté sur l'objet, non contrôlé ensuite.
- **Compétence de départ** (ex. Résistant des Prêtres de Pestilens) : règle spéciale affichée, compétence à ajouter à la main.
- **Capacités achetables avec effet sur le profil** (lignée des Dragons de sang, Dons de Tzeentch) : texte seulement ; le gain se saisit au journal de progression.
- **Francs-tireurs propres à une bande** (Spécialistes des Corsaires elfes noirs) : ajoutés à `hired_swords.json`, réservés à la bande. L'impôt de la moitié des gains et l'amende ne sont pas calculés (ajustement d'or).
- **Restrictions de francs-tireurs** écrites dans une bande (Chevaliers errants, Brigands) : non contrôlées.
- **Moteur** : `maxWarriorsModifiers.ifHas` accepte une option achetée (Don d'Abhorash) ; la contrainte `maxPerUnits` compte aussi un type de guerrier (0-4 Hommes d'armes par Chevalier).
- **Nouvelle race** `mort_vivant` (Revenants, Gardes des tombes, Abominations…) sans maximums publiés.

Fournée 1, Mousillon (10 bandes) :
- Dragons de sang : avertissement de la source (bande trop forte, conseil d'une capacité de lignée par Vampire) recopié dans les notes.
- Brigands bretonniens : dague non gratuite dans la liste des brigands (source) ; succession « le chef doit provoquer la peur » en texte.
- Disciples de Maldred : sorts de départ du Prophète non précisés (TODO) ; épée à 5 co chez les Hommes d'armes et Mouvement 3 des Gardes mercenaires (valeurs de la source) ; état « corrompu » des Chevaliers non suivi.
- Les Perdus : pièges renvoyés à des « règles spéciales » absentes du PDF (TODO) ; Manteaux-gris « jusqu'à 5 » ou « 0-2 » selon le paragraphe, 5 retenu.
- Elfes sylvains d'Arden : « * » sans explication sur l'arme et l'armure d'ithilmar.
- Forestiers d'Artois : sorts de départ du Frère non précisés (TODO).
- Skaven de Pestilens (Mousillon) : liste distincte de celle de Lustrie (grade 1b) ; nouvel Encensoir de peste.

Fournée 2, Sartosa (12 bandes) :
- **Compétences « Pirate »** (colonne « Pirate » des tableaux) : elles sont dans les règles de campagne de Sartosa, absentes des PDF publiés (TODO) ; colonne omise des listes de compétences.
- **Mousses de pont** (Chiens de cale, Thaggis, Mousses gobelins, recrues de Lothern) : recrutement spécial des règles de campagne ; saisis à 0 co (TODO), sans XP.
- Tableaux de compétences : les croix sont dessinées dans les PDF de Sartosa ; relues d'après leur position.
- Pirates humains (Sartosa, Estalie, Wastelands, Bretonnie) : quatre listes séparées, d'après la liste de pirates du grade 1b et les variantes du PDF.
- Pirates fantômes : pistolet maudit et chants de douleur saisis depuis le PDF.
- Pillards de Khorne : tableau des Quartiers-maîtres reconstitué d'après la position du texte (Combat, Force, Vitesse, Spéciales).
- Patrouille de Lothern : honneurs à prix fixe ; sorts de départ du Mage des brumes non précisés (TODO) ; prix des recrues (TODO).
- Orques pirates : bombe incendiaire de l'Enjuneer sans règles ni rareté (TODO) ; Squig des mers « 2D6-1 » sur terre (règle affichée).
- Orques sauvages (Sartosa) : la hache de jet reprend l'objet commun (rareté inconnue, TODO déjà noté) ; le PDF la donne Rare 5. Le texte de discussion des auteurs n'est pas saisi.
- Pirates de la mer de Cathay : équipement de Border Town Burning (katana, chandelles, nunchakus, hameçon, plates, bâton) réservé à la bande.
- Tueurs pirates : pistolet nain et tromblon à deux canons sans règles ni rareté (TODO) ; Tueurs de trolls des mers comptés comme hommes de main.

Fournée 3, Mutiny in Marienburg (12 bandes) :
- **PDF sans texte ou à colonnes mêlées** : pages rendues en image (PyMuPDF, hors du projet) et relues à l'œil (Night Haint, tableaux de compétences du Fen Guard et de l'Alliance des bas-fonds).
- **Rareté 13 à 15** : le schéma accepte désormais Rare 2 à 15 (canon ratling 14, bras pneumatique 13, gland magique 15).
- **Prix différents entre la liste et la description** : couteau spirituel (25 / 20 co) et machine mortis (125 / 195 co) du Night Haint, cor de la chasse du Fen Guard (110 / 120 co), gland magique (100 / 250 co), coffre du receleur (« X » / 30 co), canon ratling (275 / « X ») ; le prix de la liste est appliqué.
- **Mutations** (Pillards de Stromfels, Alliance des bas-fonds) et **variations** (Fen Guard) : prix du chapitre « Personnages corrompus », absent (TODO) ; à saisir comme objets libres.
- **Véhicules** (bateau de rivière, péniche, voiture du guet, gyrocoptère, trébuchet, machine mortis) : règles des véhicules non gérées ; objets ou guerrier avec leurs règles en texte. Bateaux et voiture : règles absentes (TODO).
- Night Haint : sort de départ du Spectre des cairns (un) ; faux sans règles (TODO) ; races « esprit » et « spectre des cairns » avec les maximums de la source.
- Strigany des rivières : budget de 600 co ; bateau obligatoire non contrôlé ; Petru avec deux sorts de Charmes et sortilèges ; golem et main rampante au comptoir.
- Garde des marais : armures de bois de saule et de chêne sans règles (TODO) ; le gland magique reprend les règles des Mootlanders (même supplément) ; hommes de main à 2 XP ; Hommes-arbres à XP double.
- Ingénieurs exilés : inventions du Livre des mauvaises idées non saisies (objets libres) ; gyrocoptère au profil partiel (« - » saisis à 0).
- Chevaliers des Landes amères : écuyers limités au nombre de chevaliers ; adoubement à 20 XP à faire à la main.
- Marchands de métal : « jetons de malepierre » comptés comme des couronnes ; Ogre mécanique personnalisé à la main.
- Mootlanders militants : tissu d'acier sans règles (TODO).
- Fantômes des mers : danses des Danseurs de guerre ajoutées aux compétences spéciales ; lyre (+1 à l'effectif) non calculée ; hommes de main à 2 XP.
- Pillards de Stromfels : prières de Manann absentes (TODO) ; sorts de départ du Prêtre mutant non précisés (TODO).
- Alliance des bas-fonds : deux chefs ; la Brute gobeline est le chef dans l'application, le Seigneur des taudis un Héros obligatoire ; entretien du troll non chiffré (TODO) ; squigs 0-4 ou 0-5 selon le paragraphe, 4 retenu.
- Guet de Marienburg : constabulaire (ville, fleuve, marais) à noter ; carte de Marienburg sans règles (TODO).
- Correction : les sources des objets propres aux bandes 2b portaient deux dates de consultation ; une seule est gardée.

Fournée 4, Karak Azgal (8), Sealed City (5 listes, la Garde de maison en 3 maisons → 7), Lustria (2), Karak Eight Peaks (2), Relics of the Crusades (6) :
- **Décisions de l'utilisateur (30 décembre 2026)** :
  - Aventuriers de Karak Azgal : pas de chef fixe dans la source ; le Noble impérial est le chef (le vrai chef est tiré avant chaque bataille). **Confirmé.**
  - Révolte des esclaves skavens (Karak Eight Peaks) : **non ajoutée** (le scan ne donne ni l'effectif maximum ni le tableau de compétences). **Confirmé.**
  - Hommes-lézards et Gobelins forestiers de Lustria : **non dupliqués** ; mêmes coûts et profils que les listes 1b, sauf le profil du Chaman gobelin forestier. **Décidé** : la liste existante prend le profil de Lustria (M5 CC2 CT2 F3 E3 PV1 I4 A1 Cd5, au lieu de M4 CT3 Cd6), source citée dans le fichier. Le Clan Pestilens de Lustria, lui, diffère (coûts, effectifs) : ajouté à part.
- **Schéma** : un Héros peut désormais avoir `xpMultiplier` et `largeCreature` (trolls de la Couvée de Ghurash).
- **Prix différents entre la liste et la description** (prix de la liste appliqué) : armure de plates de la maison Baluardo (55 / 70 co), bâton électrique du clan Pristekk (10 / 15 co).
- **Effectifs contradictoires** (fiche retenue) : guerriers des clans Pristekk (« 0-5 » / « nombre quelconque »), eunuques des Esclavagistes (0-3 / 0-5).
- **Effectif porté à 20 par des hommes de main** (rats géants Pristekk, esclaves Skryre d'Araby) : maximum réglé à 20, la limite de 15 pour les autres n'est pas contrôlée.
- **Objets sans règles dans ces listes** (TODO, rareté inconnue) : pistolet et fusil mécaniques, jeton d'orichalque, bâton des Horlogers ; pavois de la Garde ; fouet, mule et esclave de Relics (règles dans la 1re partie du supplément).
- **Mutations stygiennes** (Couvée de Ghurash, Horlogers, Pristekk) et bestioles converties : renvoi au livre Sealed City, non saisies ; à noter en objets libres.
- Gobelins de la nuit (Karak Azgal) et Croissant tordu : entretien du troll (15 co) à saisir ; bande de Snotlings achetée par 5 ; Chevaucheur de squig sans liste de compétences (TODO).
- Strigoi : capacités de lignée en options (première au prix, suivantes au double) ; sorts de départ du Vampire non précisés (TODO) ; chauves-souris ou chauves-souris géantes, jamais les deux (non contrôlé).
- Orques sauvages : animosité et compétences orques reprises de la Horde orque (Town Cryer 6) ; familier unique non contrôlé.
- Clan Angrund : liste des Chasseurs de trésors nains plus le Brise-fer (Endurance 3 lue sur le scan, sans doute 4 ; XP de départ non donnée, 0 saisi ; armure de gromril « toujours portée » sans dire si elle est comprise dans le prix).
- Garde de maison : la compétence de départ du Commandant (Toile d'acier, Marchandage, Langue de bataille) est à ajouter à la main.
- Confrérie silencieuse : modus operandi en options (un par Héros, conditions non contrôlées) ; contacts de la pègre comme objets réservés aux Héros.
- Hauts Elfes : prix réduits (ithilmar, vin et cape elfiques) seulement à la création ; francs-tireurs « de sang haut elfe » non contrôlés.
- Couvée de Ghurash : aucun franc-tireur, même ceux ouverts à toutes les bandes (exclusion ajoutée).
- Relics of the Crusades : prix en dinars comptés comme des couronnes ; Tribus arabes en 3 tribus avec le domaine d'études du Lettré en option (Occultisme : sorts de départ non précisés, TODO ; compétences sacrées non saisies) ; francs-tireurs Crimashin et Saint homme ajoutés ; l'Éclair en chaîne des lames de malepierre est à noter à la main.
- Correction : URL des sources Sealed City et Lustria (« downloads » en double) ; la bande des Gobelins de la nuit de Karak Azgal a l'identifiant `gobelins_de_la_nuit_karak_azgal`.

## Lot D : campagne partagée en réseau local (30 décembre 2026)

- **D1 (base et synchronisation)** : base v9. Une bande reçue d'un autre téléphone est une bande ordinaire avec `owner`/`ownerDevice`, en lecture seule, absente de l'onglet Bandes. Le paquet de l'organisateur (`SyncBundle`) remplace parties et liste des bandes engagées chez le joueur ; les instantanés ne sont qu'ajoutés (jamais modifiés) ; une bande du joueur n'est jamais écrasée par le paquet, même si l'organisateur en a une version plus ancienne.
- **Choix** : l'organisateur fait autorité. Une partie supprimée chez lui disparaît chez les joueurs (avec ses instantanés).
- **Choix** : l'organisateur refuse une bande envoyée par un autre appareil que son propriétaire, et ne remplace jamais une de ses propres bandes.
- **Sauvegarde** : une campagne partagée s'exporte comme une campagne locale (sans rôle, code ni adresse) ; ses bandes reçues sont importées comme des bandes ordinaires, modifiables.
- **D2 (réseau)** : HTTP sur le réseau local (`lib/data/net/`), annonce mDNS (`bonsoir`, type `_registremaudit._tcp`), port 47474 ou un autre s'il est pris. **Choix** : le trafic n'est pas chiffré (HTTP en clair, `usesCleartextTraffic` sur Android, `NSAllowsLocalNetworking` sur iOS) ; il ne sort pas du réseau local et le code à 6 chiffres protège l'accès (5 essais faux par adresse, puis une minute de blocage). Les bandes échangées ne contiennent aucune donnée personnelle hors le nom de joueur saisi.
- **D2** : sur un partage de connexion ou un Wi-Fi d'invités, l'annonce mDNS peut être bloquée : l'adresse affichée par l'organisateur se saisit alors à la main.
- **D3 (écrans)** : « Ouvrir au partage » (menu de la campagne) tire un code et sert la campagne tant que l'application est ouverte ; « Rejoindre une campagne » (liste des campagnes, icône réseau) : campagne trouvée ou adresse, code, bande. Le joueur relit la campagne toutes les 5 secondes ; la partie déclarée par un joueur est contrôlée par l'organisateur avec les mêmes règles ; la fin de l'après-partie envoie la bande (ou la note rendue chez l'organisateur) ; la dernière après-partie rendue clôture la partie d'office ; l'organisateur peut forcer la clôture avec la dernière version reçue des bandes en retard.
- **Choix (D3)** : chez un joueur, la campagne est celle de l'organisateur : pas de modification du nom, du statut, du vainqueur, ni de retrait de bande ; « Quitter la campagne partagée » supprime sa copie (ses propres bandes restent, hors campagne, sans les instantanés de cette campagne). Chez l'organisateur, une bande d'un autre joueur ne se retire pas.
- **Limite (D3)** : Android peut couper le serveur quand l'application de l'organisateur passe en arrière-plan ou que l'écran s'éteint ; il reprend au retour dans l'application. À vérifier sur de vrais téléphones, comme la découverte mDNS (non testable en test automatique).
- **Tests de migration** : les cibles intermédiaires v3 à v8 au départ de v1 ou v2 ne sont plus vérifiables (la table des campagnes est créée avec ses colonnes v9) ; les migrations vers v9 le restent.

## Publication (L6)

- **Identifiant de l'application** : `fr.jyp.registremaudit` (Android et iOS), décidé le 29 décembre 2026. Définitif dès la première publication sur le Play Store.
- **Nom affiché** : « Le Registre maudit » (SPEC §7, décidé). Vérifier avant publication qu'il n'est pris ni sur le Play Store ni à l'INPI. L'identifiant du format de sauvegarde (`feuille-de-bande/sauvegarde`) n'a pas changé, pour que les fichiers déjà exportés restent lisibles.
