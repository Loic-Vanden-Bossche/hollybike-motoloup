# HollyBike · Feuille de route et spécifications des interfaces moto et vélo

Proposition du 29 décembre 2026, fondée sur le code local `d4b12615`. Les numéros 44 à 50 prolongent les [idées 1 à 9](idees-produit.md), les [idées 10 à 27](mdr.md) et l’[audit 28 à 43](audit-fonctionnel.md). Ils restent stables si l’ordre change. Chaque fonction a son propre repère, par exemple **44.3**. Aucune date de sortie n’est engagée.

## Sommaire

**[Couleurs du club](#les-couleurs-du-club-du-départ-au-bilan) · [Revue des 84 fonctions](audit-parcours-44-50.md) · [Intégration dans l’interface](#comment-utiliser-ce-cahier-des-charges) · [Critères de livraison](#contrôles-avant-livraison) · [Essais vélo](#les-quatre-essais-vélo-à-lancer-ensemble)**

**Je ferais de HollyBike l’application des sorties à deux roues.** Une association peut préparer un même week-end avec une boucle moto, une voie verte pour les familles, un tour gravel et une montée sportive. Chacun a son tracé, son matériel, son rythme et ses consignes. Tous se retrouvent pour le déjeuner. Une personne qui roule à moto le samedi et à vélo le dimanche garde un seul compte.

| Ordre | Mise à jour | Ce que l’on pourra faire | Pourquoi à ce stade |
|---|---|---|---|
| 1 | [44 · À moto et à vélo](#44--à-moto-et-à-vélo) | Rouler sur route, voie cyclable ou sentier avec le bon profil. | L’activité détermine les itinéraires, les horaires, le matériel et les statistiques de toutes les autres versions. |
| 2 | [45 · Le groupe au guidon](#45--le-groupe-au-guidon) | Partir de plusieurs villes, se séparer puis se retrouver. | Réunir les cinq dernières nouveautés autour des décisions de groupe. |
| 3 | [46 · Le club sans installation](#46--le-club-sans-installation) | Accepter une invitation sur iPhone et participer à un rallye interclubs. | Accueillir les membres, les invités et les bénévoles sur le web. |
| 4 | [47 · Les cols hors réseau](#47--les-cols-hors-réseau) | Manquer une bifurcation en mode avion et retrouver le groupe. | Valider le recalcul pour chaque pratique avant d’étendre les parcours. |
| 5 | [48 · L’atelier de parcours](#48--latelier-de-parcours) | Découvrir des chemins, les reconnaître et améliorer un itinéraire à plusieurs. | Alimenter les balades privées et la bibliothèque du club avec les retours du terrain. |
| 6 | [49 · Ma saison sportive](#49--ma-saison-sportive) | Préparer une cyclosportive, suivre sa progression et entretenir son matériel. | S’appuyer sur un carnet fiable, des profils et des parcours comparables. |
| 7 | [50 · Le grand voyage](#50--le-grand-voyage) | Traverser une région avec des sacoches ou à moto, en solo ou en groupe. | Combiner les acquis sur l’autonomie, les étapes, les participants et les dépenses. |

Chaque mise à jour rassemble **quatre lots de trois fonctions**. Le premier lot donne un résultat à essayer sur le terrain. Les suivants étendent ce parcours. Les priorités reposent sur le code et sur l’objectif d’ouvrir HollyBike à toutes les pratiques du vélo. Les indicateurs proposés restent à mesurer avec les utilisateurs.

**État des travaux.** Les sept mises à jour sont intégrées au code local. Au début des chapitres 44 à 50, les sections « Mise en œuvre » détaillent les fonctions réalisées, leurs limites et les essais à poursuivre. La prochaine étape de terrain consiste à rejouer les [quatre essais vélo](#les-quatre-essais-vélo-à-lancer-ensemble) et à comparer sur une même zone les accès proposés par le calcul cyclable en ligne et les retours hors connexion.

**Revue du 29 décembre 2026.** La [revue des parcours Android et web](audit-parcours-44-50.md) recense, lot par lot, les décisions d’interface, les anomalies corrigées et les essais à poursuivre. Les corrections portent en priorité sur le choix du bon trajet, la distinction entre une demande et une confirmation, la conservation de la saisie et le retour à l’écran d’origine. Les vérifications sur données fictives et les essais en situation réelle y sont distingués.

## Comment utiliser ce cahier des charges

Ce fichier réunit les sept mises à jour et les **84 fiches fonctionnelles et visuelles**. Les parcours décrivent l’interface cible. Les lots disposent de liens directs au début de chaque chapitre. Les liens vers le code identifient les écrans et composants disponibles aujourd’hui. Les nouveaux libellés, chiffres et situations de démonstration sont des propositions à valider sur maquette puis sur appareil.

Chaque fiche indique l’objectif, le point d’entrée, le comportement de l’écran et un test d’acceptation. Le bouton en gras désigne l’action attendue à cette étape. Un numéro comme **47.6** suffit pour retrouver une fonction. Les lettres A à D indiquent les lots dans leur ordre proposé. Les règles communes s’appliquent à chaque fiche, y compris à ses variantes hors connexion, aux notifications et aux prochaines fonctions ajoutées au fichier.

[Identité visuelle](#identité-visuelle-virage) · [Navigation](#où-ranger-une-nouvelle-fonction) · [États communs](#états-et-retours-à-prévoir) · [Contrôles avant livraison](#contrôles-avant-livraison) · [Tri des idées](#le-tri-des-43-premières-idées)

## Identité visuelle Virage

**Une seule interface HollyBike.** Quand une même personne passe de sa moto à son vélo, la carte, le bouton d’action et le retour au carnet gardent leur place. Les informations utiles à l’activité changent. Le nom, le logo disponible et les couleurs du club s’intègrent à cette structure. Aucun club, sport ou type de terrain ne demande un second thème.

### Les couleurs du club, du départ au bilan

**31 décembre 2026.** Dans **Identité du club → Couleurs**, les administrateurs choisissent l’**Accent** et la couleur des **Boutons**. Une seule couleur suffit pour les deux rôles. Le choix de la finition est indépendant. Par exemple, **Chrome · Reflet mobile** reprend la teinte du bouton, y compris pendant le reflet. **Virage** rétablit la palette standard. Pour retirer également l’effet, choisir **Aucun**. Les images et les textes du club restent en place.

| Partir rouler | Mode Ride à Chambéry | Bilan de la balade |
|---|---|---|
| ![Moto et Libre sélectionnés sur fond bleu nuit](../packages/frontend/public/assets/guide/ride-libre.webp) | ![Tracé et compteur en bleu acier sur la carte de Chambéry](medias/club-ride.webp) | ![La même famille de teintes en mode clair avec une action bleue](../packages/frontend/public/assets/guide/ride-export-club.webp) |

| Destination et profil de route | Balades privées | Ma balade en mode sombre |
|---|---|---|
| ![Les coches indiquent Moto, Destination et Rapide](medias/club-destination.webp) | ![Filtre Privés actif et tracés bleus dans le carnet](medias/club-prives.webp) | ![Le bouton Bilan moto reprend le bleu du club avec une finition Chrome](../packages/frontend/public/assets/guide/ride-bilan-club.webp) |

| Approche du départ | Alerte de groupe | Carnet et atlas |
|---|---|---|
| ![Distance à vol d’oiseau et commandes du guidage](../packages/frontend/public/assets/guide/ride-club-approche.webp) | ![Consigne violette et alerte Gravillons avec un pictogramme](medias/club-alerte.webp) | ![Le carnet du même club en mode sombre](medias/club-carnet.webp) |

Ces captures utilisent des données fictives. Les vignettes du carnet privé et les écrans d’approche et d’alerte présentent le rendu local sans tuiles. Le mode Ride et la fiche de la balade utilisent le fond cartographique de Chambéry. Le [studio en clair](../packages/frontend/public/assets/guide/web-0403.webp) et le [reflet Chrome en sombre](../packages/frontend/public/assets/guide/web-effet.webp) montrent comment essayer Grenat avant de l’enregistrer.

- **Choix et lecture.** Les sélections dans **Partir rouler**, les filtres et les onglets ont un fond plein. La coche distingue l’activité et le mode de balade. Les textes, les bordures, les commandes secondaires et les surfaces utilisent des nuances de la palette. Le bleu du gris acier de Chrome est renforcé à l’affichage. Les valeurs enregistrées restent inchangées.
- **Navigation et cartes.** Le départ est rond et l’arrivée porte un damier. La comparaison d’une variante utilise un trait continu et des pointillés. À vélo, les points signalent les pistes et les passages à pied, les hachures les portions inconnues. Le guidage garde les teintes du club quand on roule seul, en groupe, avec ou sans réseau. Les alertes associent un pictogramme à un message.
- **Changement de compte et de mode.** Les vignettes du carnet sont distinctes pour chaque palette. La bascule clair ou sombre du guidage s’applique aussi aux détails et au dialogue de sortie. L’application choisit immédiatement la variante voulue pour éviter de produire des cartes intermédiaires.
- **Limites visuelles.** Les photos et logos ajoutés par les membres et l’échelle de précipitations gardent leurs propres couleurs. L’icône du lanceur, le démarrage natif avant l’ouverture d’un compte et l’affichage du véhicule sont distincts du thème de l’application.
- **Recette.** Essayer un seul accent, deux couleurs proches puis deux couleurs très différentes. Vérifier la lisibilité de **Moto**, **Vélo**, **Libre**, **Destination**, **Boucle** et **Rapide**, puis ouvrir **Trajet** et **Privés**. Passer du jour à la nuit pendant le guidage. Changer de club et contrôler la vignette du même parcours, puis rétablir **Virage**. Vérifier aussi les effets avec les animations réduites.

### Les huit palettes en clair et en sombre

**Virage** reste le thème par défaut. Les captures de **Partir rouler** montrent le même écran, avec la même activité et le même mode de balade. Pour les sept autres palettes, chaque exemple associe la couleur du club à l’effet de bouton du même nom. L’administrateur peut les choisir séparément.

| [Voir les huit palettes en clair](medias/palettes-claires.webp) | [Voir les huit palettes en sombre](medias/palettes-sombres.webp) |
|---|---|
| ![De gauche à droite, Virage, Grenat, Glacier et Dune, puis Lilas, Forêt, Rallye et Chrome en clair](medias/palettes-claires.webp) | ![Les mêmes écrans en sombre, de Virage à Chrome](medias/palettes-sombres.webp) |

- **Fonds et textes.** Les fonds des sept palettes ont une luminosité comparable. En mode sombre, les panneaux verts de **Forêt** et bleus de **Glacier** laissent ressortir les libellés. En clair, les textes secondaires de **Dune** et de **Forêt** gardent un contraste proche de ceux de **Lilas**. Les couleurs saisies et enregistrées restent les mêmes.
- **Accent et boutons.** Sur **Partir rouler**, comparer la sélection **Libre**, l’action **Rouler en mode Ride** et le texte sous **Tester l’intercom**. Avec **Chrome**, le bleu de la sélection se détache du gris bleuté du texte. Le bouton principal utilise un bleu plus profond en clair et plus pâle en sombre. Si deux teintes personnalisées sont proches, HollyBike ajuste leur rendu sans changer les codes enregistrés. La coche reste visible pour identifier le choix actif sans se fier uniquement à la couleur.
- **Choix actifs.** Dans **Identité du club → Couleurs**, la coche dans la première pastille confirme la palette du club. Sur **Partir rouler**, les choix disponibles gardent un contour visible. Un fond plein signale l’activité ou le mode choisi. Sur le portail web, les onglets, filtres et boutons secondaires utilisent des textes adaptés au fond.
- **Boutons.** Les reflets restent visibles sur les côtés des boutons. La lumière des effets en mode clair et leurs ombres en mode sombre sont limitées pour garder les libellés longs lisibles. Essayer par exemple **Forêt** avec l’effet **Chrome · Reflet mobile**, puis **Dune** avec l’effet **Rallye · Départ lancé**.
- **Guidage.** Vérifier les contours de **Voix**, **Recalcul** et **Trajet**, la séparation entre la barre de progression et sa piste ainsi que l’unité **km/h**. Tester le changement de mode pendant une sortie.
- **Contrôles de rendu.** Les tests couvrent les sept palettes personnalisées, les huit effets, deux modes et quatre états du bouton, soit 448 rendus. Ils vérifient un contraste minimal de 4,5 pour 1 sous les libellés et de 3 pour 1 sur les contours et la progression du guidage. Les captures de référence de **Virage** sur **Partir rouler** sont identiques avant et après cette passe.

### Illustrations et images de remplacement

**31 décembre 2026.** Les images fournies avec HollyBike prennent les couleurs du club à l’affichage. Les fichiers d’origine restent intacts. Le changement de club, le passage du clair au sombre et le retour à **Virage** fonctionnent sans remplacer les fichiers en mémoire.

| Profil Android | Inscrits | Agenda web sur téléphone |
|---|---|---|
| ![Casque bleu acier et bouton Changer la photo](../packages/frontend/public/assets/guide/club-02-h01.webp) | ![Portraits de remplacement dans un club violet](../packages/frontend/public/assets/guide/club-07-d01.webp) | ![Montagnes vertes et tracé bleu en l’absence de photo](medias/club-agenda.webp) |

Le [profil web](../packages/frontend/public/assets/guide/web-0206.webp) montre le casque et le logo HollyBike du menu. Les [quatre couvertures saisonnières](medias/club-saisons.webp) et la [planche des composants Android](medias/club-illustrations.webp) regroupent les rendus de test. Les personnes, sorties et comptes présentés sont fictifs.

| Situation | Résultat attendu |
|---|---|
| Un membre n’a pas de portrait ou le téléchargement échoue | Le casque apparaît aux couleurs du club. Une photo ajoutée ensuite garde ses couleurs. En cas d’homonymie, vérifier l’identité du membre avant de modifier ses droits. |
| Une sortie n’a pas de photo | La couverture de sortie fournie par le club est prioritaire. À défaut, Android affiche une scène de saison et l’agenda web un paysage. Les titres, dates et contrôles restent lisibles. |
| Les données sont en cours de chargement, absentes ou indisponibles | Les zones d’attente, pictogrammes et messages utilisent la palette. Si les animations sont réduites, les cartes de parcours et de budget, l’avertissement de calendrier et la confirmation gardent un symbole fixe. |
| Une carte du serveur n’existe que dans une version | La même image peut servir pour le jour et la nuit. Le fond, le tracé et l’arrivée sont recolorés séparément. Si aucun aperçu n’est lisible, la vue indique son indisponibilité. |
| Le membre cherche un outil GPX ou une station | Les pictogrammes des outils et les 22 images des réseaux de stations gardent leur forme. Le nom reste lisible. Les hachures identifient la réserve de carburant. |
| La sortie donne lieu à un film souvenir | Sur [l’affiche du film](medias/club-affiche.webp), le titre, les initiales de remplacement et le décor de secours reprennent les couleurs du club. Les photos gardent leurs couleurs. Le choix d’une palette seule conserve la signature HollyBike. |
| Android reçoit une notification de club | Seules les couleurs du compte associé servent au badge. Les notifications discrètes restent génériques. Si la palette manque ou que le dessin prend trop de temps, Android utilise l’icône intégrée pour livrer l’alerte. |

**Vérification.** Tester une image absente, une adresse devenue invalide puis une photo valide. Changer de club et de mode avec les mêmes images en mémoire. Contrôler le casque, le logo du menu, la couverture, les vignettes et la confirmation. Rétablir **Virage** et vérifier la disparition des teintes du club précédent.

### Couleurs et hiérarchie

Suivre le [système Virage](design-system.md), le [thème Flutter](../packages/app/lib/theme/holly_theme.dart) et la [palette web](../packages/frontend/src/theme/palette.ts). Les valeurs ci-dessous servent à vérifier le rendu par défaut. Les composants lisent le thème actif, y compris sur une feuille ouverte depuis la carte.

| Rôle | Flutter et web | Clair / Sombre | Application aux nouveautés |
|---|---|---|---|
| Fond et surface | `primary` / `base` puis `primaryContainer` / `mantle` | `#eff5f4` / `#0a151c` et `#ffffff` / `#13252e` | Courbes de niveau discrètes en arrière-plan. Le centre des cartes et les chiffres restent dégagés. |
| Texte principal | `onPrimary` / `text` | `#132e36` / `#ecf7f6` | Titre, décision attendue, distance, prix et échéance. Toujours opaque. |
| Texte secondaire | `onPrimaryContainer` / `subtext-0` | `#48616a` / `#a7bfc3` | Source, date du relevé, portée du partage et détails. |
| Accent | `secondary` / `teal` | `#00695f` / `#55e1c3` | Sélection, lien, suivi actif et contour des actions de second rang. Remplaçable par l’accent du club. |
| Action principale | `copper` / `copper` | `#b04416` / `#ff9456` | Une action mise en avant dans la zone de décision. Utiliser le texte associé `onCopper` / `--on-action`. Le club peut personnaliser l’action. |
| Planifié et contenu photo | `HollyTheme.scheduled` / `sapphire` et `HollyTheme.gallery` / `mauve` | Saphir et mauve du thème | Dates à venir, tracé prévu, médias. Légende textuelle également visible. |
| Attente et erreur | `tertiary` / `yellow` et `error` / `red` | Ambre et rouge du thème | « À synchroniser » et « Accès refusé » ont chacun une icône et un texte. Réserver le rouge aux erreurs et actes destructifs. |

- Garder **Clair, Sombre, Système** et la préférence enregistrée sur l’appareil. Vérifier la lisibilité du bouton en thème de club et sur surface réelle, y compris avec une photo derrière. Si les couleurs du club se ressemblent, la forme, le texte et l’état sélectionné suffisent à comprendre le choix.
- Employer Inter. Sur Android, reprendre les titres du thème en 28, 18 et 14 pixels logiques selon leur niveau et conserver la taille de texte choisie sur l’appareil. Aligner les chiffres des horaires, distances et montants. Afficher « 12,4 km », « 650 m de montée », « 1 h 35 » et « 18,50 € ». Expliciter « D+ » à la première lecture.
- Reprendre les [espacements](../packages/app/lib/theme/spacing.dart) de 8 entre éléments liés, 12 dans un groupe, 16 aux bords et 24 entre sections. Préserver les angles de 20 à 24 des panneaux et de 14 des actions principales. Utiliser les composants de plateforme pour les autres dimensions.
- Garder les pictogrammes de l’écran hôte. Distinguer les activités par un pictogramme **et** un libellé. Sur une carte, doubler la couleur par un motif, un numéro ou une lettre. Un repère sélectionné affiche son nom et correspond à une entrée de liste.
- Les effets de verre, reflets cuivrés et transitions viennent des composants existants. Éviter les couches de flou empilées et les animations derrière des données de guidage. Si l’utilisateur réduit les animations, afficher directement l’état final et conserver le même ordre de lecture.

## Où ranger une nouvelle fonction

| Besoin | Point d’entrée à prolonger | Ce qui reste stable |
|---|---|---|
| Retrouver la sortie du jour | [Sorties](../packages/app/lib/event/screens/events_screen.dart) → Mes sorties, Club, Archives. [Carte d’accueil](../packages/app/lib/event/home/home_card.dart) selon l’avancement. | Conserver **Sorties · Explorer · Profil** et la [barre de reprise GPS](../packages/app/lib/shared/widgets/hud/hud.dart). Le trajet actif garde la priorité sur une suggestion de séance ou de balade. |
| Partir seul et trouver un outil | [Explorer](../packages/app/lib/search/widgets/search_directory.dart) → En route → [Partir rouler](../packages/app/lib/solo/solo_page.dart). | Moto ou Vélo définit la pratique. Libre, Destination et Boucle restent les modes de départ. Ajouter les nouveaux synonymes dans [la recherche](../packages/app/lib/search/search_destination.dart), par exemple « VAE », « recharge » et « compteur ». |
| Consulter une sortie | [Fiche](../packages/app/lib/event/screens/event_details_screen.dart) → Aperçu, Carte, Groupe, Souvenirs. | Aperçu prépare, Carte guide, Groupe coordonne, Souvenirs rassemble le bilan. Garder le libellé court « Album » lorsqu’il est utilisé. Les outils secondaires s’ouvrent depuis le bon onglet. |
| Revoir son activité | [Profil personnel](../packages/app/lib/profile/widgets/profile_page/profile_page.dart) → [Mon espace moto ou Mes deux-roues](../packages/app/lib/profile/rider/rider_screen.dart). | Conserver Carnet, Garage et Badges. Sur Android, un vélo enregistré ou une balade privée à vélo suffit à afficher « Mes deux-roues ». Dans Explorer, la rubrique « Mes deux-roues » propose aussi **Ma saison** et **Préparer les journées**. La recherche « Mon espace moto » retrouve le garage. |
| Utiliser le web | [Navigation](../packages/frontend/src/sidebar/SideBar.tsx), [en-tête](../packages/frontend/src/header/Header.tsx) et [accès aux pages](../packages/frontend/src/app.tsx). | Utiliser les mêmes composants pour les actions autorisées. Le membre voit ses sorties, l’invité sa seule invitation et le bureau les outils de gestion. Vérifier la portée côté serveur, y compris lors de l’ouverture d’un lien direct. |
| Suivre un itinéraire | [Mode Ride](../packages/app/lib/journey/screens/ride_mode.dart), [panneau de guidage](../packages/app/lib/journey/navigation/guide_panel.dart) et [Android Auto](android-auto.md). | Garder les commandes de consultation séparées du guidage actif. Sur l’écran moto projeté, utiliser les modèles natifs de l’hôte. Garder les formulaires et la préparation sur téléphone. |

### Construire l’écran avec les composants actuels

| Situation | Android | Web |
|---|---|---|
| Présenter une tâche complète | [EventWorkspace](../packages/app/lib/event/widgets/event_workspace.dart) avec `RideBackdrop`, retour, titre court et panneau. Largeur maximale actuelle de 680 pixels logiques. | [Card et styles Virage](../packages/frontend/src/polish.css), titre, contexte, contenu et actions. Reprendre [l’identité du club](../packages/frontend/src/associations/ClubIdentity.tsx) quand elle est disponible. |
| Choisir un outil | [RideActions et RideAction](../packages/app/lib/ui/widgets/ride_actions.dart) pour un groupe de lignes, détail court et accès sur toute la ligne. | [Field, Tabs, Feedback et useAction](../packages/frontend/src/club/shared.tsx) pour les champs, sélections, messages et envois. |
| Régler une option | [showRideSheet](../packages/app/lib/ui/widgets/modal/ride_sheet.dart) avec titre, résumé, fermeture et contenu défilant. Largeur maximale de 600, hauteur maximale de 87 % de l’écran. | Panneau de détail dans la même page, fenêtre de confirmation pour une décision ponctuelle. Replacer le focus sur la commande d’origine à la fermeture. |
| Modifier une liste et sa carte | [MapSurface](../packages/app/lib/ui/widgets/map_surface.dart) et panneau qui respecte la zone de la prochaine manœuvre. Conserver la carte montée au retour. | [Mise en page du club](../packages/frontend/src/club/workspace.css) en une colonne puis `hb-split` à partir de 68 rem. Les [fonds et outils de carte](../packages/frontend/rideAssets.ts) sont communs aux deux interfaces. |
| Sauvegarder ou quitter | [UnsavedChanges](../packages/app/lib/ui/widgets/unsaved_changes.dart) pour la flèche, le geste retour et la fermeture. Mettre la validation à portée après fermeture du clavier. | Signaler les modifications avant sortie, préserver les valeurs invalides et revenir au premier champ en erreur. Le retour navigateur restaure filtre, sélection et défilement. |

Sur téléphone, afficher d’abord le prochain geste utile et déplacer les options détaillées dans une feuille. Pour une édition en plusieurs étapes, ouvrir un écran complet. Sur le web, conserver le tiroir de navigation sous 48 rem et les lignes de tableau converties en fiches quand le conteneur le prévoit à 46 rem ou moins. Vérifier que le montant, l’état et le bouton appartiennent visuellement au même élément après ce changement.

### Formulaires et choix sur Android · 31 décembre 2026

![Les défis du club en thème Virage, la création en thème Chrome et la contribution à un lieu connu](medias/defis-du-club.webp)

De gauche à droite, les trois captures montrent un club sans défi, la saisie de l’objectif et la vérification d’une découverte. Les données sont fictives. Pour retrouver ces écrans, ouvrir **Défis et badges** dans le carnet, ou **Ma saison** → **Club** → **Défis**.

| Situation | Comportement attendu |
|---|---|
| Changer de rubrique | [RideTabs](../packages/app/lib/ui/widgets/bar/ride_tabs.dart) distingue la page active des filtres. Les rubriques défilent horizontalement si les libellés demandent plus de place. |
| Saisir une valeur | [Les champs communs](../packages/app/lib/ui/widgets/inputs/glass_input_decoration.dart) reprennent le fond du club, un contour arrondi et un contour d’accent sur le champ actif. En cas d’erreur, lire le message sous le champ. |
| Choisir une activité, une monture, un membre ou une étape | [RideChoiceField](../packages/app/lib/ui/widgets/inputs/ride_choice_field.dart) ouvre une liste avec une coche. Au-delà de dix choix, la recherche accepte les mots sans accent. Fermer la liste conserve la valeur. Choisir explicitement **Sans étape** ou **Sans prestation** retire l’association. |
| Valider sur un petit écran | [RideSheetForm](../packages/app/lib/ui/widgets/modal/ride_sheet.dart) garde l’action au-dessus du clavier quand la place le permet. Si la hauteur disponible est trop faible, l’action défile avec le formulaire. |
| Créer un défi | La personne qui administre le club indique **Objectif commun**, choisit **Activité** puis règle **Nombre de découvertes** au clavier ou par pas de un, de 1 à 500. La valeur initiale est de 20. Si la saisie a changé, fermer propose de l’enregistrer, de la reprendre ou de l’abandonner. |
| Contribuer | Le membre lit le nombre de lieux reconnus et le pourcentage atteint. **Proposer ma contribution** affiche le total prévisible avant l’envoi. Un doublon laisse le total inchangé. Le nom du lieu est partagé, la vitesse et la position restent privées. |
| Reprendre après un échec | Le défi, la contribution ou les variantes de séance restent modifiables si l’envoi échoue. Pendant une demande, la validation est désactivée pour éviter un second envoi. |

Les mêmes composants servent dans le carnet, les entraînements, l’atelier de parcours, les outils de groupe, les voyages, le garage et les dépenses. Les captures du [guide de la saison](../packages/frontend/src/guide/seasonTopics.ts) sont produites avec les [tests de parcours Flutter](../packages/app/test/season_test.dart).

### Actions secondaires, carnet et voyages · 31 décembre 2026

![Les trois points d’une étape, le relevé du compteur et la déclaration d’un paiement partiel dans l’application](medias/controles-mobiles.webp)

Les captures proviennent de l’application avec des données fictives. Elles montrent le menu d’une étape inactive, la comparaison entre le compteur estimé et le relevé de la moto, puis un second envoi partiel. Les couleurs viennent du thème actif.

| Parcours | Comportement à vérifier |
|---|---|
| Menus et confirmations | Le [menu commun](../packages/app/lib/ui/widgets/menu/glass_popup_menu.dart) tient compte de la hauteur réelle des libellés, du clavier et des bords de l’écran. Vérifier la dernière option avec le texte agrandi. En paysage, les actions d’une [confirmation](../packages/app/lib/ui/widgets/modal/glass_dialog.dart) restent accessibles en faisant défiler la fenêtre. |
| Étapes de la sortie | L’aperçu et la frise proposent le même menu. **Définir comme actuelle** apparaît seulement quand l’étape peut être activée. Refuser un nom vide. Avant le retrait, relire le nom puis vérifier que **Annuler** laisse l’étape en place. |
| Budget et dépenses | Dans le brouillon et les dépenses, **Retirer le budget** demande confirmation. Les dépenses restent enregistrées. Leur suppression se fait séparément, depuis les trois points de la dépense. Le justificatif s’agrandit avec deux doigts. |
| Remboursements | Comparez le destinataire, le montant et la date. Pour 35 € à envoyer, saisir 15,45 € doit afficher 19,55 € restants. Un montant supérieur au reste dû bloque la déclaration. Le destinataire confirme la réception du paiement effectué hors de HollyBike. |
| Entretien et trajets | Un carnet vide propose **Planifier** et **Ajouter**. La saisie du compteur conserve la valeur en cas d’échec. Sur un profil, une coche indique l’ordre des trajets. La recherche reste renseignée pendant le changement de tri. |
| Hébergement et documents | Les personnes déjà logées restent identifiables pendant l’attribution des chambres. Vérifier le choix de la journée et le document associé. Une suppression de journée rappelle les conséquences avant validation. |
| Boucles et météo | Relire le nombre de lieux avant le partage. **Annuler** garde la sélection. Pour choisir un créneau, comparer le jour, l’heure, le lieu et la distance des étapes disponibles. Le point de rendez-vous du plan B se choisit dans la même présentation. |
| Carte et hors connexion | Les repères enregistrés restent consultables sans carte ni position GPS. Le choix des couches, les notes et le rendez-vous utilisent les panneaux du club. Les sources cartographiques restent accessibles par le bouton d’information ou les crédits de la carte. |
| Photos, mémos et liens | Tester le zoom, le retour et le cas d’une image indisponible. Fermer le mémo par la croix ou par **Arrêter la lecture** doit arrêter le son. Si le navigateur est indisponible, seul **Copier le lien** demande la copie de l’adresse. |

### Reprendre une action interrompue sur Android · 31 décembre 2026

![Une actualisation manquée dans l’agenda, les filtres du carnet et les photos conservées sur l’appareil](medias/reprise-carnet-photos.webp)

Les trois captures utilisent des données fictives. Pour vérifier ces parcours, essayer une première fois avec la connexion, la couper au moment de charger la suite puis la rétablir. Vérifier également le retour Android et la fermeture par la croix avec le texte agrandi.

| Parcours | Comportement attendu |
|---|---|
| [Connexion et récupération](../packages/app/lib/auth/screens/login_screen.dart) | Un refus reste visible au-dessus des champs. La carte revient sur le message et le mot de passe est masqué. Dans **Mot de passe oublié ?**, deux appuis rapides sur **Envoyer** déclenchent une seule demande. Pendant l’envoi, l’adresse et le serveur restent fixes. En cas d’échec, le formulaire reste disponible pour corriger l’adresse ou relancer. Le retour après succès préserve la confidentialité du compte. |
| [Agenda](../packages/app/lib/event/widgets/events_list/events_sections_list.dart) | **Sorties non actualisées** apparaît avant les dates quand l’actualisation échoue. Si seule la suite manque, **Réessayer** se trouve après la dernière sortie chargée. Les listes du club et du profil conservent leurs éléments pendant une coupure. Vérifier qu’un changement de compte écarte aussi une réponse tardive de l’ancien compte. |
| [Notifications](../packages/app/lib/notification/inbox_screen.dart) | Après **Voir les précédentes**, une panne laisse les messages visibles. **Réessayer** reprend au même endroit et garde **Toutes** ou **À lire**. Changer de filtre charge une nouvelle liste. |
| [Explorer](../packages/app/lib/search/bloc/search_bloc.dart) | Les recherches de profils et de sorties avancent indépendamment. Si les profils manquent, charger d’autres sorties doit laisser **Profils indisponibles** à l’écran, et inversement. **Réessayer** redemande uniquement la page en échec. La saisie d’une nouvelle recherche écarte les réponses tardives. Les outils locaux restent accessibles. |
| [Carnet de route](../packages/app/lib/profile/rider/journal_filter.dart) | Choisir le tri, le mois, la pratique ou la moto depuis **Trier et filtrer**. Fermer sans appliquer préserve les choix précédents. **Réinitialiser** puis **Appliquer** garde les mots recherchés. Quand le résultat est vide, **Effacer les filtres** retire aussi ces mots. Les deux actions conservent l’onglet. Les longues listes acceptent plusieurs mots dans le désordre, avec ou sans accents. |
| [Photos conservées](../packages/app/lib/solo/retained_photos.dart) | Supprimer le dernier tracé synchronisé depuis un autre appareil. Dans **Explorer**, vérifier que **Mes balades privées** reste proposé sur le téléphone contenant des photos. Les vignettes restent accessibles en paysage. Agrandir une photo, l’exporter, puis tester l’annulation de la suppression. Changer de compte pendant la confirmation et vérifier que la photo disparaît de l’écran et que la suppression est bloquée. |

### Préparer, suivre et retrouver une balade sur Android · 31 décembre 2026

![Les écrans Partir rouler, Rejoindre le départ et Ma balade dans trois palettes de club](medias/balade-depart-guidage-bilan.webp)

Les captures proviennent de l’application avec des données fictives. Les écrans reprennent les couleurs du club. Le thème Virage reste inchangé.

| Parcours | Vérifications à effectuer |
|---|---|
| [Partir rouler](../packages/app/lib/solo/solo_page.dart) | Choisir **Moto** puis **Vélo**. Vérifier la coche, le pictogramme de **Libre** et l’accès à **Choisir mon vélo**. Sur un petit écran ou en paysage, l’illustration d’accueil laisse la place aux commandes. Sur un écran de 320 × 600, vérifier que les deux actions **Rouler en mode Ride** et **Enregistrer uniquement** sont visibles en mode libre à moto. À 320 × 568 avec le texte à 200 %, les trois modes apparaissent avant l’explication de la confidentialité. Toute l’explication reste accessible avant le démarrage. Le test de l’intercom et le radar se trouvent sous les actions de départ. |
| [Destination](../packages/app/lib/solo/solo_destination.dart) | Saisir une adresse dans **Lieu en France**, tourner le téléphone et vérifier que les mots sont conservés. Une recherche trop courte doit montrer l’erreur sous le champ. Après une recherche réussie, le premier lieu proposé doit être visible et sélectionnable. Vérifier aussi la recherche depuis le mode Ride. |
| Boucle | Vérifier les kilomètres annoncés par le curseur. L’action de calcul dépend de la pratique, **Proposer une boucle** à moto et **Calculer à vélo** à vélo. Après calcul, **Autre boucle** reste disponible dans la préparation des variantes. |
| [Mon trajet](../packages/app/lib/journey/navigation/guide_details.dart) | À l’arrêt, toucher **Trajet**. Les lignes **Mon groupe** et **Stations** se présentent selon les services disponibles. Les explications de la carte, de la météo et du radar utilisent toute la largeur sous chaque interrupteur. Déplier **Voix et intercom**, répéter la consigne puis revenir au guidage. Reprendre le mouvement doit fermer les réglages. |
| [Ma balade](../packages/app/lib/solo/solo_detail.dart) | Rouvrir une balade terminée depuis l’historique. Lire la distance, la durée et le dénivelé avec le texte agrandi. Ouvrir **Bilan moto** en paysage. Sur une trace disponible, contrôler l’export GPX et **Ajouter une note de terrain**, y compris après redémarrage. Vérifier les actions de création, de reprise du brouillon ou d’ouverture de la sortie selon le lien existant avec le club. |
| Photos privées | Ouvrir une vignette, zoomer et tester **Exporter la photo**. Vérifier que l’annulation de **Supprimer cette photo** garde le cliché. La synchronisation du tracé laisse les photos sur le téléphone. Le partage vers une autre application reste à vérifier sur un appareil Android. |

#### Guidage en paysage et texte agrandi

![À gauche, la distance est écrasée par la mention Tracé local. À droite, la consigne à 240 m et les gravillons à 150 m sont lisibles séparément.](medias/guidage-paysage-comparaison.webp)

Le même scénario est affiché avant et après correction à 540 × 368 avec le texte à 200 %. La distance du prochain virage garde une place réservée, même avec **PUIS** et **TRACÉ LOCAL**. Une rue très longue est abrégée dans l’alerte, sans réduire le titre du danger. Le libellé complet reste disponible aux lecteurs d’écran.

Les [tests du tableau de bord](../packages/app/test/guide_dashboard_test.dart) vérifient également les formats 320 × 480, 480 × 320 et 740 × 330 avec les marges système. Les commandes à l’arrêt conservent une zone tactile d’au moins 48 pixels logiques dans ces cas. Quand la hauteur manque, les raccourcis du groupe, de la météo et du trafic passent sous la carte. Vérifier que le tracé reste dégagé et que le bouton **Annuler** répond après l’ajout d’une pause essence.

### Profil, alertes et outils du club sur Android · 31 décembre 2026

![Réglages et comptes, horaires silencieux et pointage en attente d’envoi](medias/profil-alertes-et-appel.webp)

Les trois captures montrent les écrans Flutter à 390 × 844 avec des données fictives. Les interrupteurs, menus et actions reprennent la palette active. Le thème Virage reste inchangé.

| Parcours | Vérifications à effectuer |
|---|---|
| [Profil](../packages/app/lib/profile/widgets/profile_banner/profile_banner.dart) | Vérifier le club actif puis toucher **Modifier le profil**. Passer en paysage et agrandir le texte. Le nom, le club et le bouton doivent rester accessibles. Si le profil ne se charge pas, **Réessayer** et **Réglages et comptes** restent disponibles. |
| [Réglages et comptes](../packages/app/lib/profile/widgets/profile_modal/profile_modal.dart) | Ouvrir la roue dentée. Reconnaître le compte actif à sa coche. Passer de **Clair** à **Sombre**, puis revenir à **Système**. Avec plusieurs comptes, retrouver **Changer de compte** au-dessus de **Ajouter un compte**. |
| [Mes alertes](../packages/app/lib/notification/alert_settings.dart) | Modifier une alerte dans **Mes sorties**. **Enregistrer** apparaît en bas et disparaît si on revient au choix initial. Les préférences par section sont appliquées immédiatement. Vérifier le passage à minuit dans **Horaires silencieux** et le retour aux heures à corriger si elles sont identiques. Désactiver les alertes doit rester possible. |
| [Suivi en direct](../packages/app/lib/notification/ride_settings_screen.dart) | Choisir **Cockpit personnalisé**, cocher trois mesures, en remplacer une puis remonter **Durée**. Toucher **Revoir l’aperçu GPS** pour vérifier l’ordre. Le cadenas et **Guidage** simulent un affichage. C’est le réglage **Indications sur écran verrouillé** qui change la visibilité sur le téléphone. |
| [Ma saison et Atelier de parcours](../packages/app/lib/ui/widgets/bar/ride_tabs.dart) | Lorsque la barre déborde, ouvrir **Toutes les rubriques**. Choisir un onglet éloigné, tourner le téléphone et vérifier que l’onglet actif reste visible. Contrôler aussi les intitulés entiers dans la liste avec le texte agrandi. |
| [Hors connexion](../packages/app/lib/offline/offline_page.dart) | Comparer la date de copie avec le dernier changement de programme, puis **Actualiser la copie**. Vérifier l’avancement et l’annulation du téléchargement. Choisir une **Étape**, contrôler le lieu d’arrivée et distinguer **Guidage hors connexion** de **Enregistrer mon trajet**. Sous **Sur place**, retrouver les stations et le groupe. |
| [Appel au regroupement](../packages/app/lib/event/group/roll_call.dart) | Pointer une personne sans réseau. Sa ligne indique **Sur ce téléphone** et les compteurs restent ceux du club. Si la réponse a changé entre-temps, ouvrir la ligne **À revoir**, comparer les deux réponses et confirmer son choix ou toucher **Effacer la réponse locale**. Contrôler les **Présences reçues** après envoi. |

Les tests de widgets couvrent notamment les écrans de 320 pixels de large et le texte agrandi jusqu’à 200 %. Pour la vérification sur téléphone, contrôler également les marges système en paysage, le rendu des notifications par Android et le retour dans HollyBike depuis les réglages système.

### Collections, préparation des boucles, sondages et entretien sur Android · 31 décembre 2026

![De gauche à droite, deux lieux sélectionnés dans Collections, une date retenue dans Mon vote et les prochaines échéances des roues du vélo Opale.](medias/collections-sondages-entretien.webp)

Les captures proviennent des écrans Flutter avec des lieux, des participants et des montures fictifs. Les commandes reprennent les couleurs du thème actif. Les cinq articles du guide présentent également les choix intermédiaires, les validations et la reprise après une coupure.

| Parcours | Comportement attendu et points à contrôler |
|---|---|
| [Collections](../packages/app/lib/journey/loops/collections.dart) | Cocher des lieux, puis les déplacer. Chaque coche suit le lieu après confirmation de l’enregistrement. Retirer un autre lieu et renommer la liste conservent les choix. Un changement de collection ou une version plus récente reçue lors de l’actualisation efface la sélection pour éviter d’associer les coches aux mauvais lieux. |
| Ajout depuis le carnet | Ouvrir une collection avec un lieu **À ajouter**. Renommer la liste, puis ajouter ce lieu. En cas d’échec, **Reprendre la saisie** rouvre le nom ou la fiche avec les valeurs saisies. Dans **Choisir un lieu**, vérifier les erreurs de latitude et de longitude, la virgule décimale et la confirmation avant d’abandonner la saisie. |
| Sélection et partage | Dans une longue liste, les commandes restent accessibles en bas dès la première sélection. Le maximum est de dix lieux. Dans **Aperçu du partage**, retirer un lieu puis fermer pour annuler. Seuls les lieux confirmés figurent dans le lien. Modifier les coches après création masque le raccourci de partage de l’ancien lien. **Révoquer le lien** reste accessible tant que le lien est actif. |
| [Rentrer avant](../packages/app/lib/journey/loops/workshop.dart) | Choisir le départ, les horaires et la **Pratique**. Importer une sélection sur une boucle déjà préparée. **Ajouter à la suite** conserve les étapes existantes et ignore les coordonnées déjà présentes. Au-delà de dix lieux, cette action est désactivée. **Remplacer les lieux** reprend la sélection complète. Fermer sans choisir conserve le parcours. La flèche de la boucle permet de changer l’ordre pour cette balade seule. |
| [Sondages du club](../packages/app/lib/event/polls/poll_page.dart) | Après une coupure, utiliser **Réessayer** directement sur le sondage. Dans [Mon vote](../packages/app/lib/event/polls/poll_ballot.dart), choisir plusieurs dates puis abaisser **Mon plafond (€)**. Vérifier les choix retenus et écartés. **Effacer mon plafond** rétablit les dates encore disponibles avant enregistrement. Le vote et l’inscription à la sortie restent deux actions distinctes. |
| [Composants](../packages/app/lib/season/gear.dart) | Comparer les kilomètres et les heures avant chaque échéance. Ouvrir **Historique et factures** et vérifier la dernière intervention. Tester une intervention antérieure à la première pose et un retrait antérieur à la dernière intervention. En cas de refus, corriger la saisie dans le formulaire resté ouvert. |
| Consommation | Pour une moto puis un vélo électrique, contrôler le **Dernier relevé**. Refuser une date antérieure ou identique, un compteur qui recule ou une charge qui ne progresse pas. Comparer **Dépenses totales** et **Dernière moyenne**. Une nouvelle tentative après un échec ne doit pas convertir une seconde fois les montants en centimes. |

Les [tests des boucles](../packages/app/test/loop_workshop_test.dart) couvrent notamment une collection de 80 lieux à 320 × 640 puis 640 × 320 avec le texte doublé. Les [tests du vote](../packages/app/test/ride_poll_test.dart) vérifient également le retour du clavier et les changements de disponibilité. Les [tests d’entretien](../packages/app/test/season_test.dart) utilisent aussi les palettes Glacier et Grenat sur écran étroit.

### Commandes communes, voyages et outils hors connexion sur Android · 1er janvier 2027

![De gauche à droite, les étapes de la journée avec leurs dates d’affectation, la recherche d’une station hors connexion et la sélection des chapitres du récit.](medias/voyage-guidage-et-saison.webp)

Ces écrans Flutter utilisent des données fictives. Les couleurs de Virage sont conservées. Pour vérifier le contraste, refaire les parcours avec les couleurs du club en mode clair et en mode sombre.

| Écran | Parcours à essayer et résultat attendu |
| --- | --- |
| [Commandes partagées](../packages/app/lib/ui/widgets/inputs/ride_switch.dart) | Dans **Messages de la sortie**, toucher le libellé puis le bouton de **Alertes du groupe**. Une pression change le réglage une seule fois. Agrandir le texte et vérifier que l’explication reste entière sous la ligne. Dans une section dépliante, le chevron et le titre restent visibles à l’ouverture. |
| [Durée de sortie](../packages/app/lib/event/widgets/event_form/event_form.dart) et [suivi GPS](../packages/app/lib/event/widgets/details/position/event_position_switch.dart) | À la création, activer **Définir une durée** pour afficher **Heure de fin**. Pendant la sortie, toucher **Partager ma position** et annuler la confirmation. Le partage reste coupé. Après activation, vérifier la différence entre **En attente de position…** et la limite de partage indiquée dans **Groupe**. |
| [Modifier la journée](../packages/app/lib/event/trip/day_editor.dart) | Cocher une étape. Le compteur se met à jour. Un cadenas et une date indiquent les étapes déjà affectées. Vérifier les heures sur un petit écran, puis revenir à la première erreur en cas de saisie incorrecte. Pour une journée de repos, laisser la sélection vide. |
| Réservations et chambres | Ajouter une nuitée et y attribuer deux chambres. Supprimer la première et en créer une troisième. Le numéro proposé est disponible. Saisir un nom déjà pris pour vérifier que **Attribuer** reste bloqué. Retirer les chambres avant de supprimer l’hébergement. |
| [Couverture hors connexion](../packages/app/lib/offline/rescue/coverage_card.dart) | Comparer les dates de **Tracé**, **Fond de carte** et **Recalcul**. Choisir la largeur de la **Zone de secours**. Le volume estimé et l’espace libre restent visibles si le téléchargement est bloqué. Après **Tester la couverture**, sélectionner une ligne dans **Voir les zones**. L’aperçu revient à l’écran. Replier et rouvrir le panneau avec la même copie conserve le diagnostic. |
| [Guidage hors connexion](../packages/app/lib/offline/rescue/rescue_tools.dart) | À l’arrêt, ouvrir **Pauses** et choisir **Station** puis un carburant. Passer à **Fontaine** pour masquer les carburants. **Chercher sur ce téléphone** amène aux résultats, avec la date, le détour et le temps prévu. À vélo, vérifier aussi **Pompe**, **Recharge** et **Retour sur la trace**. Les commandes restent dans le guidage et se ferment à la reprise du mouvement. |
| [Choisir les couches](../packages/app/lib/offline/field_layers.dart) | Vérifier le volume et le zoom des couches. Modifier **Intersections**, puis toucher **Retour à la carte**. Les réglages sont propres à la pratique. Si l’aperçu échoue après l’enregistrement, un message explique comment le retrouver. |
| [Autonomie du téléphone](../packages/app/lib/offline/device_trial.dart) | Démarrer l’essai sur le téléphone débranché et suivre la progression. Durant les cinq premières minutes, **Terminer la mesure** reste indisponible et **Annuler** reste accessible. Vérifier la réaction à une coupure du GPS et le bilan de stockage. |
| [Rendez-vous](../packages/app/lib/offline/meeting_code.dart) | Vérifier le lieu et la version sous le code QR. Laisser la fenêtre ouverte dix minutes. Le code expiré disparaît et un message indique comment en afficher un nouveau. |
| [Récit de saison](../packages/app/lib/season/book.dart) | Choisir les chapitres dans l’ordre de lecture. **Gérer mes accords** règle les autorisations. Sélectionner séparément les éléments autorisés dans **Contenu**, puis toucher **Prévisualiser le montage**. Une modification invalide l’aperçu, même en cours de chargement. **Exporter le livre** est proposé sous l’aperçu à jour. |

Les [tests des commandes](../packages/app/test/ride_controls_test.dart) parcourent les palettes du club et le thème par défaut. Les [tests du guidage](../packages/app/test/rescue_guidance_test.dart) vérifient notamment le retour à l’aperçu et les choix à 320 × 640 avec le texte doublé. Les mesures de batterie, la voix et le GPS restent à contrôler sur téléphone en conditions réelles.

## États et retours à prévoir

| Situation | Réponse attendue de l’interface | Critère observable |
|---|---|---|
| Ouverture et mise à jour | Réserver la place des cartes et des chiffres. Garder le dernier contenu utilisable, sa date et la mention « Actualisation… ». | Le bouton sous le doigt reste à sa place. Une réponse ancienne ne remplace jamais la sélection courante. |
| Première utilisation et filtre vide | Expliquer comment obtenir un premier résultat. En présence de filtres, offrir « Effacer les filtres ». | Un service en panne ne produit jamais un écran de première utilisation trompeur. |
| Connexion interrompue | Distinguer « Sur ce téléphone », « En attente d’envoi », « Reçu » et « À revoir ». Préciser ce qui reste utilisable et l’heure du dernier échange. | Un enregistrement local ne confirme ni une présence distante ni la dernière version d’un trajet. Les données privées restent liées au bon compte et au bon serveur. |
| Envoi, conflit et réussite | Garder le libellé et la place de l’action, signaler le traitement puis actualiser le résultat au même endroit. En conflit, comparer les écarts avant de réessayer. | Un double appui ne crée aucun doublon. Une erreur laisse les saisies récupérables et une correction possible. La réussite est visible après retour à la liste. |
| Autorisation ou lien révoqué | Expliquer le besoin au moment du geste. Proposer si possible une saisie manuelle, un import ou un retour au dernier écran accessible. | Au changement de compte, retirer cartes, photos, dossiers et actions du précédent. Un message d’erreur ne révèle ni coordonnées privées ni lien d’accès. |
| Guidage en cours | Réserver le haut à la manœuvre, le centre au trajet et le bas à l’information utile. Les décisions de groupe, réglages et comparaisons attendent l’arrêt. | Une perte GPS ou une montée lente ne déverrouille aucune interaction avancée. Préserver le guidage quand un outil secondaire échoue. |
| Fin du trajet | Séparer « Terminer mon trajet », « Clôturer la sortie pour tous », la fin du guidage et l’arrêt du partage personnel. Donner la portée de l’action avant confirmation. | Une prolongation de la sortie ne réactive pas le partage. Le retour du réseau ne transforme jamais le journal passé en positions en direct. |

**Accessibilité à vérifier partout.** Conserver les cibles tactiles de 48 pixels logiques sur Android, y compris pour la fermeture et les commandes de carte. Avec le texte à 200 %, déplacer les actions sous le texte dès que nécessaire. Donner un nom, une valeur et un état aux commandes lues par TalkBack. Rendre les graphiques accessibles sous forme de liste ou de tableau. Autoriser la saisie ou les boutons pour les gestes de glissement. Sur le web, rendre la sélection et la validation possibles au clavier avec focus visible. Annoncer les changements importants une seule fois, sans lire chaque nouveau point GPS.

## 44 · À moto et à vélo

[A. Rouler et enregistrer dès le premier essai](#a--rouler-et-enregistrer-dès-le-premier-essai) · [B. Trouver une route adaptée](#b--trouver-une-route-adaptée) · [C. Adapter le guidage au terrain](#c--adapter-le-guidage-au-terrain) · [D. Préparer la sortie à la façon d’un cycliste](#d--préparer-la-sortie-à-la-façon-dun-cycliste)

*Samedi, Léa roule à moto. Dimanche, elle charge un GPX gravel, grimpe lentement, pousse son vélo sur 200 m puis retrouve son groupe. Sa sortie compte pour le vélo et sa prochaine révision moto reste inchangée.*

### Mise en œuvre de la première mise à jour

Le profil suit chaque parcours du départ jusqu’au bilan. Pour commencer sur Android, ouvrir **Explorer → Partir rouler**, puis choisir **Moto** ou **Vélo**. Pour une sortie du club, l’organisateur définit la pratique de l’étape et le participant choisit son équipement. Dans **Profil → Garage → Mes vélos**, ajouter, modifier ou retirer une fiche. Les fiches illustrées du [guide vélo](../packages/frontend/src/guide/cycleTopics.ts) expliquent les réglages.

| Situation | Comportement à vérifier dans l’application |
|---|---|
| Première balade sans compte supplémentaire | Choisir un vélo de prêt, régler l’allure et importer un GPX privé. Les tronçons disjoints ont des départs distincts. Reprendre le dernier fichier sans réseau. |
| Sortie à assistance électrique | Indiquer la charge, la capacité et les bagages. La fourchette affichée est indicative. Vérifier la date du relevé et les lieux de recharge sur le trajet. |
| Planification en club | Créer les sections et régler les abonnements. Vérifier le niveau technique et l’effort avant inscription. Révoquer un lien de difficulté et vérifier qu’il ne donne plus accès à la fiche. |
| Passage du vélo à la moto | Comparer les compteurs avant et après synchronisation, y compris si la moto active a changé. Vérifier la correction d’une portion poussée sans modifier les points GPS. |

**Configuration du calcul en ligne.** L’[API de calcul vélo](../packages/backend/src/main/kotlin/hollybike/api/services/roadbook/CycleRouting.kt) demande une [instance BRouter configurée](developpement.md) avec les profils et les données de la région. Sans ce service, le suivi d’un GPX reste disponible. Un échec de calcul ou une réponse sans données vélo n’autorise aucun remplacement par le profil voiture. Les temps d’un GPX sans horaires utilisent l’allure choisie ou une estimation propre à la pratique.

### Écran de référence · Partir rouler

| Position | Exemple affiché | Interaction |
|---|---|---|
| Haut de l’écran | Partir rouler · Vélo sélectionné | Changer de pratique, puis retrouver « Gravel · Vélo de Léa ». Le vélo de location est disponible sans création obligatoire d’une fiche. |
| Choix de la sortie | Libre · Destination · Boucle | Garder les [trois modes actuels](../packages/app/lib/solo/solo_page.dart). Ajouter « Importer un GPX » comme action secondaire à côté des outils de parcours. |
| Zone centrale | Carte du Vercors · 32,6 km · 480 m de montée | Toucher la bande de terrain pour déplacer le repère sur la carte. La carte ne masque ni le profil ni l’état de vérification des accès. |
| Bas de l’écran | « Suivre le tracé » puis « Modifier » | Selon le mode, reprendre « Rouler en mode Ride » ou « Démarrer avec guidage ». L’option d’enregistrement seul reste accessible. |

**Continuité.** L’[import de sortie du club](../packages/app/lib/event/widgets/journey/upload_journey_menu.dart) sert de référence pour le futur import privé. Expliquer la destination du fichier avant de l’importer. L’entrée [Mon espace moto sur le web](../packages/frontend/src/club/Garage.tsx) suit le même principe de libellé selon les pratiques.

### A · Rouler et enregistrer dès le premier essai

#### 44.1 · Profil par activité

Le club ou le membre en solo choisit la pratique par parcours. À moto ou à vélo, chacun renseigne sa monture et son chargement. L’assistance électrique peut s’ajouter à tout profil vélo, de la balade sur voie verte à la route sportive, au VTC, au gravel ou au VTT.

- **Accès** — Android · Explorer → Partir rouler. Web · Édition d’une étape.
- **Interface** — Placer « Moto / Vélo » avant le choix du parcours. À vélo, une ligne résume « Gravel · Sans assistance · Sacoches ». **Choisir mon vélo** ouvre le garage puis revient au même brouillon. Le responsable choisit la discipline, chaque membre son équipement.
- **À vérifier** — Basculer de Moto à Vélo puis revenir. Les préférences des deux modes restent distinctes. Sur une trace déjà calculée, demander confirmation avant de recalculer. Garder la reprise GPS prioritaire.

#### 44.2 · Suivi d’un GPX vélo

Importer un parcours, consulter son relief, le télécharger et le suivre avec une estimation d’arrivée adaptée. En dehors de la trace, conserver le tracé si aucun calcul cyclable n’est disponible. Indiquer quand les accès restent à vérifier.

- **Accès** — Android · Partir rouler → Importer un GPX.
- **Interface** — Montrer la trace sur la carte, le sens de départ, la distance et le profil d’altitude. Sous la carte, préciser « Accès à vérifier » et la source de l’estimation. **Suivre le tracé** ouvre le guidage du tronçon sélectionné.
- **À vérifier** — Charger un fichier à deux tronçons sans horaires. Afficher la rupture, demander le point de départ et permettre une estimation personnalisée. Si les données manquent, afficher « Durée inconnue ».

#### 44.3 · Carnets et garages séparés

Enregistrer l’activité et la monture dès le départ, même hors réseau ou avec un vélo loué. Distinguer progression lente, arrêt et perte GPS dans le bilan. Isoler kilomètres, dépenses et entretien. Préserver l’historique moto et permettre une correction explicite.

- **Accès** — Android · Profil → Mon espace moto → Carnet ou Garage.
- **Interface** — Conserver l’entrée actuelle pour un compte moto. Pour un compte mixte, proposer « Mes deux-roues » à la même place. Dans le carnet, combiner le filtre d’activité et Club / Privés. **Corriger l’activité** montre le transfert de kilomètres avant validation.
- **À vérifier** — Terminer en mode avion sur un vélo loué, sélectionner la moto puis synchroniser. La fiche reste à vélo. La révision moto ne bouge pas. Une ancienne sortie garde sa catégorie et ses photos.

### B · Trouver une route adaptée

#### 44.4 · Calcul cyclable de bout en bout

Tenir compte des accès, pistes, sens autorisés, escaliers, revêtements et pentes connus. Utiliser le même profil pour une boucle, un détour, un plan B et un retour au tracé. Exclure tout repli automatique sur un calcul voiture.

- **Accès** — Android et web · Éditeur de roadbook et aperçu de boucle.
- **Interface** — Afficher le profil actif près du tracé. **Calculer à vélo** montre la progression par portion. Le panneau identifie le premier segment impossible et propose de déplacer un point ou de conserver le brouillon.
- **À vérifier** — Rendre le moteur vélo indisponible sur un détour et sur le plan B. Aucun trajet voiture ne remplace le trajet vélo. Le dernier itinéraire vérifié reste lisible avec sa date.

#### 44.5 · Route, VTC et voie verte

Comparer trois propositions selon le temps, le dénivelé et la part d’aménagements cyclables renseignée. Montrer les coupures de piste et les portions où les données manquent.

- **Accès** — Android et web · Résultats du calcul à vélo.
- **Interface** — Sur une carte commune, sélectionner « Direct », « Voies cyclables » ou « Moins de montées ». La fiche active aligne durée, distance, dénivelé et proportion documentée de pistes. **Retenir ce parcours** reporte le choix dans le brouillon.
- **À vérifier** — Avec deux variantes sur trois, garder leurs vrais noms et expliciter l’option absente. Le choix au clavier recadre la portion utile sans perdre le point inspecté.

#### 44.6 · Gravel et VTT

Choisir la proportion de pistes et la difficulté technique souhaitées. Visualiser les changements de sol, passages à pied, obstacles signalés et échappatoires. Distinguer une difficulté évaluée d’une portion inconnue.

- **Accès** — Android et web · Profil Gravel ou VTT → Terrain.
- **Interface** — Associer au relief une bande de revêtements avec motifs et légende. **Examiner les passages** ouvre une liste ordonnée par kilomètre. Sélectionner « km 12,4 · Portage » centre le segment et montre le contournement disponible.
- **À vérifier** — Une portion inconnue est hachurée et décrite dans la liste. Une piste facile physiquement peut rester technique. Le niveau et l’effort ont chacun leur libellé.

### C · Adapter le guidage au terrain

#### 44.7 · Compteur vélo

Afficher la prochaine bifurcation, la pente, les mètres de montée restants et la prochaine pause. Proposer une vue balade, une vue sportive et des indications vocales ou vibrantes adaptées à l’allure.

- **Accès** — Android · Guidage à vélo → Compteur.
- **Interface** — Réserver le haut à la manœuvre et le centre à la carte. En bas, une seule ligne prioritaire, par exemple « Sommet dans 1,8 km · 135 m à monter ». À l’arrêt, **Configurer le compteur** permet de choisir les données et de tester les vibrations.
- **À vérifier** — Déclencher une bifurcation pendant une montée avec texte agrandi. La consigne reste entière. Si l’altitude devient incertaine, retirer la pente estimée et garder la distance.

#### 44.8 · Vélo poussé et portage

Identifier les portions où l’on marche ou porte le vélo. Permettre de les corriger au bilan et de les signaler pour la prochaine sortie. Garder les commandes complexes verrouillées tant que l’arrêt réel reste incertain.

- **Accès** — Android · Bilan d’une sortie vélo → Temps en mouvement.
- **Interface** — Sous le profil, séparer les portions pédalées, à pied et en pause. **Corriger une portion** ouvre deux bornes ajustables avec champs horaires accessibles, un aperçu sur carte puis le nouveau total.
- **À vérifier** — Corriger une montée lente confondue avec un arrêt puis annuler. Les points GPS d’origine restent intacts. Le temps sans mesure reste identifiable. Cette correction ne déverrouille aucune commande en roulant.

#### 44.9 · Assistance électrique

Estimer une plage d’autonomie selon la batterie déclarée, le relief, la charge et l’assistance choisie. Prévoir une marge de retour et proposer un raccourci ou une recharge signalée.

- **Accès** — Android · Avant le départ → Vélo électrique.
- **Interface** — Remplacer le bloc carburant par une estimation en kilomètres avec sa marge. **Vérifier mon autonomie** ouvre charge, assistance et bagages, puis compare le parcours, le raccourci et une recharge. Afficher la date du relevé.
- **À vérifier** — Avec une batterie inconnue, proposer une saisie et masquer la promesse d’arrivée. Une prise signalée mais non vérifiée reste distincte d’une recharge confirmée.

### D · Préparer la sortie à la façon d’un cycliste

#### 44.10 · Carte de ravitaillement

Remplacer les suggestions de stations-service à vélo par les fontaines, pompes, ateliers, abris, stationnements et prises signalées. Afficher la dernière vérification et une alternative.

- **Accès** — Android et web · Carte du parcours → Ravitaillement.
- **Interface** — À vélo, présenter d’abord le prochain point utile. **Voir les alternatives** ouvre les filtres par besoin, une liste triée dans le sens du trajet et le coût du détour en temps et dénivelé.
- **À vérifier** — Couper le réseau puis filtrer « Eau ». Conserver les lieux téléchargés et leur date. Distinguer « Aucun point enregistré dans cette zone » d’un échec de recherche.

#### 44.11 · Difficulté lisible

Résumer la plus longue montée, les passages techniques, la distance entre deux points d’eau et le temps de roulage prévu. Séparer effort physique et difficulté de pilotage.

- **Accès** — Android et web · Fiche de sortie avant inscription.
- **Interface** — Sous le résumé de l’étape, distinguer « Effort · Soutenu » et « Technique · Facile ». **Comprendre la difficulté** explique les deux mentions par des faits, par exemple la pente la plus longue et la nature du sol.
- **À vérifier** — Sans profil personnel, montrer les mêmes faits. Un champ inconnu garde son libellé. Vérifier la lisibilité avant l’inscription, y compris depuis une invitation sans compte.

#### 44.12 · Club à plusieurs pratiques

Autoriser plusieurs sections dans la même association avec calendrier filtrable, responsables, vocabulaire et matériel conseillé propres à chacune. Le membre choisit les sections dont il reçoit les annonces.

- **Accès** — Web · Gestion du club. Android · Sorties → Club et Mes alertes.
- **Interface** — Le bureau utilise **Créer une section** pour associer activités et responsables. Côté membre, un filtre au-dessus de la liste permet de changer de section. Les préférences de notification restent séparées du filtre.
- **À vérifier** — Dans une association monoactivité, masquer ce sélecteur. Changer de club et vérifier que les sections de l’autre association disparaissent. Un filtre sans résultat propose de réafficher toutes les sections.

**Essai décisif.** Faire essayer le premier lot aux quatre publics détaillés en fin de document avec leurs propres GPX. Rejouer une montée à 4 km/h, une vraie pause, une perte GPS et une synchronisation après changement de véhicule. Vérifier le temps en mouvement et l’absence de kilomètres vélo sur la moto. Avant d’ouvrir le calcul automatique, vérifier des parcours témoins avec voie verte, accès interdit, escalier, portion non renseignée et détour.

[Retour au sommaire](#sommaire)

## 45 · Le groupe au guidon

[A. Réussir le prochain départ](#a--réussir-le-prochain-départ) · [B. Faire converger plusieurs groupes](#b--faire-converger-plusieurs-groupes) · [C. Réagir aux imprévus](#c--réagir-aux-imprévus) · [D. Se retrouver malgré les différences de rythme](#d--se-retrouver-malgré-les-différences-de-rythme)

*Douze motos partent de Grenoble et huit de Chambéry. Le col ferme. Les deux ouvreurs changent d’approche et gardent le même déjeuner à midi.*

### Mise en œuvre de la deuxième mise à jour

**Parcours d’essai.** Créer les étapes du club, puis préparer deux départs moto de même allure et un départ gravel. Leur donner un déjeuner en commun. Sur Android, ouvrir **Itinéraire → Départs** ou **Groupe → Regroupements**. Sur le web, ouvrir **Participants → Groupe** et utiliser **Départs** pour le programme ou **Regroupements** en cours de sortie. Les [fiches Android](../packages/app/lib/event/group/coordination_view.dart) et le [tableau web](../packages/frontend/src/events/coordination/Regroupement.tsx) s’appuient sur les mêmes décisions du groupe.

| Étape de l’essai | Résultat attendu |
|---|---|
| Préparer des départs parallèles | Chaque départ conserve un identifiant même si sa lettre, sa ville ou son ordre d’affichage change. Une étape peut être désignée comme suite commune. Les choix de boucle restent soumis à leur état d’ouverture. |
| Préparer un déjeuner | Les heures déclarées et les pointages reçus sont distingués. Le calcul du détour compare les extrémités des parcours aux deux lieux candidats, sans chercher la dernière position d’une personne. Un trajet vélo exige un calcul cyclable. |
| Donner le départ | L’avis du serre-file et la décision de l’ouvreur sont deux gestes distincts. Toute modification d’effectif ou de tracé qui invalide une vérification impose de la reprendre. Le serveur refuse une décision sur une version dépassée. |
| Pointer sans réseau | Vérifier **Sur ce téléphone** puis le nombre de présences reçues sur un second appareil. Au retour du réseau, relire la fiche et choisir **Envoyer le pointage**. La synchronisation nécessite une action du membre. |
| Transférer un équipage | Demander les accords et contrôler les comptes des deux groupes. Un changement de départ conserve les destinataires initiaux d’un signalement existant. Un détachement reste à pointer même après résolution de l’incident. |
| Faire une relève | Vérifier qui tient le rôle avant et après acceptation, puis à l’échéance. Le rôle porte sur le départ concerné. Les droits d’administration du club restent inchangés. |
| Recevoir un plan B | Dans **Trajet → Groupe → Regroupement et plan B**, vérifier les écarts et confirmer la version. La copie locale, la confirmation et le démarrage du guidage ont chacun leur état. Republier pendant le téléchargement et contrôler que le trajet actif est conservé. |
| Lire le briefing | Comparer le texte et l’audio après une pause. Débrancher le casque pendant la lecture. Tester la reprise du guidage et une manœuvre prioritaire. Les essais sur un guidon réel complètent les simulations AndroidX. |
| Accueillir les participants | Le bénévole désigné uniquement pour le repas et sans départ reçoit les effectifs et les retards regroupés par pratique. Vérifier que les messages, incidents et positions des équipages restent inaccessibles avec ce rôle. |

**Repères de maintenance.** Les commandes de [coordination](../packages/backend/src/main/kotlin/hollybike/api/services/group/CoordinationEngine.kt) utilisent la version lue sur le serveur. La [migration Liquibase](../packages/backend/src/main/resources/liquibase-changelog.sql) ajoute le programme, les dates de publication et de pointage et les destinataires des incidents. Les anciennes sorties sans départ conservent leur répartition par allure. Les procédures illustrées sont dans le [guide Android](../packages/frontend/src/guide/dayTopics.ts), le [guide du bureau](../packages/frontend/src/guide/coordinationTopics.ts) et la [fiche Android Auto](android-auto.md).

### Écran de référence · Départ du prochain groupe

| Position | Affichage du serre-file à l’arrêt | Lecture pour le membre |
|---|---|---|
| En-tête | « Grenoble A · Tranquille · 11 h 20 » | Nom du groupe et prochaine jonction. |
| Synthèse | « 11 personnes sur 13 · 10 motos sur 12 » | « Ma présence · Reçue » ou « Sur ce téléphone ». |
| À traiter | « 1 demande d’aide · 2 réponses attendues » | Seulement les consignes et demandes auxquelles il a accès. |
| Décision | « Voir les réponses manquantes » puis « Mon groupe est prêt » | « Confirmer la version 4 » puis « Guider sur le plan B ». |

**Continuité.** Prolonger le [tableau Android](../packages/app/lib/event/group/board_page.dart) et les [outils du groupe web](../packages/frontend/src/events/EventBoard.tsx). Les outils en cours de route apparaissent uniquement dans les phases prévues. Le rôle d’ouvreur ne donne aucun droit de gestion du club. Sur [Android Auto](../packages/app/android/app/src/main/kotlin/com/hollybike/hollybike/auto/AutoRideTools.kt), garder une liste courte adaptée aux limites de l’hôte. Vérifier la priorité de la manœuvre et le retour automatique au guidage lorsque le véhicule repart.

### A · Réussir le prochain départ

#### 45.1 · Fiche de regroupement

Réunir dernière consigne, heure de départ, fin prévue après prolongation, trajet retenu, présences reçues, personnes attendues et demandes d’aide ouvertes. Chaque rôle voit ce qui le concerne.

- **Accès** — Android et web · Participants → Groupe → Regroupements.
- **Interface** — En tête, afficher « Col du Granier · Départ 11 h 20 ». Sous l’horaire, deux compteurs séparent personnes et motos ou vélos. **Voir les réponses manquantes** filtre la liste. Une aide en cours reste visible au-dessus du filtre.
- **À vérifier** — Couper le réseau après un pointage. La ligne « Sur ce téléphone » ne gonfle pas le total reçu. Une fin de sortie décalée garde une ligne « Mon partage GPS » avec sa propre échéance.

#### 45.2 · Changement au guidon

À l’arrêt, afficher sur Android Auto la différence entre les deux parcours, confirmer la bonne version et lancer le guidage. Le téléphone reprend le même choix après déconnexion.

- **Accès** — Moto · Android Auto → Trajet → Groupe. Android · Plan B collectif.
- **Interface** — À l’arrêt, afficher « Version 4 · +12 min · Pont du Lac ». **Confirmer la version 4** change le statut. Proposer ensuite « Guider sur le plan B ». La copie téléchargée garde son indicateur propre.
- **À vérifier** — Si la version 5 paraît avant le dernier geste, afficher la nouvelle différence et attendre un choix. Aucune validation implicite. Après déconnexion de l’écran, retrouver le guidage réellement lancé sur le téléphone.

#### 45.3 · Feu vert du serre-file

Le serre-file signale « Mon groupe est prêt » ou ce qui bloque. Un changement de parcours ou d’effectif rouvre la vérification. L’ouvreur décide du départ.

- **Accès** — Android et web · Regroupements → Mon groupe. Serre-file et ouvreur.
- **Interface** — Le serre-file choisit **Mon groupe est prêt** ou indique ce qui manque. L’ouvreur voit les groupes prêts et les motifs en attente avec l’heure de confirmation. Les membres voient uniquement la consigne de leur groupe.
- **À vérifier** — Changer la composition après confirmation. Afficher « À revérifier · 1 arrivée » uniquement pour le groupe touché. Un retard de réseau reste distingué d’un refus.

### B · Faire converger plusieurs groupes

#### 45.4 · Départs multiples

Dessiner plusieurs routes d’approche avec des heures distinctes, un lieu commun et une étape partagée après la jonction. Deux groupes de même allure peuvent partir de villes différentes.

- **Accès** — Android et web · Organisateur → Itinéraire → Départs.
- **Interface** — Au-dessus de la liste des étapes, **Ajouter un départ** crée une branche avec ville, horaire, responsable et première jonction. La carte et la frise portent les mêmes lettres A et B. La partie commune apparaît une seule fois.
- **À vérifier** — Créer deux groupes « Tranquille » avec des villes différentes. Les listes, les alertes et les rôles restent attachés au bon départ lorsque les groupes sont renommés ou réordonnés.

#### 45.5 · Rendez-vous ajustable

Estimer une plage d’arrivée par groupe depuis le dernier pointage ou une heure déclarée. Si les plages divergent, proposer deux lieux de rencontre accessibles aux deux groupes.

- **Accès** — Android et web · Organisateur → Regroupements → Rendez-vous.
- **Interface** — Une frise montre les fenêtres d’arrivée et leur dernière source. **Comparer les lieux** aligne deux rendez-vous, durées et détours pour chaque groupe. Demander une confirmation avant d’envoyer la nouvelle consigne.
- **À vérifier** — Si un groupe ne partage aucune position, proposer une heure déclarée. Sans horaire, garder « Arrivée inconnue ». Un lieu inaccessible à une pratique reste visible avec le motif de son exclusion.

#### 45.6 · Changement de groupe

À la pause, transférer un cycliste ou un binôme moto après accord. Mettre à jour les deux appels et les futures consignes. Conserver les destinataires initiaux des positions transmises pour un incident.

- **Accès** — Android et web · Participants → Répartir → Équipage.
- **Interface** — Depuis la ligne d’un membre, présenter départ et destination côte à côte, le passager lié et les prochains arrêts. **Demander le transfert** affiche les accords encore attendus. Après validation, actualiser les deux listes ensemble.
- **À vérifier** — Deux responsables déplacent le même équipage. La seconde demande affiche le groupe actuel et invite à revoir le choix. Vérifier les effectifs et l’accès aux signalements antérieurs.

### C · Réagir aux imprévus

#### 45.7 · Détachement temporaire

Créer un petit groupe pour la station ou une panne, désigner qui accompagne, fixer le point de retour et réunir les effectifs à l’arrivée.

- **Accès** — Android et web · Groupe → Assistance ou Regroupements.
- **Interface** — **Créer un détachement** propose un motif, un accompagnant et un point de retour. La fiche de regroupement indique « 2 personnes rejoignent à la station ». Seuls les intervenants autorisés voient le détail de l’assistance.
- **À vérifier** — Fermer l’incident avant le retour du binôme. Son retour reste à pointer. Aucun membre n’est compté à deux endroits ni déclaré revenu par la seule résolution de l’incident.

#### 45.8 · Relève de l’ouvreur

Transmettre au remplaçant le tronçon à guider, les confirmations manquantes et les tâches ouvertes après acceptation explicite. Les droits temporaires expirent à la fin de la relève.

- **Accès** — Android et web · Participants → Rôle → Ouvreur.
- **Interface** — **Proposer la relève** récapitule le remplaçant, le tronçon, les confirmations manquantes et l’heure de fin. Le remplaçant reçoit « Accepter la relève » dans les messages de la sortie. Afficher le titulaire actuel jusqu’à acceptation.
- **À vérifier** — Simuler un refus et une proposition expirée. Conserver un seul titulaire. À la fin de la relève, le remplaçant perd les commandes temporaires sans perdre sa fiche membre.

#### 45.9 · Briefing dans le casque

À l’arrêt, écouter un résumé des seules modifications depuis la dernière pause. Pendant le guidage, donner la priorité aux manœuvres et garder les décisions collectives pour l’arrêt suivant.

- **Accès** — Android · Guidage → Groupe. Moto · Trajet → Groupe sur écran compatible.
- **Interface** — À l’arrêt, **Écouter les changements** lit le nouveau lieu, l’horaire et la version retenue. Montrer le même résumé sous forme de texte avec l’heure de mise à jour. Permettre l’arrêt de la lecture.
- **À vérifier** — Débrancher le casque. Suspendre la lecture privée et proposer de la reprendre à l’arrêt. À l’approche d’une manœuvre, la consigne de navigation passe en premier.

### D · Se retrouver malgré les différences de rythme

#### 45.10 · Montée à son rythme

Fixer un regroupement au sommet ou après une difficulté. Donner une plage d’attente d’après les passages déclarés, avec possibilité de signaler une pause ou un retour sans partage GPS permanent.

- **Accès** — Android · Groupe vélo → Prochain regroupement.
- **Interface** — Afficher le sommet, les mètres de montée restants et une plage de passage. Au point convenu, **Je suis arrivé** met à jour le nombre de présents. Une personne peut aussi signaler qu’elle rentre de son côté.
- **À vérifier** — Tester un cycliste sans partage et un second sans réseau. Les statuts « Pas de réponse » et « Sur ce téléphone » restent distincts. Aucune position n’est déduite d’un silence.

#### 45.11 · Boucles courtes et longues

Préparer des embranchements et des jonctions pour les groupes de niveaux différents. Chacun choisit sa branche à l’arrêt et sait à quelle pause on l’attend.

- **Accès** — Android et web · Programme → Embranchement.
- **Interface** — Deux fiches sélectionnables décrivent kilomètres, montée, effort et heure de jonction. **Choisir la boucle courte** ou l’équivalent pour la longue modifie la prochaine pause attendue après confirmation. Sur mobile, garder la carte au même zoom.
- **À vérifier** — Si une branche ferme pendant le choix, conserver le trajet actuel. Montrer le motif et permettre de revoir la solution disponible à l’arrêt avant d’en changer.

#### 45.12 · Journée commune moto et vélo

Prévoir des tracés et des départs indépendants avec un repas partagé. Transmettre à la personne chargée du repas les effectifs et les retards de chaque section. Chaque groupe conserve son propre guidage et ses droits d’accès.

- **Accès** — Android et web · Vue d’ensemble de la journée → Rendez-vous commun.
- **Interface** — Une frise par activité rejoint le même bloc « Déjeuner ». **Voir mon départ** ramène chaque inscrit à son parcours. La personne chargée du repas voit les effectifs et fenêtres d’arrivée agrégés par section.
- **À vérifier** — Ouvrir la fiche comme cycliste, motard puis bénévole. Le bénévole peut compter les repas sans lire les positions, les consignes privées ou l’état des batteries.

**Essai décisif.** Sur 20 motos et 23 personnes, faire changer de groupe un binôme, publier deux variantes et couper le réseau d’un téléphone. Retrouver 20 motos et 23 personnes au total avec les confirmations de la dernière version clairement identifiées. Comparer temps de regroupement et appels avec une pause habituelle. Vérifier les commandes sur un écran Android Auto physique.

Au déjeuner, ajouter un vélo classique et un vélo électrique chargé venant d’une même boucle. Ils reçoivent les mêmes consignes vélo, gardent leurs propres carnets et estimations et ne reçoivent aucun détour moto.

[Retour au sommaire](#sommaire)

## 46 · Le club sans installation

[A. De l’invitation à une place confirmée](#a--de-linvitation-à-une-place-confirmée) · [B. Choisir la bonne balade](#b--choisir-la-bonne-balade) · [C. Donner envie de revenir](#c--donner-envie-de-revenir) · [D. Organiser la saison et les rencontres](#d--organiser-la-saison-et-les-rencontres)

*Camille reçoit un lien sur iPhone, vote pour dimanche et trouve une selle. Elle confirme sa présence depuis le navigateur. Le lendemain, l’horaire change dans son agenda.*

### Mise en œuvre de la troisième mise à jour

Le [portail web](../packages/frontend/src/portal/) ouvre les balades aux participants depuis un téléphone ou un ordinateur. Les écrans Android correspondants sont réunis dans [la rubrique membre](../packages/app/lib/event/member/). Les responsables retrouvent les demandes et les quotas dans les participants de la sortie. Le [guide illustré du portail](../packages/frontend/src/guide/portalTopics.ts) et [celui des membres](../packages/frontend/src/guide/memberClubTopics.ts) décrivent les actions avec des comptes fictifs.

| Parcours | Comportement livré et limites |
|---|---|
| 46.1 et 46.2 · Entrer et participer | L’invitation permet de rejoindre le club ou de se connecter et de reprendre la destination dans le navigateur. Le membre retrouve les sorties dans `/balades`, puis l’inscription, la file, l’offre de place et les messages dans la fiche. Le serveur arbitre les conflits de places. Une invitation expirée ou adressée à un autre club ne donne pas accès à la sortie. |
| 46.3 · Venir en invité | Le responsable ouvre, renouvelle ou ferme le lien de découverte. Le visiteur garde son lien personnel après la demande. L’accord consomme une place et donne accès au programme jusqu’à la fin. Un retrait ou une révocation libère la place. Le visiteur n’accède ni aux positions, ni à l’annuaire, ni à l’album. Les ouvertures mesurent les consultations du lien, une personne peut en faire plusieurs. |
| 46.4 et 46.5 · Retrouver la sortie choisie | La préférence d’alerte du vote se retire indépendamment de la réponse. La publication du choix retenu déclenche un rappel dans les notifications, l’inscription reste volontaire. La sélection se prévisualise avant enregistrement. Elle croise pratiques, jours, heures de Paris, durée, effort, difficulté, dénivelé et distance entre points d’eau. Les données manquantes sont distinguées des critères vérifiés. |
| 46.6 et 46.8 · Trouver un binôme | À moto, le pilote inscrit propose une selle. Les demandes rapprochent commune et horaires compatibles à une heure près. Le passager confirme après accord du pilote. Pour une première sortie, un bénévole disponible peut se proposer, fixer le rendez-vous et échanger avec le nouveau membre. Chacun peut se retirer et le nouveau peut demander un autre accueil. |
| 46.7 · Suivre son calendrier | Le membre prévisualise les sorties, crée un abonnement privé et copie le lien lors de sa création. L’identifiant stable de chaque rendez-vous permet de mettre à jour l’événement. La fréquence de rafraîchissement dépend de l’agenda externe. La révocation coupe les lectures futures, les copies déjà importées restent à supprimer dans l’agenda. |
| 46.9 · Revenir après un essai | Après la sortie, le lien personnel reste utilisable pendant 30 jours pour le retour et la demande d’adhésion. Une présence pointée et l’accord du bureau permettent de créer ou de rattacher un compte du même club avec la même adresse. Le pass cesse ensuite de fonctionner. |
| 46.10 · Suivre la saison | Le bureau choisit la saison, affecte les sections et renseigne les échéances. La liste de renouvellement couvre les adhésions absentes, échues ou à échéance dans les 30 jours. Les relances respectent le choix du membre. L’export du bureau reprend la sélection. |
| 46.11 · Rouler entre clubs | Le club hôte définit un quota et un référent pour toute la sortie ou une étape. Les membres invités ne voient que les contingents de leur club. Une inscription par personne et par sortie est admise. Un quota occupé ne peut pas être supprimé. |
| 46.12 · Organiser un rallye | Le responsable ordonne les postes et choisit les bénévoles et leurs créneaux. L’équipe découvre les indices dans l’ordre et saisit ou scanne le code. Hors réseau, la saisie attend une confirmation du serveur. L’entraide peut être remerciée une fois par poste et par équipe. Aucun classement de vitesse. |

**Recette.** Les tests de l’API couvrent les quotas, la confidentialité du pass, le rattachement, les rappels, l’agenda, les binômes et les postes. Les parcours du portail ont été essayés dans Chrome sur des données fictives. Les captures Android proviennent des widgets de l’application. La lecture par caméra et la synchronisation avec les différents agendas des membres restent à essayer sur appareils.

### Écran de référence · L’invitation ouverte sur téléphone

| Moment | Information qui vient en premier | Action proposée |
|---|---|---|
| Avant identification | Club, sortie accessible et nature de la demande | « Rejoindre le club » pour une adhésion ou « Demander une place » pour une invitation ponctuelle. |
| Après identification | Date, activité, accès autorisé au programme et place disponible | « M’inscrire » ou « Rejoindre la liste d’attente ». |
| Place proposée | Heure limite, place et éventuel binôme | « Confirmer ma place » puis lien discret « Décliner ». |
| Participation confirmée | Prochain rendez-vous, changements depuis la dernière visite et matériel utile | « Ouvrir la sortie ». Le statut reste visible après actualisation. |

**Continuité.** Prolonger la [page d’invitation](../packages/frontend/src/page/Invite.tsx), l’[agenda](../packages/frontend/src/club/ClubAgenda.tsx) et les [actions d’inscription](../packages/frontend/src/events/EventWaitlist.tsx). Le portail web couvre ici la participation. Le guidage moto projeté et l’enregistrement Android restent des fonctions de l’application. Une invitation ponctuelle ne présente ni navigation du bureau ni répertoire des membres.

### A · De l’invitation à une place confirmée

#### 46.1 · Invitation web complète

Prévisualiser le club, rejoindre l’association ou se connecter, puis revenir à la sortie d’origine. Prévoir un parcours de récupération si le lien a expiré.

- **Accès** — Web public · Lien ou code QR → Invitation.
- **Interface** — En haut, identité du club et nature de l’accès. Afficher l’aperçu autorisé puis **Rejoindre le club** et le lien secondaire « J’ai déjà un compte ». Après connexion, ouvrir la sortie demandée sur le même serveur.
- **À vérifier** — Ouvrir un lien expiré depuis une session d’un autre club. Nommer le problème sans dévoiler l’événement. Proposer le changement de compte ou une demande de nouveau lien sans évincer la session active.

#### 46.2 · Espace membre mobile

Depuis le navigateur, consulter les prochaines sorties, s’inscrire, suivre la file d’attente, accepter une place libérée et lire les consignes ciblées.

- **Accès** — Web membre · Ma prochaine balade → Ouvrir la sortie.
- **Interface** — Date, lieu autorisé et résumé précèdent un seul bouton selon la place réelle. Passer de **M’inscrire** à « Rejoindre la liste d’attente » ou « Confirmer ma place ». Après inscription, présenter le dernier message ciblé.
- **À vérifier** — Simuler la dernière place prise dans un autre onglet. Mettre à jour la fiche et proposer la file, sans inscription automatique. Sur téléphone, préserver l’échéance quand le texte du bouton revient à la ligne.

#### 46.3 · Pass découverte

Un invité demande une place pour une sortie précise. Le responsable valide un accès temporaire, révocable et compté dans les quotas, sans annuaire, album ni positions du groupe.

- **Accès** — Web · Aperçu invité. Android et web · Responsable → Participants → Demandes.
- **Interface** — **Demander une place** détaille les informations communiquées, l’échéance et les règles de la sortie. Côté responsable, approuver ou refuser depuis la ligne de demande avec les quotas restants. Côté invité, afficher un pass daté après acceptation.
- **À vérifier** — Révoquer un pass déjà ouvert. Effacer les informations protégées au prochain contrôle, refuser les accès directs et libérer la place une seule fois. L’invité n’obtient aucun accès général au club.

### B · Choisir la bonne balade

#### 46.4 · Du vote à l’inscription

Proposer une alerte si le choix du membre est publié. Conserver cette demande séparément des [réponses au sondage](../packages/backend/src/main/kotlin/hollybike/api/services/polls/PollStore.kt). L’inscription reste volontaire.

- **Accès** — Android et web · Sondages → Mon vote.
- **Interface** — Sous les choix du sondage, proposer « Préviens-moi si ce choix est retenu ». **Enregistrer mon vote** confirme aussi la préférence. Le rappel ouvre la fiche publiée au niveau de l’inscription.
- **À vérifier** — Fermer le sondage, modifier la date puis publier. Le rappel nomme la date finale. Une personne désabonnée ne reçoit rien. Ni son budget ni sa réponse individuelle n’apparaissent sur la fiche publique.

#### 46.5 · Sélection personnalisée

Croiser les critères de la fiche 44.11 avec les pratiques, plages horaires et préférences privées du membre. Proposer une alerte quand une balade compatible ouvre des places et expliquer les critères incertains.

- **Accès** — Android et web · Club → Filtres de sorties.
- **Interface** — Des filtres simples exposent pratique, disponibilité et durée. Dans la liste, expliquer « 2 critères sur 3 · Sol inconnu ». **Créer une alerte** récapitule la recherche et sa fréquence avant activation.
- **À vérifier** — Si rien ne correspond, montrer le critère à retirer et permettre d’élargir un seul filtre. Sur un autre profil, les critères privés restent inaccessibles. Le désabonnement se fait depuis l’alerte.

#### 46.6 · Bourse aux selles

Rapprocher demandes et offres par secteur de départ, trajet retour et horaires. Proposer un échange privé, puis confirmer le binôme à deux avant d’actualiser les places.

- **Accès** — Android et web · Sortie moto → Groupe → Places.
- **Interface** — Conserver « Proposer une selle ». En face, **Chercher une selle** recueille un secteur et les horaires aller et retour. Afficher la progression « Demande envoyée », « Accord du pilote », « Binôme confirmé ».
- **À vérifier** — Un désistement entre les deux accords actualise les places disponibles. La liste montre un secteur approximatif, sans adresse précise. Pour une sortie vélo, cette entrée disparaît.

### C · Donner envie de revenir

#### 46.7 · Agenda personnel synchronisé

Fournir un abonnement privé révocable avec reports et annulations. Garder les alertes directes pour les modifications urgentes.

- **Accès** — Android et web · Agenda → Mes inscriptions.
- **Interface** — **Synchroniser mon agenda** ouvre un aperçu de trois rendez-vous, le nom du calendrier et les données incluses. Distinguer « S’abonner » de l’ajout ponctuel. Réunir les abonnements actifs et leur révocation dans les préférences.
- **À vérifier** — Reporter puis annuler une sortie. Conserver un seul événement par inscription et expliquer le délai de mise à jour de l’agenda externe. Après révocation, l’ancien lien n’obtient plus de données.

#### 46.8 · Première sortie accompagnée

Un bénévole se propose comme référent, partage un point de rencontre et accueille le nouveau au départ. Le membre peut changer de référent ou poursuivre seul.

- **Accès** — Android et web · Première sortie confirmée → Avant le départ.
- **Interface** — Proposer **Demander un accueil** sur la carte de départ. Après acceptation, montrer prénom, lieu et heure convenus, puis l’action de contact limitée au binôme. Le bénévole peut se retirer et proposer un relais.
- **À vérifier** — En l’absence de bénévole, l’inscription et les informations de départ restent disponibles. La demande peut être retirée. Les messages du binôme n’apparaissent pas dans les annonces du groupe.

#### 46.9 · De l’essai à l’adhésion

Après la sortie, proposer un retour privé, une autre date adaptée et une demande d’adhésion. Si le club l’accepte, rattacher la participation au même profil sans prendre une seconde place.

- **Accès** — Web invité · Fin de la sortie → Mon retour.
- **Interface** — Une courte question privée précède deux suites possibles. **Demander à adhérer** récapitule les données conservées. « Voir une autre date » ouvre les seules sorties accessibles aux invités. Le contact ultérieur reste facultatif.
- **À vérifier** — Approuver la demande depuis le bureau alors que l’invité possède déjà un profil. Afficher la procédure de rattachement vérifiée. Le premier passage reste unique et les anciennes permissions invité ne persistent pas.

### D · Organiser la saison et les rencontres

#### 46.10 · Adhésions saisonnières

Gérer sections, renouvellements, échéances, relances et export pour le bureau. Une cotisation arrivée à échéance laisse l’accès au compte et au carnet personnel.

- **Accès** — Web · Bureau → Membres → Saison. Android et web · Profil → Mon adhésion.
- **Interface** — En tête, choisir la saison et lire les nombres à renouveler. **Préparer les relances** montre les destinataires autorisés, les exclusions et le message avant confirmation. Chaque adhérent voit seulement ses sections et son échéance.
- **À vérifier** — Changer de saison avec une sélection en cours. Vider la sélection et recalculer les totaux. Une adhésion échue ne supprime ni l’historique ni l’accès au compte personnel.

#### 46.11 · Rencontre interclubs

Inviter une autre association, répartir les places par parcours et désigner des référents. Ne mettre en commun que le programme et les informations nécessaires aux participants autorisés.

- **Accès** — Web · Organisateur → Édition de la sortie → Clubs invités.
- **Interface** — **Inviter un club** ouvre le choix des parcours, du référent et des places. Un tableau résume « Attribuées / Confirmées / Restantes » par club, avec une fiche par association sur petit écran.
- **À vérifier** — Réduire un quota sous le nombre d’inscrits. Expliquer le conflit sans exclure personne. Les deux clubs voient les totaux nécessaires sans pouvoir consulter leurs annuaires respectifs.

#### 46.12 · Rallye découverte

Créer des étapes à énigmes, des points de passage par QR et des permanences de bénévoles. Une équipe peut arriver à vélo ou à moto par son tracé. Récompenser les découvertes et l’entraide, sans classement de vitesse.

- **Accès** — Android et web · Programme → Rallye. Web · Poste bénévole.
- **Interface** — Une frise révèle le prochain indice et les étapes validées. À l’arrêt, **Valider le passage** ouvre le lecteur de code QR ou la saisie manuelle. Le bénévole ne voit que son poste et les équipes attendues.
- **À vérifier** — Refuser la caméra et valider à la main. Scanner deux fois le même code. Conserver une seule validation. Hors réseau, distinguer la saisie locale d’une validation reçue par le poste.

**Essai décisif.** Faire accepter la dernière place simultanément sur Android et dans le navigateur. Une seule inscription doit aboutir. Révoquer un pass et vérifier les accès côté serveur. Mesurer la part des invitations ouvertes qui mènent à une première présence, puis à une deuxième sortie. Vérifier qu’aucun des deux clubs invités ne peut parcourir l’annuaire de l’autre.

[Retour au sommaire](#sommaire)

## 47 · Les cols hors réseau

[A. Retrouver sa route en mode avion](#a--retrouver-sa-route-en-mode-avion) · [B. Pouvoir changer de plan sur place](#b--pouvoir-changer-de-plan-sur-place) · [C. Conserver toute la journée](#c--conserver-toute-la-journée) · [D. S’orienter sur les sentiers](#d--sorienter-sur-les-sentiers)

*À la sortie d’un tunnel, le pilote manque une bifurcation. Sans réseau, il rejoint la prochaine pause par une route calculée sur son téléphone. Au retour, il retrouve une seule balade dans son carnet.*

### Mise en œuvre de la quatrième mise à jour

La préparation s’effectue dans **Explorer** puis **Sorties hors connexion**, sur une copie de la sortie. Les commandes de guidage prolongent le menu **Trajet**. La carte, les routes de calcul et les journaux GPS se gèrent séparément. Le [guide de préparation](../packages/frontend/src/guide/rescueTopics.ts), les [fiches pratiques](../packages/frontend/src/guide/colsTopics.ts) et le [guide du journal](../packages/frontend/src/guide/journalTopics.ts) illustrent ces parcours avec des données fictives.

| Parcours | Comportement livré et limites |
|---|---|
| 47.1 · Emporter les routes | Choisir 500 m, 1,5 km ou 3 km de chaque côté des étapes et des variantes publiées enregistrées. Les cellules de la grille peuvent déborder de cette bande. L’écran donne une estimation de taille et l’espace disponible quand Android le fournit. L’application assemble, relit puis remplace la zone. Une annulation, une panne d’espace ou une réponse invalide laisse l’ancienne zone utilisable. Au-delà de 160 cellules, réduire la largeur ou télécharger une journée. |
| 47.2 · Rejoindre le parcours | Le [moteur du téléphone](../packages/app/lib/offline/rescue/road_graph.dart) filtre les voies selon la moto, la route, la balade, le VTC, le gravel ou le VTT. Il tient compte des sens, accès, surfaces et interdictions connus. Les restrictions conditionnelles non interprétées écartent la voie. À l’arrêt, comparer un retour immédiat et une reprise plus loin avec les pauses manquées. Le recalcul local automatique est une option distincte du retour en ligne. Il utilise la même copie quand le service Android reprend le guidage en arrière-plan. L’absence de liaison laisse le tracé de départ consultable. |
| 47.3 · Contrôler une copie | **Tester la couverture** vérifie séparément le tracé, les tuiles de carte et les données de calcul. Des écarts simulés donnent un nombre d’essais réussis. **Voir les zones** situe les lacunes. Une zone de plus de 30 jours est signalée. Un contrôle réussi ne garantit ni l’état réel du passage ni une solution pour tous les écarts. |
| 47.4 · Faire une pause | Rechercher une station selon le carburant à moto ou un point d’eau, une pompe ou une recharge selon la pratique. Les propositions comparent les données disponibles, le temps ajouté et les étapes évitées. Une liaison complète nécessite un aller et un retour calculables. Les renseignements téléchargés peuvent avoir changé. |
| 47.5 · Écarter un passage | À l’arrêt, examiner le tronçon entre intersections, puis valider le détour. L’exclusion locale se conserve pendant le guidage et peut être retirée. Le moteur distant ne reçoit pas de demande de contournement qui ignorerait l’exclusion. Le groupe ne reçoit aucune fermeture déclarée par cette action. |
| 47.6 · Vérifier un rendez-vous | Depuis **Plan B collectif** ou **Plans B téléchargés**, afficher un code valable dix minutes ou lire celui d’un autre participant. Le destinataire compare serveur, sortie, étape, version publiée et lieu avec sa copie. La référence est aussi lisible à l’écran. La lecture vérifie la cohérence des copies, sans certifier une mise à jour du serveur et sans modifier la publication, la position ou les confirmations du groupe. |
| 47.7 · Conserver le trajet | Le [journal Android](../packages/app/lib/offline/recording.dart) garde jusqu’à 86 400 points par trajet. Les nouveaux fichiers locaux sont découpés tous les 8 000 relevés et les anciens journaux restent lisibles. Seul le compte concerné retrouve le trajet interrompu. Les coupures sont visibles sur la carte et la chronologie. Un morceau manquant ne doit pas engendrer un raccord fictif. |
| 47.8 · Reprendre un transfert | Le téléphone interroge le serveur puis transmet les parties absentes. Le [service de réception](../packages/backend/src/main/kotlin/hollybike/api/services/RecordingParts.kt) vérifie l’appartenance au compte, la destination et le contenu avant de terminer le trajet. Un accusé de réception perdu se récupère sans créer une seconde balade. Les anciens points restent séparés du direct. Un conflit d’étape laisse la copie et l’export GPX disponibles. |
| 47.9 · Estimer l’autonomie | Téléphone débranché, lancer l’essai à l’arrêt pendant au moins cinq minutes. Le téléphone contrôle la voix, les mesures GPS écran éteint et la décharge observée. Sans données suffisantes, aucune autonomie n’est affichée. La fourchette datée dépend des conditions de mesure. Seul le résumé de l’essai est conservé. La batterie du vélo reste indépendante. |
| 47.10 · Lire le terrain | **Choisir les couches** mémorise relief, courbes, repères et intersections pour chaque pratique. Les courbes dérivent des tuiles de relief enregistrées. Elles apparaissent au zoom 10 par pas de 100 m, puis au zoom 13 par pas de 50 m. Les intersections nécessitent une zone de calcul et le zoom 12. Le mode économe du guidage masque temporairement le relief et les courbes sans perdre la sélection. Les données manquantes ne sont pas interpolées à travers les vides. |
| 47.11 · Revenir sur ses pas | À vélo, **Examiner le retour** recherche le dernier embranchement connu à partir de la trace enregistrée. Une coupure, une portion à pied ou un sens interdit peuvent empêcher la proposition. Le membre examine les éléments disponibles avant de choisir de se faire guider. |
| 47.12 · Garder une fiche locale | Saisir, modifier et retirer des lieux avec coordonnées décimales et notes d’accès. Les repères sont liés à la copie du compte pour cette sortie. La dernière mesure GPS précise son heure et sa précision, elle est signalée comme ancienne ou indisponible si nécessaire. **Copier mes coordonnées** est une action manuelle sans appel, message ou partage automatique. |

**Android Auto.** Dans un guidage moto compatible, à l’arrêt, **Trajet** puis **Hors connexion** propose les retours et les pauses essence calculés sur le téléphone. Une sélection reste valable une minute. La reprise du mouvement ferme le choix et un changement de tracé ou d’exclusion invalide la proposition. Le [guide Android Auto](android-auto.md) décrit les commandes.

**Prérequis de service.** Configurer [l’interpréteur Overpass](developpement.md#routes-à-emporter-pour-le-guidage-hors-connexion) avant de télécharger des routes. La configuration n’active aucun fournisseur public par défaut. Une indisponibilité n’efface ni les copies validées ni le journal. Prévoir la migration Liquibase de reprise des transferts avec la version de l’API correspondante.

**Essais et limites.** Sur un extrait de la D219 dans l’Oisans, le test Flutter sur Linux a mesuré 10 367 octets pour le bloc compressé, 12 à 13 ms de préparation et 2 ms pour une liaison de 5 995 m sur 360 segments. Ce résultat porte sur un extrait, hors téléchargement et affichage. Les essais de journal ont utilisé 40 000 points avec redémarrage simulé et répétition de la confirmation, sur compte personnel et sortie de club. Restent à mesurer sur téléphone modeste les temps sur un massif complet, la mémoire et l’autonomie, puis à vérifier en conditions réelles la carte, le verrouillage de l’écran, la caméra et la projection Android Auto.

### Écran de référence · Vérification hors connexion

| Ligne de la fiche du col | Exemple d’état simultané | Action utile |
|---|---|---|
| Tracé et consignes | « Version 4 · Enregistrée hier à 18 h 10 » | « Ouvrir le tracé ». |
| Fond de carte | « Copie partielle · 2 zones manquantes » | « Voir les zones » puis « Compléter le téléchargement ». |
| Recalcul local | « Indisponible sur les 6 derniers kilomètres » | « Étendre la zone » si une connexion est disponible. |
| Journal de la veille | « Conservé sur ce téléphone · 2 parties sur 3 reçues » | « Reprendre l’envoi » depuis la fiche du journal, indépendamment de la carte. |

**Continuité.** Depuis [Avant le départ](../packages/app/lib/event/home/departure.dart), conserver le passage vers la [bibliothèque hors connexion](../packages/app/lib/offline/offline_page.dart). Une fonctionnalité indisponible ne doit pas griser la fiche complète. Montrer le contenu qui peut encore servir et la résolution de l’anomalie précise.

### A · Retrouver sa route en mode avion

#### 47.1 · Zone de secours téléchargeable

Inclure autour de la route principale et des variantes les routes, les sens de circulation et les restrictions nécessaires au calcul. Choisir la largeur de la zone selon l’espace disponible.

- **Accès** — Android · Avant le départ → Télécharger la sortie ou la journée.
- **Interface** — Sous la carte, sélectionner la largeur de la zone autour du tracé et des variantes. Une légende identifie le parcours, le fond de carte et les routes disponibles pour le calcul. **Télécharger la zone** précise le volume estimé et l’espace libre.
- **À vérifier** — Simuler un manque de place en cours d’actualisation. Garder la copie précédente et son numéro de version. Proposer de réduire la zone ou de gérer les cartes sans effacer un journal en attente.

#### 47.2 · Recalcul embarqué

Attendre une position fiable et calculer un retour au tracé selon l’activité. À l’arrêt, comparer un raccourci vers le regroupement en indiquant les étapes sautées. Transmettre les manœuvres au téléphone et à Android Auto pour la moto.

- **Accès** — Android · Guidage hors connexion. Moto · Android Auto.
- **Interface** — Après un écart confirmé, proposer une liaison avec le tracé. À l’arrêt, **Comparer les retours** indique kilomètres, temps et pauses manquées si l’on rejoint directement le groupe. Lancer le guidage choisi sans interrompre le journal.
- **À vérifier** — Sortir d’un tunnel avec une mesure imprécise puis retrouver un point fiable en bord de zone. Montrer « Position à confirmer » puis, si nécessaire, « Hors zone de calcul ». La trace initiale reste visible.

#### 47.3 · Vérification avant départ

Simuler plusieurs écarts, signaler les trous de couverture et les données datées, puis permettre de compléter le téléchargement. Hors zone, garder le tracé et signaler que le calcul est indisponible.

- **Accès** — Android · Avant le départ → Couverture. Explorer → Sorties hors connexion.
- **Interface** — **Tester la couverture** contrôle chaque tronçon, ses variantes et quelques écarts simulés. Aligner sous la carte des lignes « Tracé », « Fond de carte », « Recalcul » avec résultat et date. Toucher une anomalie centre la zone concernée.
- **À vérifier** — Une étape dont le fond manque mais dont la trace est lisible peut être ouverte. Préciser ce qui manquera sur place. Un contrôle interrompu ne devient jamais un contrôle réussi.

### B · Pouvoir changer de plan sur place

#### 47.4 · Étape de repli

Rechercher localement une station compatible, une fontaine, un atelier ou un hébergement enregistré. Calculer le détour et le retour, avec la date des informations disponibles.

- **Accès** — Android · Guidage → Pauses. Moto · Trajet ou Essence sur l’écran projeté.
- **Interface** — Afficher le prochain lieu accessible selon l’activité, sa dernière vérification, la distance et l’incidence sur l’heure de retour. À l’arrêt, **Ajouter la pause** dessine la liaison et le retour, puis propose la validation.
- **À vérifier** — Tester une fontaine proche à vol d’oiseau située de l’autre côté d’une rivière sans traversée connue. Afficher « Liaison indisponible » et proposer un autre point avec trajet calculable.

#### 47.5 · Route bloquée

À l’arrêt, barrer localement un tronçon impraticable et chercher une solution dans la zone disponible. Expirer cette exclusion à la fin du trajet ou sur demande.

- **Accès** — Android · Carte à l’arrêt → Conditions → Passage bloqué.
- **Interface** — **Éviter ce tronçon** sélectionne deux intersections sur la carte ou dans une liste. Montrer le segment barré, la fin de validité et le détour en pointillés avant application. Le retrait reste accessible dans les conditions du trajet.
- **À vérifier** — Si aucun détour n’existe, garder l’indication du blocage et le parcours de référence. Une exclusion personnelle ne publie aucune alerte au club et disparaît à l’échéance annoncée.

#### 47.6 · Rendez-vous par code QR

Deux membres côte à côte peuvent échanger le point de rencontre et la référence d’une variante préchargée. Si les versions diffèrent, le téléphone l’indique. Seul le serveur peut confirmer une publication collective.

- **Accès** — Android · Groupe → Rendez-vous → Partager sur place.
- **Interface** — À l’arrêt, **Afficher le code QR** présente le lieu, l’étape, la référence et la version de la variante. À la lecture, comparer la copie locale et le code avant d’ouvrir le rendez-vous. Proposer aussi une référence lisible.
- **À vérifier** — Scanner une version différente, un code expiré puis un code d’une autre sortie. Expliquer le refus ou l’écart. Aucune publication, confirmation collective ou transmission de position ne résulte du scan.

### C · Conserver toute la journée

#### 47.7 · Journal continu

Enregistrer la balade par morceaux récupérables après fermeture du téléphone. Rassembler les morceaux dans une seule fiche et conserver les interruptions GPS visibles.

- **Accès** — Android · Barre de reprise GPS → Enregistrement en cours.
- **Interface** — Préserver une seule durée et une seule distance pendant les changements de segment. Après interruption, **Reprendre le GPS sans partage** restaure le dernier trajet du compte. Le bilan signale les portions manquantes sur la carte et la chronologie.
- **À vérifier** — Passer le seuil des 16 000 points, arrêter le processus puis redémarrer. Une seule fiche doit proposer la reprise. Un changement de compte ne donne accès à aucun des morceaux du premier compte.

#### 47.8 · Reprise des envois

Transmettre uniquement les morceaux manquants après validation du membre. Reprendre après coupure sans doublon et séparer strictement les anciens relevés du direct.

- **Accès** — Android · Fin du trajet → En attente d’envoi.
- **Interface** — Une ligne par balade montre « 2 parties sur 3 reçues ». **Reprendre l’envoi** complète le transfert à partir des segments confirmés. Un conflit d’étape ouvre une comparaison et conserve la possibilité d’exporter le GPX local.
- **À vérifier** — Interrompre après réception du dernier morceau mais avant retour de la confirmation. Au nouvel essai, retrouver une seule balade. Aucun ancien point ne réapparaît dans le suivi du groupe.

#### 47.9 · Autonomie du téléphone

Estimer l’espace et la batterie nécessaires à partir d’un essai sur l’appareil. Proposer un profil écran éteint avec voix et une gestion séparée des cartes et journaux en attente.

- **Accès** — Android · Avant le départ → Autonomie du téléphone.
- **Interface** — Séparer le téléphone et la batterie du vélo. **Tester le mode économe** lance un essai à l’arrêt avec voix, écran éteint et retour à la carte. Présenter l’autonomie comme une fourchette datée et indiquer les réglages effectifs.
- **À vérifier** — Sans mesure exploitable, proposer l’essai au lieu d’un chiffre. Après refus d’une autorisation, expliquer ce qui ne continuera pas écran éteint. Restaurer les préférences précédentes à la sortie du test.

### D · S’orienter sur les sentiers

#### 47.10 · Carte de terrain

Télécharger courbes de niveau, relief, intersections et repères du parcours. Personnaliser les informations visibles selon le vélo, le terrain et l’échelle.

- **Accès** — Android · Sorties hors connexion → Carte → Couches.
- **Interface** — **Choisir les couches** liste relief, courbes de niveau, repères et intersections avec volume supplémentaire. Une vignette montre le résultat au zoom courant. Mémoriser les choix par activité et les reprendre en guidage.
- **À vérifier** — Avec le mode sombre et une carte chargée, contrôler la lisibilité du tracé et des noms de bifurcations. Une couche absente affiche son état et peut être retirée sans interrompre la navigation.

#### 47.11 · Retour sur ses pas

Retrouver le dernier embranchement connu en remontant sa trace enregistrée à vélo. Signaler les ruptures et les restrictions de retour connues avant toute proposition.

- **Accès** — Android · Guidage vélo à l’arrêt → Retour sur la trace.
- **Interface** — Présenter la dernière intersection fiable et le chemin parcouru en sens inverse. **Examiner le retour** affiche les ruptures, accès et portions à pied avant tout choix de guidage.
- **À vérifier** — Un sens interdit connu au retour, une coupure GPS ou une traversée non documentée bloque la proposition continue sur ce secteur. Afficher les portions connues sans tracer de raccourci fictif.

#### 47.12 · Fiche de sortie de secours

Préparer des points de sortie du massif, leurs accès et des notes à conserver hors connexion. Afficher ses coordonnées avec l’heure et la précision de la dernière mesure pour une communication manuelle.

- **Accès** — Android · Copie téléchargée → Points de sortie du massif.
- **Interface** — La fiche locale présente le dernier point GPS avec heure et précision, les sorties préparées et les notes. **Copier mes coordonnées** est une action manuelle dont le résultat est confirmé sur place. Afficher clairement les limites de connexion.
- **À vérifier** — Désactiver le GPS. Marquer la mesure comme ancienne ou indisponible et laisser les repères consultables. La consultation de cette fiche n’envoie aucun message et ne contacte pas les secours.

**Essai décisif.** Dès le début de la feuille de route, tester le calcul sur un seul massif et un téléphone modeste. Mesurer place occupée, délai, batterie et respect des restrictions par activité. Puis rejouer 40 000 points avec une coupure GPS, un redémarrage et un envoi répété. Attendre une seule balade, sans doublon ni raccord inventé. Si le calcul local coûte trop cher, livrer d’abord le journal continu et les variantes précalculées.

[Retour au sommaire](#sommaire)

## 48 · L’atelier de parcours

[A. Partir avec le temps dont on dispose](#a--partir-avec-le-temps-dont-on-dispose) · [B. Explorer sa région](#b--explorer-sa-région) · [C. Reconnaître la route à plusieurs](#c--reconnaître-la-route-à-plusieurs) · [D. Améliorer chaque nouvelle édition](#d--améliorer-chaque-nouvelle-édition)

*« J’ai trois heures, dont une demi-heure de pause. Je veux découvrir des pistes sans dépasser 500 m de dénivelé positif. » Le samedi suivant, le club reprend la boucle en évitant un passage boueux signalé pendant la reconnaissance.*

### Mise en œuvre de la cinquième mise à jour

**Périmètre.** Les douze fonctions 48.1 à 48.12 sont intégrées au code local. Le téléphone prépare une boucle, accompagne le retour et conserve les notes de reconnaissance. Les membres relisent les étapes depuis Android ou le web. Le responsable compare les propositions, simule les horaires, publie une version et prépare la prochaine édition. Une recherche, un aperçu météo ou une répétition ne modifient jamais la sortie du club.

**Parcours à essayer.** Depuis **Partir rouler → Boucle**, choisir le gravel et un départ à 9 h. Dans **Rentrer avant**, demander midi, 30 min de pause, 15 min de marge et 500 m de montée au maximum. L’écran annonce 2 h 15 de route. Ouvrir les propositions, vérifier la part de pistes et la couverture des données, puis comparer deux départs. Après une pause plus longue, à l’arrêt, comparer les solutions de retour. Terminer la balade, vérifier le masquage du domicile et transmettre uniquement une note sur la passerelle. Dans le brouillon, demander à deux membres de proposer une variante de la même étape. Simuler les groupes, approuver une seule proposition et vérifier les anciennes copies avant de repartir.

#### Préparer un trajet personnel

| Repère | Ce que l’on peut faire | Règles et limites observables |
| --- | --- | --- |
| 48.1 | **Rentrer avant** sur Android, **Générer une boucle** depuis le roadbook ou l’itinéraire sur le web. Choisir le départ, l’arrivée, le jour de retour, les pauses et la réserve. | Le calcul admet le passage de minuit dans une fenêtre de 48 h. Les pauses et la marge se règlent chacune de 0 à 720 min. Les durées de roulage viennent des tronçons calculés. À 9 h pour midi, 135 min de roulage laissent exactement 15 min de marge après les pauses. Une minute de plus rend cette proposition incompatible. |
| 48.2 | **Préférences de parcours** et **Comparer les boucles**. À moto, privilégier la rapidité, les virages ou le panorama et estimer le coût à partir de la consommation et du prix au litre. À vélo, choisir route, balade, VTC, gravel ou VTT, préciser l’allure et la difficulté, puis comparer la montée, les pistes et le vent au retour. | Jusqu’à trois tracés distincts. La durée disponible, le budget et la montée maximale conditionnent la compatibilité. Une montée inconnue ne valide jamais un plafond. La distance, la part de pistes et le vent servent à classer les possibilités. La part de pistes concerne les voies identifiées. Une donnée absente ne signifie pas que le sol est goudronné. Une liaison impossible est signalée sans tracer de raccourci à vol d’oiseau. |
| 48.3 | Dans le guidage Android, ouvrir **Trajet → Retour prévu → Revoir le retour** à l’arrêt. Comparer le trajet actuel, une boucle raccourcie et le retour direct avec leurs marges et les arrêts perdus. | Une position récente sur le parcours est nécessaire. Le temps d’arrêt confirmé est pris en compte par tranches de 30 s. La liaison courte cherche à rejoindre le parcours aux environs des deux tiers du trajet restant. Elle doit réellement raccourcir la route. Une variante qui saute un rendez-vous identifié est bloquée. Le réseau téléchargé est essayé sur le téléphone. **Rechercher en ligne** demande explicitement un calcul distant quand les conditions le permettent. En cas d’échec, la route en cours reste active. Le choix reste personnel. |
| 48.4 | Depuis le carnet Android ou la carte, **Explorer de nouvelles routes** compare la proposition aux traces enregistrées pour la même activité. | La comparaison se fait sur le téléphone, à 40 m près et sur 128 enregistrements au plus. Les kilomètres indiquent une absence dans le carnet consulté. Le pourcentage est omis quand le carnet manque de données. Le club ne reçoit ni les anciennes traces ni la carte de découverte. |
| 48.5 | **Collections** accueille cols, voies vertes, points de vue, villages et autres lieux. Réordonner les lieux, en cocher jusqu’à dix puis **Relier ces lieux**. Pour le partage, retirer les points confidentiels de l’aperçu avant de créer le lien. | Jusqu’à 40 listes privées par compte et 80 lieux par liste. Le calcul respecte l’ordre choisi et nomme la liaison en échec. La lecture par lien est publique pour quiconque le détient. Elle donne uniquement les lieux du dernier aperçu partagé. Une modification enregistrée ou la révocation invalide le lien. Deux appareils ne peuvent pas écraser la même révision. |
| 48.6 | **Comparer les créneaux** sur Android et **Créneaux météo** sur le web. Choisir un départ, puis suivre les passages dans l’ordre du trajet. L’heure de consultation reste visible. | Trois variantes et quatre départs au maximum par calcul. Cinq points espacés selon la distance tiennent compte des pauses connues. Le reste du temps de pause est réparti sur le trajet. Vent relatif au sens de marche, rafales et précipitations sont des prévisions. Une case sans prévision reste non couverte. Le radar observé et le départ de la sortie ne changent pas. |

#### Reconnaître, relire et publier avec le club

| Repère | Entrée et résultat | Garanties et limites |
| --- | --- | --- |
| 48.7 | À l’arrêt, ouvrir une balade privée sur Android puis **Ajouter une note de terrain**. Placer un repère sur la trace. Écrire un texte, joindre une photo ou enregistrer un mémo vocal. Dans **Créer une sortie du club**, régler **Masquer mon domicile** puis cocher les notes à transmettre. | Les fichiers restent dans le dossier privé de la balade. Aucun média n’est sélectionné par défaut. Changer les zones efface la sélection. Une note dont le point ne figure plus dans la copie ne peut pas partir. La copie reprend après coupure avec les mêmes choix et un identifiant par note. Un micro refusé laisse le texte disponible. L’enregistrement est limité à une minute et s’interrompt à la mise en arrière-plan. Contrôler aussi les personnes, adresses et voix présentes dans le contenu. |
| 48.8 | Sur Android, ouvrir **Contributions** sur une étape. Sur le web, ouvrir **Contributions et observations** dans le programme ou **L’atelier de parcours** dans l’itinéraire. Confier la relecture, commenter un point kilométrique et **Proposer une variante** à partir de la bibliothèque du club. | Une étape du programme constitue l’unité de relecture. Pour répartir un long parcours entre plusieurs responsables, le découper en étapes. Le trait plein indique la sélection, les pointillés l’autre tracé. Les propositions concurrentes restent comparables. Une étape peut être publiée sans effacer les contributions sur une autre. Le volontaire chargé de relire n’obtient aucun droit supplémentaire de publication. |
| 48.9 | **Observations** distingue barrière, travaux, boue, portage, eau et autres constats. Choisir l’activité réellement concernée, même pour une autre pratique que celle de l’étape. Consulter l’auteur, la source, la date et le repère. **Actualiser l’observation** confirme, corrige ou résout le problème. | Une observation de reconnaissance sans étape est commune à la sortie. Les observations liées à une étape respectent ses droits de lecture. Un constat non résolu est à vérifier après 30 jours. Une résolution ne garantit ni l’ouverture ni le droit d’accès. Les médias sont réservés aux membres autorisés, avec un plafond de 2 Mio par pièce et de 100 pièces par sortie. |
| 48.10 | **Aperçu** sur Android, **Aperçu du programme** sur le web, puis **Simuler la journée**. Tester l’allure, le décalage, l’autonomie et les pauses d’un groupe. Comparer les passages, les regroupements et les rendez-vous, puis reprendre les groupes inscrits. | Le calcul part des départs actifs ou des groupes d’allure, jusqu’à 40 groupes. L’affectation des étapes des départs actifs est conservée lors d’un changement de nom. Le réglage de pause s’ajoute à chaque étape du groupe. Les alertes s’appuient sur les distances, les ravitaillements connus et les horaires enregistrés. Une arrivée inconnue ne vaut pas confirmation. Aucune invitation ni alerte réelle n’est envoyée par la simulation. |
| 48.11 | **Approuver la variante**, relire le récapitulatif puis **Publier cette version**. Dans **Historique**, exporter un GPX de l’édition de son choix ou remettre une ancienne édition en relecture. | L’organisateur inscrit publie avant le départ, sur un brouillon ou une sortie programmée. Une base périmée entraîne un conflit à relire. Le numéro de l’étape augmente. Les participants concernés sont avertis. La copie hors connexion conserve son numéro et reste utilisable en attendant un nouveau téléchargement. Une sortie déjà en cours passe par le plan B à l’arrêt. |
| 48.12 | Une fois la sortie terminée, le responsable ouvre **Prévu et réalisé**. Vérifier la couverture, les moyennes par étape, les pauses, les dépenses et le tracé personnel lorsqu’il existe. **Préparer la prochaine édition** permet de choisir un départ futur et les ajustements retenus. | Seuls les relevés liés aux étapes sont comptés. Les moyennes n’exposent aucune trace d’un autre membre. Les heures de départ et d’arrivée constatées proviennent du tracé personnel disponible. Les pauses mesurées sont réparties au prorata sur les pauses prévues. La durée totale ne peut être ajustée que si toutes les étapes sont mesurées. Le nouveau brouillon reprend les étapes et l’activité. Il ne contient ni inscriptions autres que celle du créateur, ni positions individuelles, confirmations, dépenses ou soldes. |

**Fichiers à consulter.** Le [calcul des boucles](../packages/backend/src/main/kotlin/hollybike/api/services/roadbook/LoopPlanner.kt), les [prévisions de passage](../packages/backend/src/main/kotlin/hollybike/api/services/roadbook/TimeSlots.kt), les [collections](../packages/backend/src/main/kotlin/hollybike/api/services/rider/Collections.kt) et l’[atelier du club](../packages/backend/src/main/kotlin/hollybike/api/services/workshop/) alimentent le [web](../packages/frontend/src/workshop/) et les écrans Android de [préparation](../packages/app/lib/journey/loops/), de [reconnaissance](../packages/app/lib/solo/field_journal.dart) et de [relecture](../packages/app/lib/event/workshop/). Le guide public regroupe les pas à pas illustrés [des boucles](../packages/frontend/src/guide/loopTopics.ts), [du club sur Android](../packages/frontend/src/guide/workshopTopics.ts) et [du site](../packages/frontend/src/guide/atelierTopics.ts). Les fiches qui suivent décrivent le scénario cible et les essais à rejouer.

**Contrôles avant diffusion.** Les scénarios automatisés isolent les calculs des moteurs distants, comparent les droits de deux membres, conservent les variantes concurrentes et vérifient la reprise de transfert et la détection d’une édition périmée. Sur appareil, rejouer une pause avec et sans réseau, contrôler le basculement au retour choisi, refuser puis autoriser le micro, interrompre un mémo et vérifier une reprise avec photo. Sur une zone connue, confronter les résultats moto et vélo aux accès réels et aux horaires observés. Les durées restent des estimations hors trafic.

#### Vérifications locales du 29 décembre 2026

| Périmètre | Contrôles effectués |
| --- | --- |
| API | 31 tests ciblés sur deux passages Gradle avec PostgreSQL temporaire. Calculs, droits, liens de collection, publications, GPX, historique, reprise d’envoi, pièces jointes, simulations et brouillon de l’édition suivante. |
| Application | Analyse Flutter sans anomalie. La première suite a validé 1 075 tests sur 1 076. Après la modification du calcul des pauses, la relance des 33 tests de l’atelier, du transfert et des copies hors connexion a validé le cas restant. Assemblage de l’APK de débogage et tests unitaires Android réussis, y compris le nettoyage des mémos interrompus. |
| Site et guide | 47 tests Bun, vérification du style et compilation Vite réussis. Contrôle dans Chrome à 390 et 1 440 pixels sur données fictives, dont les agrandissements et repères des 24 captures Android et web. Le tracé vectoriel de secours a permis de contrôler les écrans sans fond de carte en ligne. |
| Limites des essais | Pas de téléphone connecté ni d’émulation Android durant cette passe. La capture et la lecture du son sur appareil, les déplacements GPS réels, la disponibilité des fonds de carte et les échanges de bout en bout avec les services distants restent à valider avant diffusion. |

### Écran de référence · Comparer deux boucles

| Zone | Téléphone | Ordinateur |
|---|---|---|
| Contraintes | « Retour 18 h · 30 min de pause · 500 m de montée max. » avec « Modifier » | Colonne des paramètres, valeurs et exclusions visibles durant la comparaison. |
| Carte | Carte unique. Le tracé retenu est continu, l’alternative est en pointillés. | Même légende et repères. La sélection dans la liste met en évidence le tronçon sur la carte. |
| Comparaison | « A · 17 h 38 · 420 m » et « B · 17 h 51 · 350 m ». Avec 15 min de marge, signaler « B · 6 min de marge manquantes ». | Colonnes d’arrivée, marge, revêtement, kilomètres inconnus et couverture des données. |
| Validation | « Choisir la boucle A » puis aperçu de départ | « Modifier une copie » dans l’éditeur, puis comparaison avant publication. |

**Continuité.** Reprendre [Itinéraire](../packages/frontend/src/events/EventJourney.tsx), les [outils par étape](../packages/frontend/src/club/RouteActions.tsx) et les [actions du roadbook](../packages/frontend/src/club/RideTools.tsx). Un retour depuis Météo ou Conditions conserve la variante sélectionnée. L’édition d’un brouillon, une simulation horaire et la publication d’un plan B sont trois actions distinctes.

### A · Partir avec le temps dont on dispose

#### 48.1 · Boucle à heure de retour fixée

Indiquer son heure limite, les pauses, une marge et le point d’arrivée. Comparer les parcours possibles. Si aucun ne convient, indiquer quelle contrainte empêche le calcul.

- **Accès** — Android · Partir rouler → Boucle. Web · Itinéraire → Générer une boucle.
- **Interface** — Près de la distance, proposer « Rentrer avant ». Afficher départ, heure limite, pauses et marge. Sous les champs, montrer le calcul « 3 h disponibles − 30 min de pause − 15 min de marge = 2 h 15 de route ». **Chercher une boucle** garde ces paramètres visibles.
- **À vérifier** — Tester une arrivée le lendemain puis un horaire impossible. Indiquer le jour et le paramètre incompatible. La recherche ne raccourcit aucune pause sans accord.

#### 48.2 · Parcours selon l’envie

À vélo, fixer un dénivelé maximal, une part de pistes et une préférence pour le vent de dos au retour. À moto, privilégier les routes sinueuses, le panorama ou un budget carburant. Expliquer les compromis et la qualité des données.

- **Accès** — Android et web · Boucle → Préférences de parcours.
- **Interface** — Présenter trois réglages adaptés à la pratique et replier les détails secondaires. **Comparer les boucles** affiche une sélection de tracés et, pour chacun, le compromis dominant, par exemple « 80 m de montée en moins · 12 min de plus ».
- **À vérifier** — Changer de pratique en conservant le temps disponible. Aucun filtre de carburant ne limite un parcours vélo. Les préférences souples restent distinguées des exclusions à respecter.

#### 48.3 · Retour anticipé

Après une longue pause, comparer le temps restant, une boucle écourtée et un retour direct avec leurs marges estimées. Préserver les arrêts imposés ou préciser ceux qui seraient perdus.

- **Accès** — Android · Guidage à l’arrêt → Retour prévu.
- **Interface** — Après une pause, présenter la nouvelle marge dans le bandeau d’arrivée. **Revoir le retour** ouvre trois lignes comparables, trajet actuel, boucle courte et retour direct, avec les arrêts touchés. Le choix reste personnel jusqu’à une éventuelle publication collective.
- **À vérifier** — Prolonger une pause hors couverture de calcul. Garder la route active et dater l’estimation. Si la variante évite un rendez-vous obligatoire, afficher le conflit avant la décision.

### B · Explorer sa région

#### 48.4 · Routes encore inconnues

Superposer le carnet personnel à la carte et proposer une part de kilomètres inédits par pratique. Distinguer une première visite d’une période sans enregistrement.

- **Accès** — Android · Carnet → Carte et créateur de boucle.
- **Interface** — Distinguer les routes déjà enregistrées par un trait discret. **Explorer de nouvelles routes** ouvre le générateur en gardant la région et l’activité. Afficher « 18 km absents de mon carnet » sur la proposition.
- **À vérifier** — Tester un carnet vide puis une synchronisation incomplète. Préciser le périmètre et omettre le pourcentage quand la comparaison manque de données. Le club ne reçoit pas la carte personnelle.

#### 48.5 · Collections à compléter

Créer une liste privée de cols, voies vertes, points de vue ou villages et trouver une boucle qui relie plusieurs envies. Partager uniquement la sélection choisie.

- **Accès** — Android et web membre · Carnet → Carte et badges → Collections.
- **Interface** — Un point enregistré depuis la fiche d’un lieu rejoint une liste privée. Sélectionner des étapes puis **Relier ces lieux**. Une carte et une liste réordonnable montrent distance et durée. Le partage propose un aperçu limité aux points choisis.
- **À vérifier** — Retirer un point de l’aperçu et vérifier sa disparition du lien partagé, y compris dans les détails. Si deux arrêts sont incompatibles, préserver toute la collection et identifier la liaison concernée.

#### 48.6 · Comparateur de créneaux

Confronter plusieurs tracés et horaires aux prévisions disponibles le long du trajet. Repérer le vent de face, les passages exposés et les heures de pluie prévues avec l’âge des données.

- **Accès** — Android et web · Outils du parcours → Météo.
- **Interface** — Placer les variantes en lignes et les heures de départ en colonnes. Sur mobile, choisir une heure à la fois et lire les passages dans l’ordre du trajet. **Simuler cet horaire** actualise le passage estimé, le vent et les pluies prévues.
- **À vérifier** — Changer l’heure deux fois à la suite. Les heures du radar observé restent celles des images. Une prévision manquante porte « Non couvert ». Aucune simulation ne reporte la sortie publiée.

### C · Reconnaître la route à plusieurs

#### 48.7 · Carnet de reconnaissance

À l’arrêt, placer une note, une photo ou un mémo vocal sur un tronçon. Transférer au club les seules observations choisies après aperçu du parcours et masquage des zones privées.

- **Accès** — Android · Balade privée à l’arrêt puis Mes balades privées → Créer une sortie du club.
- **Interface** — **Ajouter une note de terrain** associe un texte, une photo ou un mémo à un emplacement. Au transfert, une liste à cocher et un aperçu de carte montrent exactement ce que recevra le club.
- **À vérifier** — Masquer le départ près du domicile. Exclure aussi les notes, coordonnées et métadonnées des médias de cette zone. Si le micro est refusé, la saisie texte reste possible.

#### 48.8 · Édition collaborative

Attribuer une portion à chaque volontaire. Commenter un virage, déposer une variante et corriger ailleurs en parallèle. Si deux personnes changent la même portion, présenter les deux versions.

- **Accès** — Web · Itinéraire → L’atelier de parcours. Android · Étape → Contributions.
- **Interface** — Chaque portion associe un responsable et un état de relecture. **Proposer une variante** ouvre la comparaison avec l’original, les commentaires et les pauses touchées. Sur téléphone, alterner « Actuel » et « Proposition » sans déplacer la carte.
- **À vérifier** — Deux contributions modifient la même portion. Montrer les deux versions et les différences. Conserver les changements non concurrents ailleurs. Un contributeur ne publie pas au nom de l’organisateur.

#### 48.9 · État des chemins

Dater les observations de terrain, par exemple barrière, travaux, boue, portage ou fontaine tarie. Demander une nouvelle vérification après expiration et distinguer un constat de terrain d’une autorisation de passage.

- **Accès** — Android et web · Portion du parcours → Observations.
- **Interface** — La fiche montre le type, l’activité concernée, la date et la source du constat. **Actualiser l’observation** permet de confirmer, corriger ou signaler une résolution. Réserver la saisie sur téléphone aux arrêts.
- **À vérifier** — Une note expirée demande une nouvelle vérification. La disparition d’un obstacle signalé ne transforme pas un accès inconnu en autorisation. La légende distingue ces deux informations.

### D · Améliorer chaque nouvelle édition

#### 48.10 · Répétition du parcours

Simuler côte à côte les passages des différents groupes et les horaires de pause. Mettre en évidence un rendez-vous manqué ou une portion sans ravitaillement accessible.

- **Accès** — Web · Itinéraire → Aperçu du programme. Android · Contributions → Aperçu.
- **Interface** — **Simuler la journée** aligne sur la même échelle les départs, pauses et arrivées de chaque groupe. Un repère de conflit ouvre le créneau concerné et les conséquences d’un décalage. Sur mobile, présenter la liste chronologique équivalente.
- **À vérifier** — Décaler un départ et allonger une pause. Seuls les passages concernés changent. Les invitations, alertes et horaires publiés restent intacts tant que l’organisateur travaille sur la simulation.

#### 48.11 · Publication avec historique

Comparer les variantes sur la carte, approuver une version, conserver une solution de repli et produire les GPX par pratique. Signaler aux participants quelle copie doit être retéléchargée.

- **Accès** — Android et web · Historique du roadbook → Comparer.
- **Interface** — Résumer les tronçons remplacés, le temps ajouté, les arrêts supprimés et les groupes touchés. **Publier cette version** récapitule la diffusion puis propose les GPX et le nouveau téléchargement. Une sortie en cours renvoie au plan B pour décider à l’arrêt.
- **À vérifier** — Publier depuis une ancienne fenêtre. Bloquer l’écrasement et proposer de comparer avec la dernière version. La copie hors connexion conserve son numéro et reste utilisable avec la mention de son ancienneté.

#### 48.12 · Prévu et réalisé

Comparer horaires, temps de pause, détour et budget de la sortie avec le programme initial. Proposer au responsable de reprendre les corrections dans la prochaine édition sans publier les traces individuelles.

- **Accès** — Android · Contributions → Prévu et réalisé. Web · Bilan de la sortie → Prévu et réalisé.
- **Interface** — Aligner deux tracés et un tableau des écarts. Sélectionner « Pause déjeuner · +25 min » centre l’arrêt. **Préparer la prochaine édition** permet de choisir les corrections à transférer dans un brouillon.
- **À vérifier** — Sur une sortie avec mesures partielles, afficher le nombre d’étapes couvertes. Le futur brouillon conserve le nouvel horaire choisi et exclut les noms, positions individuelles, confirmations et soldes.

**Essai décisif.** Demander une boucle avec 180 minutes disponibles, 30 de pause et 15 de marge. Avec 135 minutes de roulage possibles, vérifier que les variantes annoncées compatibles respectent cette estimation. Prolonger la pause, puis faire modifier le même tronçon par deux personnes. Mesurer l’écart à l’heure de retour et vérifier qu’aucune correction ne disparaît.

[Retour au sommaire](#sommaire)

## 49 · Ma saison sportive

[A. Préparer un objectif à vélo](#a--préparer-un-objectif-à-vélo) · [B. Utiliser ses instruments](#b--utiliser-ses-instruments) · [C. Mesurer ses progrès et ses coûts](#c--mesurer-ses-progrès-et-ses-coûts) · [D. Progresser en club](#d--progresser-en-club)

*Nora prépare une cyclosportive avec un capteur de cadence. Son partenaire roule sans capteur. Ils suivent les mêmes séances et comparent chacun leur progression sur une montée familière. Le club prépare son livre de fin de saison.*

### Mise en œuvre de la sixième mise à jour

**Périmètre.** Les douze fonctions 49.1 à 49.12 sont intégrées au code local. Le carnet Android et l’espace membre web donnent accès à **Ma saison**. Le calendrier, le bilan, les activités, les ascensions et le matériel restent personnels. Le téléphone sert de compteur pendant l’effort. Les espaces du club regroupent les variantes de séance, les défis et un livre de saison imprimable. Le film d’une sortie reste disponible séparément.

**Parcours à essayer.** Depuis le garage, enregistrer un vélo de route puis associer un capteur de cadence dans **Matériel**. Fixer un objectif pour juillet, retenir mardi, jeudi et samedi et inscrire la sortie du samedi dans le calendrier. Préparer quatre répétitions de trois minutes. Après le premier essai, refaire la séance en salle sans capteur. Comparer les temps validés et ouvrir la courbe de cadence. Importer le fichier du compteur pour le premier essai. Après rapprochement avec le téléphone, vérifier qu’une seule activité ajoute des kilomètres à la chaîne. En fin de saison, proposer au club la découverte du col puis composer un chapitre avec une photo autorisée.

#### Organiser la semaine et rouler

| Repère | Ce que l’on peut faire | Règles et limites observables |
| --- | --- | --- |
| 49.1 | **Calendrier → Planifier ma semaine**. Choisir les jours disponibles et l’échéance. Vérifier les suggestions du jour, les sorties inscrites et les dates libres en vue **Semaine** ou **Liste**. | Une semaine s’enregistre en une fois. Le membre peut aussi créer ou déplacer une séance de distance, dénivelé, endurance ou technique. Une sortie déjà rattachée ne peut pas recevoir une deuxième séance. Les blocs et répétitions restent modifiables avant le bilan. |
| 49.2 | Sur Android, ouvrir une séance, vérifier la monture, l’assistance et le chargement, puis choisir le compteur libre ou **Ajouter un GPX**. Enchaîner jusqu’à 24 blocs exprimés en temps ou en distance, avec 120 passages au total. | Une vibration signale la transition si le téléphone le permet. Pendant une manœuvre, le bloc continue silencieusement. À l’arrêt, **Gérer le bloc** permet de répéter, passer, suspendre ou terminer. Un point de reprise local est conservé sur le téléphone pour ce compte et cette séance. |
| 49.3 | **Enregistrer le bilan** synchronise les passages terminés, interrompus ou passés. Consulter les écarts et ajouter un ressenti privé, y compris depuis le web. | Une donnée absente s’affiche comme non mesurée. Le bilan d’une séance réalisée est conservé. Pour décaler la suite, déplacer une séance encore à venir. Une nouvelle tentative d’envoi du même bilan après coupure ne le dédouble pas. |
| 49.4 | Sur Android, ouvrir **Matériel → Capteurs → Associer un capteur**. Choisir le vélo, vérifier la circonférence de roue, l’état de liaison, l’heure et la batterie si elle est transmise. | Jusqu’à huit associations par vélo sur ce téléphone. Les appareils Bluetooth compatibles peuvent transmettre cadence, vitesse, puissance ou fréquence cardiaque. La reconnexion vise les appareils associés. Un trou dans la courbe reste vide et ne vaut pas zéro dans la moyenne. |
| 49.5 | **Activités → Importer une activité** affiche l’aperçu FIT avant enregistrement. Comparer les relevés, garder le téléphone ou retenir le compteur à sa place. Sur Android et sur le web, on peut aussi conserver deux sorties distinctes malgré des heures de départ proches. Sur Android, le choix initial garde la source actuelle et compter deux efforts demande une confirmation. Exporter une activité ou transférer un parcours depuis sa fiche. | Le rapprochement propose les départs à 15 minutes près, en séparant intérieur et extérieur ainsi que moto et vélo. Le fichier identique n’est accepté qu’une fois. La source remplacée reste consultable, son usage est exclu des cumuls. La monture d’une séance rapprochée suit la source retenue. Un import isolé sans monture ne fait vieillir aucune pièce. |
| 49.6 | **Démarrer en intérieur** lance les blocs sans GPS, avec ou sans capteur. En cas de distance manquante, confirmer un bloc sur le compteur du vélo ou saisir le total au bilan. | Le minuteur tient compte du temps écoulé écran verrouillé. La distance saisie porte la mention **Déclaré**. Le temps et l’usage de la monture sont conservés sans créer de trace, de découverte, de position partagée ou de passage sur un col. |

#### Relire ses efforts et suivre son matériel

| Repère | Ce que l’on peut faire | Règles et limites observables |
| --- | --- | --- |
| 49.7 | **Mes ascensions → Comparer deux passages**. Indiquer le pied et la fin sur la première trace, puis lire les courbes et le tableau par portion avec la date, l’assistance et la charge. | Choisir deux activités extérieures à vélo et au moins 100 m. La comparaison suit le sens de progression et cherche des points à moins de 80 m. Seules les portions communes documentées donnent un écart. Durée, vitesse, montée, pauses et puissance dépendent des relevés disponibles. |
| 49.8 | Depuis l’entretien, **Composants** suit chaînes, pneus, roues, plaquettes, batteries et autres pièces. Renseigner une échéance en kilomètres ou heures, une intervention, son coût et la référence de facture. | **Transférer cette pièce** conserve les anciennes poses et interventions. La date de départ de chaque activité détermine la monture qui compte, y compris le jour du transfert. **Voir les pièces retirées** retrouve l’historique après remplacement. Les références sont privées. |
| 49.9 | **Consommation → Ajouter un relevé**. Saisir compteur et coût, puis litres et type de plein à moto ou Wh et niveaux avant et après à vélo électrique. Comparer la prévision et la distance observée, puis confirmer **Ajuster le profil**. | Deux pleins complets délimitent le calcul à moto, en incluant les pleins partiels intermédiaires. Pour le vélo, il faut une baisse de charge et une recharge mesurée. Les dépenses connues restent visibles même si le calcul est impossible. Le coût estimé de chaque trajet est proportionnel à sa distance, sans lui attribuer les kilomètres manquants. |

#### Participer au club et choisir ses partages

| Repère | Ce que l’on peut faire | Règles et limites observables |
| --- | --- | --- |
| 49.10 | Dans **Séances du club**, l’organisateur prépare avant le départ un thème et deux à six variantes avec pratique, durée, matériel et point de retour. L’inscrit utilise **Choisir ma séance**. | Le premier choix fige les variantes. Seul l’encadrant consulte les choix des autres inscrits. La durée est partagée séparément et peut être retirée. Changer de variante efface la durée communiquée. Le ressenti, la trace et les relevés des capteurs restent privés. |
| 49.11 | **Défis → Proposer ma contribution**. Vérifier le total prévu avant d’ajouter le nom d’une liaison ou d’un lieu. Chaque pratique peut avoir ses objectifs, de 1 à 500 découvertes. | La comparaison ignore casse, accents et espaces superflus. Chacun reçoit la reconnaissance de sa contribution. Un lieu commun avance le club une seule fois. Le tableau ne classe personne par vitesse et ne demande aucune trace. |
| 49.12 | **Récit de saison**. Choisir l’année, ordonner jusqu’à 12 sorties terminées et ajouter jusqu’à 12 défis et 32 éléments. **Gérer mes accords** distingue chaque photo, trace et crédit. **Prévisualiser le montage** puis **Exporter le livre**. | Autoriser un élément ne le sélectionne jamais. Le livre HTML autonome, illustré et imprimable est destiné aux inscrits communs aux sorties choisies. Un retrait ou un changement impose de refaire l’aperçu. Le club ne peut pas rappeler les copies déjà distribuées. Aucun bilan sportif n’est incorporé. |

**Guide et vérifications.** Les [articles du guide](../packages/frontend/src/guide/seasonTopics.ts) sont complétés par les [séances Android](../packages/frontend/src/guide/trainingTopics.ts) et [l’espace membre web](../packages/frontend/src/guide/sportsTopics.ts). Les données des illustrations sont fictives. Les essais de la saison couvrent le retrait puis le renouvellement d’un accord, les doubles contributions, les coupures, les changements de monture et les fichiers incomplets. Le SDK Garmin a relu 13 exports de test. L’essai réel avec montre, compteur, capteurs puis perte et reprise du Bluetooth sur le terrain reste à faire. Voir aussi les [limites de l’API et des fichiers](developpement.md#ma-saison-sportive).

**Contrôles locaux de cette version.** L’analyse Flutter, les 1 099 tests de l’application, la compilation Android de débogage et les tests unitaires natifs passent. Les 22 tests ciblés du serveur utilisent Java 21 et une base PostgreSQL 18 temporaire. Sur le web, les 56 tests Bun, le lint et la compilation passent. Les essais interactifs dans Chrome utilisent une API simulée. Les 20 nouveaux articles et leurs 29 captures ont été contrôlés à 390 et 1 440 pixels de large, y compris les repères et le zoom. Ces essais ne mesurent pas encore la reprise de l’entraînement la semaine suivante.

### Écran de référence · Une séance de vélo

| Moment | Valeurs prioritaires | Accès secondaire |
|---|---|---|
| Avant | « 4 répétitions de 3 min · Vélo de route » et état des capteurs choisis | Modifier la séance, vérifier les capteurs ou continuer avec les mesures disponibles. |
| Pendant | Prochaine manœuvre, puis « Bloc 2 sur 4 · 1 min 15 restante » | Une mesure configurée si la place suffit. Aucune saisie en mouvement. |
| Après | Blocs terminés, temps mesuré et lacunes éventuelles | Ressenti privé, détail par portion et choix de partage. |

**Continuité.** Prolonger [le carnet et ses filtres](../packages/app/lib/profile/rider/journal_filter.dart), [l’entretien web](../packages/frontend/src/club/Maintenance.tsx) et le [film souvenir Android](../packages/app/lib/journey/film/film_screen.dart). Les données sportives appartiennent au membre. Le passage au film ou au défi collectif propose une sélection explicite, sans reprendre les mesures par défaut.

### A · Préparer un objectif à vélo

#### 49.1 · Calendrier d’entraînement

Fixer un objectif, une date et ses jours disponibles. Planifier des séances de distance, de dénivelé, d’endurance ou de technique. Intégrer les sorties du club au programme personnel.

- **Accès** — Android et web membre · Carnet → Ma saison.
- **Interface** — Au-dessus du calendrier personnel, afficher l’objectif et la prochaine séance. **Planifier ma semaine** place les créneaux disponibles autour des sorties de club déjà prévues. Sur téléphone, alterner la vue de semaine et la liste chronologique.
- **À vérifier** — Planifier une sortie de club et une séance identique le même jour. Proposer de les associer sans les compter deux fois. Une date manquée reste modifiable par le membre.

#### 49.2 · Séances guidées

Construire échauffement, blocs, répétitions et récupération en temps ou en distance. Donner les transitions dans le casque ou par vibration et suspendre les consignes sportives à l’approche d’une manœuvre.

- **Accès** — Android · Fiche de séance → Mode Ride vélo.
- **Interface** — **Démarrer la séance** affiche le bloc courant, son unité et le temps ou la distance restante. La prochaine manœuvre garde sa priorité. À l’arrêt, proposer de répéter, passer ou arrêter un bloc avec un retour explicite au guidage.
- **À vérifier** — Déclencher une fin de bloc au même instant qu’une bifurcation. La voix de guidage passe seule, le bloc est enregistré et son nouveau statut reste consultable après la manœuvre.

#### 49.3 · Bilan de séance

Comparer les blocs prévus et réalisés, ajouter son ressenti, déplacer une séance et choisir la suite du programme. Une séance reste exploitable avec le GPS seul.

- **Accès** — Android et web membre · Fin de séance → Bilan.
- **Interface** — Présenter la durée réellement effectuée, les répétitions validées et un tableau des écarts. **Enregistrer mon ressenti** ajoute une note privée facultative. Une séance suivante peut être déplacée dans le calendrier sans écraser les résultats.
- **À vérifier** — Rouvrir une séance interrompue sans capteur. Indiquer « 3 blocs sur 5 » et la durée connue. Les mesures absentes sont marquées « Non mesuré » et exclues des moyennes.

### B · Utiliser ses instruments

#### 49.4 · Capteurs vélo

Associer par vélo des capteurs Bluetooth de cadence, de vitesse, de puissance et de fréquence cardiaque compatibles. Afficher leur charge quand elle est disponible, détecter les coupures et conserver les mesures manquantes comme telles.

- **Accès** — Android · Garage → Mon vélo → Capteurs.
- **Interface** — **Associer un capteur** explique l’autorisation Bluetooth puis présente les appareils trouvés par type. Après association, montrer la dernière valeur datée, l’état de liaison et le niveau de batterie lorsqu’il est disponible. L’utilisateur peut dissocier l’appareil.
- **À vérifier** — Couper puis rétablir la connexion. Afficher la lacune sur la courbe, sans prolonger la dernière valeur comme une mesure réelle. Un capteur non associé ne se connecte pas automatiquement.

#### 49.5 · Compteurs et montres

Importer et exporter les activités au format FIT, transférer un parcours compatible et rapprocher les doubles enregistrements téléphone et compteur. L’utilisateur choisit la source à garder.

- **Accès** — Android et web membre · Carnet → Importer une activité. Fiche du parcours → Exporter.
- **Interface** — Avant import, afficher date, source, pratique, appareil, durée et correspondances possibles. **Comparer les enregistrements** aligne le fichier FIT et le trajet téléphone. Afficher les données conservées par source avant validation.
- **À vérifier** — Importer deux fois le même fichier puis un fichier incomplet. Une seule activité contribue au carnet. En cas d’échec, expliquer le problème sans altérer la trace existante ni le fichier d’origine.

#### 49.6 · Entraînement en intérieur

Suivre une séance sur vélo d’intérieur avec durée et mesures disponibles, sans GPS. Séparer kilomètres déclarés, temps d’entraînement et routes réellement découvertes.

- **Accès** — Android · Séance vélo → En intérieur.
- **Interface** — **Démarrer en intérieur** présente le minuteur, le bloc et les mesures disponibles à la place de la carte. Les données saisies à la main portent la mention « Déclaré ». Aucun accès GPS n’est sollicité pour cette séance.
- **À vérifier** — Lancer sans capteur, verrouiller l’écran puis revenir. Le minuteur reste cohérent. Le bilan ne crée aucun point de carte, col visité ou partage de position et confirme le matériel utilisé.

### C · Mesurer ses progrès et ses coûts

#### 49.7 · Mes ascensions

Revoir ses propres passages sur une montée en comparant régularité, dénivelé, pauses et puissance disponible. Distinguer vélo classique, assistance électrique et chargement. Garder les mesures personnelles privées par défaut.

- **Accès** — Android et web membre · Carnet → Mes ascensions.
- **Interface** — Choisir une montée puis **Comparer deux passages**. Aligner les courbes sur la distance depuis le pied du col. Afficher dates, assistance et charge dans la légende. Une liste par portion reprend les valeurs de la courbe.
- **À vérifier** — Comparer un passage partiel en vélo électrique et un passage complet sans assistance. Faire apparaître les différences de conditions et limiter les écarts chiffrés aux sections communes documentées.

#### 49.8 · Entretien par composant

Affecter chaînes, pneus, roues, plaquettes et batteries à la bonne monture. Suivre leurs kilomètres ou heures d’usage, transférer une paire de roues et conserver les interventions après remplacement.

- **Accès** — Android et web membre · Garage → Carnet d’entretien → Composants.
- **Interface** — Chaque pièce indique sa monture actuelle, son usage et sa prochaine échéance renseignée. **Transférer cette pièce** demande une date, l’équipement d’origine et la destination. L’aperçu indique ce qui suivra la pièce.
- **À vérifier** — Déplacer une roue d’un vélo à l’autre entre deux sorties. Le cumul de la roue suit les deux montures sans doubler une sortie. Les anciennes factures restent consultables par leur propriétaire.

#### 49.9 · Coût et autonomie observés

Enregistrer pleins complets ou partiels à moto et recharges à vélo électrique. Calculer consommation et coût par trajet lorsque les relevés suffisent. Comparer l’estimation de départ au résultat et proposer d’ajuster le profil.

- **Accès** — Android et web membre · Garage → Consommation.
- **Interface** — **Ajouter un relevé** adapte les champs à la monture, litres et plein complet ou partiel à moto, énergie et niveau de charge à vélo. La synthèse montre les données exploitées, le coût et la différence avec la prévision de départ.
- **À vérifier** — Saisir deux pleins partiels ou une recharge sans quantité connue. Afficher les dépenses connues tout en différant le calcul de consommation. Le profil de départ ne change qu’après confirmation.

### D · Progresser en club

#### 49.10 · Séances collectives

L’encadrant prépare un même thème avec plusieurs durées ou niveaux, par exemple maniabilité VTT et endurance sur route. Chacun choisit sa variante et les résultats qu’il communique.

- **Accès** — Android et web · Espace de l’encadrant → Séances du club.
- **Interface** — L’encadrant donne un objectif commun, puis prépare une fiche par variante avec durée, matériel et point de retour. **Choisir ma séance** indique au participant ce qui sera partagé. Les mesures individuelles nécessitent un choix séparé.
- **À vérifier** — Un membre participe en gardant ses données privées. L’encadrant voit la variante choisie et la participation, sans recevoir fréquence cardiaque, puissance, ressenti ou trace privée.

#### 49.11 · Défis coopératifs

Rassembler les contributions volontaires autour d’un objectif de saison, par exemple reconnaître vingt liaisons cyclables ou visiter les cols d’un massif. Prévoir des objectifs propres à chaque pratique, sans palmarès de vitesse sur route.

- **Accès** — Android et web · Club → Défis. Profil → Badges.
- **Interface** — Afficher une progression commune et la prochaine contribution possible, par exemple « 12 liaisons reconnues sur 20 ». **Proposer ma contribution** présente les données utiles et le résultat prévisible sur le total avant validation.
- **À vérifier** — Deux membres envoient la même liaison. Le club voit une découverte unique. Les deux contributions peuvent être reconnues sans publier l’itinéraire privé ni classer les membres par vitesse.

#### 49.12 · Récit de saison

Réunir cartes, photos, étapes marquantes et accomplissements dans un livre ou un film. Recueillir séparément les accords sur chaque photo, trace et crédit. Vérifier les choix avant chaque nouvel export et rappeler les limites du retrait pour les fichiers déjà diffusés.

- **Accès** — Android et web · Souvenirs → Film souvenir et bilan de saison.
- **Interface** — Un sélecteur d’édition ouvre les chapitres, puis les médias, crédits et traces séparément. **Prévisualiser le montage** reconstruit l’aperçu avec les accords actuels. Indiquer l’audience et le format du livre ou du film avant export.
- **À vérifier** — Retirer une autorisation entre aperçu et export. Refaire le contrôle, enlever le contenu et demander une nouvelle validation. Indiquer que les fichiers déjà distribués restent hors du contrôle de l’application.

**Essai décisif.** Suivre la même séance avec et sans capteur, couper la connexion Bluetooth, puis importer le fichier du compteur. Retrouver une seule séance, les lacunes visibles et les bons kilomètres d’entretien. Vérifier qu’une activité intérieure ne colore aucune route. Mesurer combien de participants reprennent une séance la semaine suivante.

[Retour au sommaire](#sommaire)

## 50 · Le grand voyage

[A. Construire un séjour à la carte](#a--construire-un-séjour-à-la-carte) · [B. Voyager avec des sacoches](#b--voyager-avec-des-sacoches) · [C. Tenir les horaires et garder le contact](#c--tenir-les-horaires-et-garder-le-contact) · [D. Régler les comptes et repartir](#d--régler-les-comptes-et-repartir)

*Deux cyclistes partent cinq jours avec des sacoches. Des amis les rejoignent le samedi au déjeuner et repartent le dimanche matin. Un groupe moto retrouve tout le monde au gîte. Une seule personne réserve le dîner et chacun retrouve sa part.*

### Mise en œuvre de la septième mise à jour

**Périmètre.** Les douze fonctions 50.1 à 50.12 sont intégrées au code local. Sur Android et dans l’espace membre web, la fiche du voyage conserve le programme par date, les étapes et les chambres. **Le grand voyage** ajoute les choix de chacun et le suivi des prestations. Le dossier hors connexion est sur Android. La page du proche s’ouvre dans un navigateur sans compte. Les réservations, les modifications de billets et les paiements auprès des prestataires restent à effectuer en dehors de HollyBike.

**Essai sur un week-end.** Créer les journées du samedi et du dimanche puis un repas, une nuitée et le déjeuner du lendemain. Donner huit places à la nuitée. Inscrire six personnes pour tout le séjour puis deux personnes qui repartent le dimanche matin. Vérifier les huit dîners et huit nuitées du samedi et les six déjeuners du dimanche. Ajouter un neuvième voyageur en attente d’un lit. Libérer une place et vérifier qu’un refus n’annule aucun repas. Fermer puis rouvrir le dossier d’un invité en mode avion. Ajouter une dépense sur le dîner, faire confirmer un envoi partiel, déplacer l’étape et saisir une facture tardive. Contrôler que les parts et les règlements validés restent intacts.

#### Préparer un séjour commun avec des dates de présence différentes

| Repère | Ce que l’on peut faire | Règles et limites observables |
| --- | --- | --- |
| 50.1 | **Préparer les journées → Répartir sur plusieurs jours**. Choisir la trace, le temps journalier, la charge et l’autonomie. Ajuster le kilomètre d’une halte dans la liste et recalculer. La carte et le détail de chaque journée montrent le nouveau découpage. | Le calcul accepte une ligne continue et jusqu’à 60 journées. Il estime une durée selon la pratique, tient compte de la montée et du poids à vélo, et indique les dépassements. Si une altitude manque, la montée reste inconnue. Un essai solo utilise un GPX ou une trace autorisée, sans ouvrir de réservation. Seule l’organisation enregistre le découpage du groupe. Les repas et nuits à vérifier apparaissent avant validation. |
| 50.2 | Dans **Ma journée**, ouvrir **Choisir mes étapes** ou **Modifier ma participation**. On peut aussi passer par **Ma participation**. Indiquer où rejoindre et quitter le groupe, cocher les trajets, repas, activités et nuits souhaités, puis vérifier le récapitulatif. **Ma journée** reprend les horaires, le moyen de déplacement et les prestations retenues. | Une nuit qui se prolonge après le départ doit être retirée ou couverte en déplaçant la dernière étape. Les inscrits voient leurs propres réponses. L’organisation peut détailler les effectifs par prestation. Le jour garde son identifiant lorsque sa date change. Les horaires liés sont décalés avec lui. |
| 50.3 | **Réservations → Ajouter une prestation** ou **Depuis une réservation**. Choisir une capacité et une échéance facultatives. Ouvrir le détail des confirmations, options et demandes en attente. | Deux demandes simultanées pour le dernier lit donnent une confirmation et une attente. Une option réserve temporairement la place au premier membre en attente. Après un refus ou l’expiration, l’organisation peut **Proposer la place** au suivant. Une prestation occupée ne peut pas être supprimée. Les autres choix restent acquis. |

#### Répartir le matériel, prévoir les haltes et changer de transport

| Repère | Ce que l’on peut faire | Règles et limites observables |
| --- | --- | --- |
| 50.4 | **Matériel commun**. Créer une liste privée ou des lots partagés. Donner un nom, une quantité, une sacoche et, si connu, un poids unitaire. **Je le prends** affecte le lot au volontaire pour la journée. Reprendre une liste pour un autre jour. | Le poids des objets connus est multiplié par leur quantité. Les inconnues sont signalées à côté du total. La copie de la liste collective ne reprend aucun porteur. Si une personne quitte une journée, le matériel concerné revient à répartir, sans retirer les engagements maintenus pour les autres journées. |
| 50.5 | **Autonomie → Déclarer mon besoin**. Vérifier l’intervalle le plus long sans eau, alimentation, recharge ou essence par pratique. L’organisation situe les haltes et peut **Prévoir une alternative** en indiquant le kilomètre et la date de vérification. | Les intervalles sont calculés sur la distance roulée avec et sans repli. La valeur de groupe tient compte de la plus petite limite déclarée. Les besoins non renseignés restent visibles dans le décompte. Chacun peut retirer sa déclaration. Les informations du garage et les relevés de consommation demeurent privés. Les points sont renseignés par le groupe. |
| 50.6 | **Réservations → Ajouter une liaison**. Saisir un trajet en train, en bac, à pied ou un transfert de bagages avec heures locales, point de reprise et réservation collective. **Ajouter un hébergement** permet de comparer abri vélo, stationnement moto, recharge et arrivée tardive. | Les distances de chaque mode restent distinctes des kilomètres roulés. La comparaison d’hébergements ne réserve aucune place. Créer une prestation de nuitée pour compter les lits. Une information manquante reste **À confirmer**. Les données privées et les codes d’accès personnels sont à conserver dans le dossier du membre. |

#### Tenir les horaires et garder le contact

| Repère | Ce que l’on peut faire | Règles et limites observables |
| --- | --- | --- |
| 50.7 | **Horaires → Fixer une heure limite**. Partir d’un train ou d’un bac, modifier l’heure et la marge de sécurité. Retrouver la dernière heure de départ compatible et les horaires intermédiaires, pauses comprises. | La simulation utilise les décalages horaires saisis à chaque extrémité. Une marge négative signale le retard à rattraper. Jusqu’à deux autres liaisons de même type et destination sont proposées parmi celles du jour. Vérifier les réservations désignées. Aucun horaire du groupe ni billet n’est changé par la simulation. |
| 50.8 | Sur Android, **Ma journée → Mes documents** sépare **Pour moi** et **Pour le groupe**. Ajouter un billet, des coordonnées, une adresse ou une solution de repli. **Préparer mon dossier** actualise les pièces et le programme et utilise le téléchargement des cartes de la journée. | Les pièces peuvent être des notes courtes ou des fichiers PDF, JPEG ou PNG de 3 Mo maximum. Seule l’organisation peut publier un document commun. La date, la taille et la disponibilité de chaque pièce restent visibles. En cas de coupure, la copie précédente reste lisible. Les copies locales appartiennent à la session. Un retrait à distance ne peut prendre effet que lorsque les droits sont à nouveau vérifiés avec le réseau. |
| 50.9 | **Prévenir un proche → Voir comme mon proche**. Vérifier le nom de l’étape, l’arrivée estimée et l’échéance. Créer puis transmettre le lien. **Modifier l’estimation**, **Confirmer mon arrivée** ou **Révoquer le lien** restent des actions explicites. | Toute personne disposant du lien peut consulter la page jusqu’à sa révocation ou son expiration, dans les 30 jours au maximum. Aucun compte n’est demandé au destinataire. Une position est un point fourni volontairement, sans suivi continu. L’heure de dernière actualisation est visible. La confirmation efface la position. La perte du réseau ne vaut jamais confirmation. |

#### Régler les comptes et préparer une autre édition

| Repère | Ce que l’on peut faire | Règles et limites observables |
| --- | --- | --- |
| 50.10 | Depuis **Ajouter une dépense**, choisir la **Prestation** du jour. Vérifier le payeur et la liste proposée, retirer une personne absente ou ajouter une personne de dernière minute. Contrôler les parts individuelles, égales ou sur mesure avant enregistrement. | Seules les confirmations sont proposées. Le choix final est figé en centimes. Pour 10,01 € à trois, deux personnes doivent 3,34 € et la troisième 3,33 €. La date du voyage, une nouvelle présence ou un désistement ne répartissent jamais à nouveau une addition enregistrée. |
| 50.11 | **Groupe → Mes remboursements**. Lire le solde et les montants à envoyer ou à recevoir. Après un paiement effectué par ailleurs, **Déclarer un envoi** en précisant sa date et son montant. Le destinataire confirme la réception. | Sur 60 € dus, déclarer 25 € laisse 35 € à envoyer. Tant que le destinataire ne confirme pas, le solde est de 60 €. Après confirmation, il passe à 35 €. Une erreur de déclaration peut être annulée avant réception. Une facture ultérieure modifie le calcul des soldes sans effacer le mouvement reçu. HollyBike ne déclenche aucun virement. |
| 50.12 | Dans un voyage terminé, **Réutiliser → Créer un modèle de voyage** présente les jours relatifs, étapes, horaires et prestataires. Vérifier le nombre de points de terrain à revoir puis choisir une nouvelle date de départ et créer le brouillon. | L’organisation retrouve des étapes renommées, les liaisons et les fournisseurs à revoir. Les constats ouverts situés sur des étapes communes conservent uniquement leur catégorie et leur emplacement, avec un rappel de vérification. Noms des voyageurs, choix de présence, affectations, textes libres, médias, réservations, dossiers, liens et règlements sont exclus. L’édition d’origine reste intacte. |

**Mode d’emploi.** Les [articles du voyage Android](../packages/frontend/src/guide/grandTripTopics.ts), [du dossier et des remboursements](../packages/frontend/src/guide/voyageTopics.ts) et [du voyage sur le web](../packages/frontend/src/guide/travelTopics.ts) reprennent les libellés des écrans avec des données fictives. Les [contrats de l’API et les tests](developpement.md#le-grand-voyage) détaillent le stockage et les vérifications à refaire avant un départ.

**Déplacer ou supprimer une journée.** Pour changer de date, modifier la journée existante afin de garder les participations et les documents associés. Avant une suppression définitive, prévenir le groupe et demander à chacun de conserver ses billets ailleurs. Confirmer la suppression retire les données de la journée, y compris les documents privés et partagés, et révoque les liens des proches. Les dépenses et les règlements restent inscrits dans les comptes. Les réservations externes doivent être annulées séparément.

**Contrôles locaux de cette version.** L’analyse Flutter, les 1 127 tests de l’application, la compilation Android de débogage et les tests unitaires natifs passent. Sur Java 21 et PostgreSQL 18, les 22 tests ciblés de l’API couvrent notamment les effectifs du week-end, la concurrence pour le dernier lit, le refus d’une suppression non confirmée, la confidentialité des pièces, l’expiration des liens et les factures tardives. Les 64 tests web, le lint et la compilation passent. Le guide compte 23 nouveaux articles et six articles adaptés. Dans Chrome, avec des données fictives et une API simulée, les 57 illustrations et leurs 123 repères ont été vérifiés à 390 et 1 440 pixels de large, y compris au zoom.

**Essai sur appareil à compléter.** Les tests Flutter simulent la perte du réseau et le changement de compte. Aucun appareil Android ni émulateur accéléré n’était disponible. Vérifier sur téléphone la lecture d’un billet PDF de plusieurs pages, le retour en mode avion après fermeture de l’application et le retrait effectif d’un document à la reconnexion.

### Écran de référence · Samedi au gîte

| Zone | Participant | Organisateur |
|---|---|---|
| Date sélectionnée | « Samedi · Je rejoins le groupe à midi » | Personnes attendues par étape et variations depuis la dernière modification. |
| Programme | Étapes personnelles, heure, moyen de déplacement et accès au guidage | Journée complète et conflits de réservation. |
| Repas et chambre | « Dîner confirmé · 1 nuit » | « Dîner 8 sur 10 · Couchages 8 sur 8 ». Le détail s’ouvre par prestation. |
| Bas de fiche | « Modifier ma participation » et lien privé vers les remboursements | « Vérifier les réservations », puis accès aux dépenses de la journée. |

**Continuité.** Le [voyage Android](../packages/app/lib/event/trip/trip_page.dart) et le [voyage web](../packages/frontend/src/club/Trip.tsx) conservent la journée sélectionnée quand on consulte [les dépenses](../packages/frontend/src/events/EventExpense.tsx). La [fiche web existante](../packages/frontend/src/events/EventDetail.tsx) propose le voyage aux inscrits sur plusieurs jours. Pour une préparation solo ou un aperçu avant inscription, n’exposer que l’itinéraire autorisé. Les réservations personnelles restent dans le dossier du participant.

### A · Construire un séjour à la carte

#### 50.1 · Découpage en journées

Transformer une longue trace en étapes selon le temps disponible, les montées, le chargement, l’autonomie et les nuits prévues. Déplacer une halte et visualiser l’effet sur les jours suivants.

- **Accès** — Android et web · Voyage → Préparer les journées.
- **Interface** — Afficher la trace longue en tête et une ligne par journée avec distance, dénivelé, durée et lieu de nuit. **Répartir sur plusieurs jours** propose un découpage modifiable en déplaçant une halte sur la carte ou en choisissant une étape dans la liste.
- **À vérifier** — Déplacer un hébergement réservé. Présenter les conséquences sur les dates et les repas avant validation. Les références aux journées sont conservées même après changement de date.

#### 50.2 · Participation partielle

Choisir son arrêt d’arrivée et de départ puis confirmer chaque repas, nuit et activité. Afficher un programme personnel et les effectifs par tronçon pour l’organisateur.

- **Accès** — Android et web membre · Voyage → Ma participation.
- **Interface** — Une frise montre où rejoindre et quitter le groupe. **Choisir mes étapes** permet de confirmer séparément trajets, repas et nuits. Résumer « Du samedi midi au dimanche matin · 2 repas · 1 nuit » avant envoi.
- **À vérifier** — Choisir un coucher après le départ prévu du membre. Expliquer le conflit et proposer de corriger les bornes ou la nuitée. Au retour, retrouver les effectifs par prestation et le programme personnel.

#### 50.3 · Quotas par prestation

Gérer séparément places sur les parcours, lits, couverts et traversées. Proposer une liste d’attente ciblée, une date limite et une substitution sans perdre les autres réservations.

- **Accès** — Web bureau et Android organisateur · Voyage → Réservations.
- **Interface** — Montrer par prestation la capacité, les places confirmées, les options et l’attente. **Proposer la place** permet de vérifier le premier membre compatible et la date limite. L’invité voit l’effet d’un refus sur cette seule prestation.
- **À vérifier** — Simuler deux confirmations pour le dernier lit. L’une aboutit, l’autre garde une possibilité d’attente. La réservation du repas et les autres étapes restent inchangées.

### B · Voyager avec des sacoches

#### 50.4 · Bagages et matériel commun

Composer des listes réutilisables, répartir tente, outils et chargeurs entre volontaires, estimer le poids par personne et repérer le matériel à réaffecter si quelqu’un se désiste.

- **Accès** — Android et web · Voyage → Matériel commun.
- **Interface** — Grouper le matériel par sacoche ou porteur. **Je le prends** affiche le poids ajouté et fait passer l’objet de « À répartir » à « Attribué ». Prévoir les quantités multiples et les objets sans poids connu. La liste personnelle reste privée.
- **À vérifier** — Lorsqu’un membre quitte une journée, remettre ses objets communs à répartir uniquement sur les jours concernés. Un poids manquant est signalé dans le total au lieu d’être compté comme nul.

#### 50.5 · Carnet d’autonomie

Visualiser par journée les distances sans eau, alimentation, recharge ou carburant. Renseigner volontairement ses besoins, repérer les inconnues et préparer un arrêt de repli pour chaque groupe.

- **Accès** — Android et web · Fiche du jour → Autonomie.
- **Interface** — Une frise par activité situe eau, alimentation, recharge ou essence entre les étapes avec la plus longue distance sans solution. **Prévoir une alternative** compare les haltes et leur date de vérification. Chacun choisit les besoins qu’il déclare.
- **À vérifier** — Si une personne ne renseigne aucune autonomie, préciser combien de déclarations manquent. Un responsable voit le besoin à traiter sans accéder aux historiques individuels du garage.

#### 50.6 · Nuits et étapes multimodales

Comparer les hébergements selon abri vélo, stationnement moto, recharge ou accès tardif. Intégrer train, bac, transfert de bagages et liaison à pied au programme sans les compter comme kilomètres roulés.

- **Accès** — Android et web · Voyage → Réservations et liaisons.
- **Interface** — **Ajouter une liaison** permet de choisir train, bac, marche ou transfert des bagages. Une ligne distincte associe horaires, point de reprise et réservation éventuelle. La nuit suivante indique stationnement, accès tardif ou recharge connus.
- **À vérifier** — Combiner vélo, train et marche, puis afficher les totaux de journée. Séparer chaque mode et vérifier le compteur du vélo. Un service d’hébergement non renseigné est indiqué « À confirmer ».

### C · Tenir les horaires et garder le contact

#### 50.7 · Calcul à rebours

Partir de l’heure limite d’un ferry ou d’un train et remonter chaque pause jusqu’au départ. Si la marge se réduit, comparer deux solutions de remplacement et signaler les réservations touchées.

- **Accès** — Android et web · Fiche du jour → Horaires.
- **Interface** — **Fixer une heure limite** place le train ou le ferry en bout de frise. Remonter les étapes avec l’heure de départ au plus tard, la marge et les pauses. Une marge négative ouvre une comparaison de deux plans si disponibles.
- **À vérifier** — Avancer un ferry traversant un fuseau horaire. Montrer les dates et heures locales des deux ports. Les réservations à revoir sont nommées. Une simulation ne modifie aucun billet ni rendez-vous.

#### 50.8 · Dossier de voyage hors connexion

Télécharger par personne billets, coordonnées des prestataires, adresses, parcours et solutions de repli. Distinguer document personnel et document collectif et indiquer les pièces à actualiser.

- **Accès** — Android · Voyage → Télécharger la journée → Mes documents.
- **Interface** — Séparer « Pour moi » et « Pour le groupe ». Pour chaque pièce, afficher type, date, taille et disponibilité locale. **Préparer mon dossier** résume les éléments à actualiser et préserve la dernière copie exploitable lors d’une coupure.
- **À vérifier** — Ouvrir en mode avion puis changer de compte. Les documents du premier compte doivent être inaccessibles. Expliquer la limite de révocation hors réseau et contrôler les droits dès la reconnexion.

#### 50.9 · Lien pour un proche

Partager une étape, une arrivée estimée et une confirmation de retour. La position reste facultative, la date de dernière mise à jour visible et le lien révocable avec expiration automatique.

- **Accès** — Android et web membre · Ma journée → Prévenir un proche. Web · Page privée du destinataire.
- **Interface** — Choisir l’étape, l’échéance et les informations visibles. **Voir comme mon proche** présente une estimation d’arrivée sans position par défaut. Après création du lien, afficher « Confirmer mon arrivée » et « Révoquer le lien ».
- **À vérifier** — Ouvrir un lien révoqué puis un lien expiré. N’afficher aucune dernière position. Sans actualisation, le destinataire voit l’ancienneté de la donnée. Une perte de réseau ne vaut jamais confirmation d’arrivée.

### D · Régler les comptes et repartir

#### 50.10 · Répartition selon les présences

Proposer les bénéficiaires d’une dépense d’après la prestation choisie, permettre une correction avant validation et conserver les répartitions déjà confirmées.

- **Accès** — Android et web · Dépenses → Ajouter une dépense → Prestation.
- **Interface** — Après sélection du repas ou de la nuit, afficher les convives proposés, le payeur et la part de chacun. **Vérifier la répartition** montre le total, les écarts et les arrondis avant enregistrement. Permettre une correction individuelle.
- **À vérifier** — Ajouter une personne le lendemain de la validation. Le reçu déjà réparti garde ses bénéficiaires et ses centimes. Toute correction ultérieure affiche explicitement les personnes concernées.

#### 50.11 · Règlements suivis

Distinguer montant suggéré, envoyé, reçu et restant dû. Gérer les acomptes, remboursements partiels et factures tardives. Les paiements se font en dehors de HollyBike.

- **Accès** — Android et web · Groupe → Mes remboursements.
- **Interface** — Afficher le solde personnel puis chaque règlement « À envoyer », « Envoyé », « Reçu » ou « Partiel ». **Déclarer un envoi** demande date et montant. Le destinataire confirme séparément la réception. Préciser qu’aucun virement n’est exécuté ici.
- **À vérifier** — Sur 60 € dus, déclarer 25 € envoyés. Avant réception, distinguer les 25 € en attente. Après confirmation, afficher 35 € restants. Une nouvelle facture ne modifie pas le versement reçu.

#### 50.12 · Voyage réutilisable

Transformer le séjour en modèle avec étapes, horaires relatifs, prestataires et notes de terrain à vérifier. Exclure les noms, affectations, documents privés, réservations, liens de suivi et règlements de l’édition précédente.

- **Accès** — Android et web · Archives → Voyage terminé → Réutiliser.
- **Interface** — **Créer un modèle de voyage** présente les journées en dates relatives, variantes et prestataires avec les vérifications à reprendre. Un aperçu récapitule les données exclues. Après choix des dates, ouvrir un nouveau brouillon privé.
- **À vérifier** — Rouvrir le modèle depuis un autre compte organisateur autorisé. Aucun nom, document, montant réglé, affectation ou lien de proche n’est repris. La modification du brouillon laisse le séjour d’origine intact.

**Essai décisif.** Pour six personnes présentes tout le week-end et deux invités du samedi midi au dimanche matin, vérifier huit dîners et huit nuitées le samedi, puis six déjeuners le dimanche. Après un premier règlement, déplacer une étape et ajouter une facture. Aucun centime déjà reçu ne doit disparaître. Mesurer les corrections manuelles de réservation et le délai de clôture des comptes.

[Retour au sommaire](#sommaire)

## Le tri des 43 premières idées

| Décision | Idées d’origine | Conséquence |
|---|---|---|
| Garder les acquis | 1 à 12, 14 à 18, 20, 22, 24 | L’audit recense déjà des fonctions sur ces sujets. Conserver les parcours moto qui fonctionnent. Étendre uniquement les parties qui servent un nouvel usage, par exemple le guidage à vélo ou le recalcul hors connexion. |
| Réunir les cinq ajouts récents | 19, 28, 13, 30, 29 | Les messages, l’appel, l’assistance, le plan B et la prolongation alimentent la fiche 45.1. Une prolongation ne renouvelle jamais l’accord de partage GPS. |
| Faciliter l’entrée au club | 21, 31, 32, 33, 36, 40, 43 | La difficulté est décrite en 44.11. Le parcours du premier lien jusqu’à l’adhésion se poursuit en 46. |
| Protéger les longues sorties | 39 | Le journal continu 47.7 et la reprise 47.8 peuvent avancer indépendamment du moteur de guidage hors connexion. |
| Faire vivre les parcours | 25, 26, 41, 42 | La découverte, l’heure de retour, la reconnaissance et le bilan deviennent un même cycle en 48. |
| Suivre sa saison | 23, 37 | Le suivi réel des consommations et le choix des contenus du film rejoignent 49.9 et 49.12. |
| Préparer un séjour complet | 27, 34, 35, 38 | Le partage temporaire, la présence par étape, les horaires et les remboursements rejoignent le voyage 50. |

**Ce que je garderais pour plus tard.** Une application iOS native si les membres du portail 46 ont besoin du guidage enregistré sur iPhone. Un service de réservation et de paiement intégré si le suivi des règlements laisse encore trop de travail au bureau. La synchronisation directe avec les fabricants de compteurs après les premiers essais d’échange de fichiers. Ces trois investissements dépendent d’usages encore à mesurer.

## Les quatre essais vélo à lancer ensemble

Préparer quatre traces connues avec des pratiquants et conserver une sortie moto de référence. Commencer **44.1 à 44.3** avec ces cinq essais. Utiliser un GPX déjà reconnu par chaque groupe permet d’évaluer le suivi, l’enregistrement et le carnet pendant que l’équipe vérifie le calcul cyclable 44.4. Rejouer les mêmes traces à chaque extension.

| Public | Premier essai sur trace connue | Ce qui doit ensuite faire la différence |
|---|---|---|
| Balade en club, route, VTC et vélo à assistance électrique (VAE) | Deux rythmes sur une voie verte, une vraie pause puis une montée lente. Vérifier l’heure estimée et le temps en mouvement. | Au sommet, le groupe sait qui attendre. Le VAE a une estimation de retour et une recharge de repli. |
| Gravel et VTT, avec ou sans assistance | Enchaîner route, piste et vélo poussé. Vérifier les bifurcations rapprochées et conserver la coupure d’un GPS masqué sous les arbres. | Le membre peut distinguer un passage technique, un portage et une portion encore inconnue, puis s’orienter hors réseau. |
| Cyclotourisme et voyage avec sacoches | Enchaîner deux journées téléchargées, reprendre après une nuit et retrouver le bon vélo avec son chargement. | Répartir les bagages, repérer une étape trop longue sans eau et modifier une nuit sans refaire tout le séjour. |
| Vélo sportif et entraînement | Refaire une montée sur route à deux allures et séparer le temps d’effort de la pause au sommet. | Rejouer une séance avec ou sans capteurs, sans double activité après import et sans exposer de mesure privée au club. |

**Décision à l’issue du premier lot.** Vérifier que chacun a pu terminer une sortie et la retrouver sous la bonne activité. Tester ensuite la même moto et le même compte avec et sans réseau. Corriger toute confusion d’itinéraire, de compteur ou de droits avant d’ouvrir les sorties à plusieurs pratiques. Demander à chaque groupe quelle manipulation l’a obligé à ouvrir une autre application. Cette réponse départagera les lots suivants.

## Contrôles avant livraison

Ces contrôles sont à effectuer sur les écrans implémentés. Les exemples ci-dessus décrivent des résultats attendus. Ils ne constituent pas une validation du rendu de l’application.

### Matrice visuelle et fonctionnelle

| Contexte | Essai à réaliser | Résultat requis |
|---|---|---|
| Android compact et large | Essayer les largeurs de référence de 320, 360 et 412 pixels logiques, portrait et paysage, texte normal puis à 200 %, clavier ouvert et fermé. | Le geste principal reste atteignable, aucun montant ou horaire critique n’est coupé. La barre de reprise, le bouton flottant et le clavier laissent le dernier élément accessible. |
| Web membre et bureau | Vérifier les vues téléphone, tablette et ordinateur, notamment de part et d’autre des seuils de 46, 48 et 68 rem. Essayer à 200 % de zoom. | Aucune action perdue en passant du tableau à la fiche. Le contenu principal défile dans une seule zone. Carte et formulaire retrouvent la sélection. |
| Modes et identité | Ouvrir en Clair, Sombre puis Système. Modifier la préférence de l’appareil avec un panneau ouvert, recharger puis changer de club. Essayer un nom très long et deux couleurs proches. | Aucun éclair de l’ancien thème. Libellés, focus et tracés restent reconnaissables. La structure ne change pas avec l’identité du club. |
| Accessibilité | Naviguer exclusivement au clavier sur le web et avec TalkBack sur Android. Activer les animations réduites. Refaire une sélection sans glisser ni utiliser la couleur. | Le titre, la sélection, la valeur et l’état sont annoncés. Le focus revient à l’élément d’origine. La liste donne accès aux mêmes décisions que la carte. |
| Guidage et Android Auto | En simulation puis sur matériel compatible, vérifier navigation, intercom, carte masquée, coupure de projection, écran éteint et retour. Simuler une montée lente, un arrêt puis un GPS perdu. | La manœuvre reste prioritaire. Pas de nouveau formulaire en mouvement. Une déconnexion ne déclenche aucun nouveau partage, enregistrement ou changement de trajet. |
| Réseau et versions | Couper la connexion avant l’envoi, après réception serveur et pendant le téléchargement. Rouvrir l’application, revenir en ligne et comparer deux versions concurrentes. | Pas de doublon, de perte de copie utilisable ni de confirmation erronée. La version et la date du contenu consulté restent visibles. |
| Droits | Rejouer les liens comme visiteur, invité, membre, responsable de groupe, organisateur et administrateur. Retirer un droit en cours de consultation puis changer de compte. | Les menus, la fiche et le contrôle serveur donnent une réponse cohérente. Aucun contenu privé du premier compte n’est accessible au suivant. |
| Régression moto et vélo | Reprendre une sortie moto existante, ouvrir le même compte à vélo puis revenir à moto. Vérifier les cartes, alertes, dépenses, totaux et entretien. | Les données restent associées à la bonne activité. Les anciens raccourcis et les libellés familiers de la moto restent disponibles. |

### Pièces à réunir par lot

1. **Avant développement**, repérer le numéro, le rôle et la phase de sortie. Relever l’écran existant, le geste actuel et le composant à reprendre. Décrire ce qui disparaît ou se déplace si une nouvelle action arrive.
2. **Pendant la conception**, préparer un exemple nominal et un exemple dégradé par fonction avec des données fictives. Pour chaque lot, vérifier une vue compacte et une vue large sur les plateformes concernées. Nommer la décision qui reste possible sans GPS ou sans réseau.
3. **Après développement**, exécuter le test « À vérifier » de chaque fiche, les tests ciblés des composants concernés puis l’essai décisif de la mise à jour. Pour chaque échec, conserver le numéro, la plateforme, la taille et la situation nécessaire pour le reproduire.
4. **Avant publication**, joindre les captures réelles en clair et sombre, le contrôle d’accessibilité et le résultat des scénarios de reprise. Mettre à jour le [guide public](../packages/frontend/src/guide/) avec les libellés définitifs et ses captures annotées. Vérifier le téléphone, l’ordinateur, le zoom et la position des repères. Documenter les limites matérielles ou les contrôles encore manquants.

### Modèle pour toute fonction ajoutée à cette feuille de route

Conserver le prochain identifiant disponible et rattacher l’idée à un objectif utilisateur. Renseigner les cinq éléments suivants avant de la considérer comme spécifiée.

- **Objectif** — situation de départ, personne concernée et résultat observable.
- **Accès** — plateforme, rôle, écran parent, chemins secondaires et destination de retour.
- **Interface** — composant Virage à prolonger, information prioritaire, action explicitement nommée, retour après réussite et adaptation au petit écran.
- **Cas limites** — état vide, erreur, refus de droit, hors connexion ou concurrence selon le besoin. Préciser les données qui restent locales ou privées.
- **À vérifier** — une situation reproductible, le résultat visible attendu et la fonctionnalité existante à préserver.
