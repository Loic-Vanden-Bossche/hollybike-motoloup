# HollyBike · Les sept prochaines grandes mises à jour

Proposition du 29 décembre 2026, fondée sur le code local `d4b12615`. Les numéros 44 à 50 prolongent les [idées 1 à 9](idees-produit.md), les [idées 10 à 27](mdr.md) et l’[audit 28 à 43](audit-fonctionnel.md). Ils restent stables si l’ordre change. Chaque fonction a son propre repère, par exemple **44.3**. Aucune date de sortie n’est engagée.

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

**Première décision recommandée** — commencer par 44.1 à 44.3 et les [quatre essais vélo](#les-quatre-essais-vélo-à-lancer-ensemble). En parallèle, vérifier sur une petite zone que le calcul cyclable 44.4 et le recalcul hors connexion 47.2 respectent les mêmes accès. Cette vérification conditionne le choix du moteur d’itinéraire.

## 44 · À moto et à vélo

*Samedi, Léa roule à moto. Dimanche, elle charge un GPX gravel, grimpe lentement, pousse son vélo sur 200 m puis retrouve son groupe. Sa sortie compte pour le vélo et sa prochaine révision moto reste inchangée.*

Le [calcul de route](../packages/backend/src/main/kotlin/hollybike/api/services/roadbook/IgnRoadbook.kt) utilise le profil voiture. Les [horaires d’un GPX sans temps de passage](../packages/app/lib/journey/navigation/guide_conditions.dart) reposent sur 50 km/h. Le [bilan solo](../packages/app/lib/solo/solo_report.dart) peut compter une minute sous 5,4 km/h comme une pause. Un [trajet sans véhicule précisé](../packages/backend/src/main/kotlin/hollybike/api/services/rider/RiderStore.kt) peut aussi être attribué à la moto active.

**A · Rouler et enregistrer dès le premier essai**

- **44.1 · Profil par activité.** Le club ou le membre en solo choisit la pratique par parcours. À moto ou à vélo, chacun renseigne sa monture et son chargement. L’assistance électrique peut s’ajouter à tout profil vélo, de la balade sur voie verte à la route sportive, au VTC, au gravel ou au VTT.
- **44.2 · Suivi d’un GPX vélo.** Importer un parcours, consulter son relief, le télécharger et le suivre avec une estimation d’arrivée adaptée. En dehors de la trace, conserver le tracé si aucun calcul cyclable n’est disponible. Indiquer quand les accès restent à vérifier.
- **44.3 · Carnets et garages séparés.** Enregistrer l’activité et la monture dès le départ, même hors réseau ou avec un vélo loué. Distinguer progression lente, arrêt et perte GPS dans le bilan. Isoler kilomètres, dépenses et entretien. Préserver l’historique moto et permettre une correction explicite.

**B · Trouver une route adaptée**

- **44.4 · Calcul cyclable de bout en bout.** Tenir compte des accès, pistes, sens autorisés, escaliers, revêtements et pentes connus. Utiliser le même profil pour une boucle, un détour, un plan B et un retour au tracé. Exclure tout repli automatique sur un calcul voiture.
- **44.5 · Route, VTC et voie verte.** Comparer trois propositions selon le temps, le dénivelé et la part d’aménagements cyclables renseignée. Montrer les coupures de piste et les portions où les données manquent.
- **44.6 · Gravel et VTT.** Choisir la proportion de pistes et la difficulté technique souhaitées. Visualiser les changements de sol, passages à pied, obstacles signalés et échappatoires. Distinguer une difficulté évaluée d’une portion inconnue.

**C · Adapter le guidage au terrain**

- **44.7 · Compteur vélo.** Afficher la prochaine bifurcation, la pente, les mètres de montée restants et la prochaine pause. Proposer une vue balade, une vue sportive et des indications vocales ou vibrantes adaptées à l’allure.
- **44.8 · Vélo poussé et portage.** Identifier les portions où l’on marche ou porte le vélo. Permettre de les corriger au bilan et de les signaler pour la prochaine sortie. Garder les commandes complexes verrouillées tant que l’arrêt réel reste incertain.
- **44.9 · Assistance électrique.** Estimer une plage d’autonomie selon la batterie déclarée, le relief, la charge et l’assistance choisie. Prévoir une marge de retour et proposer un raccourci ou une recharge signalée.

**D · Préparer la sortie à la façon d’un cycliste**

- **44.10 · Carte de ravitaillement.** Remplacer les suggestions de stations-service à vélo par les fontaines, pompes, ateliers, abris, stationnements et prises signalées. Afficher la dernière vérification et une alternative.
- **44.11 · Difficulté lisible.** Résumer la plus longue montée, les passages techniques, la distance entre deux points d’eau et le temps de roulage prévu. Séparer effort physique et difficulté de pilotage.
- **44.12 · Club à plusieurs pratiques.** Autoriser plusieurs sections dans la même association avec calendrier filtrable, responsables, vocabulaire et matériel conseillé propres à chacune. Le membre choisit les sections dont il reçoit les annonces.

**Essai décisif.** Faire essayer le premier lot aux quatre publics détaillés en fin de document avec leurs propres GPX. Rejouer une montée à 4 km/h, une vraie pause, une perte GPS et une synchronisation après changement de véhicule. Vérifier le temps en mouvement et l’absence de kilomètres vélo sur la moto. Avant d’ouvrir le calcul automatique, vérifier des parcours témoins avec voie verte, accès interdit, escalier, portion non renseignée et détour.

## 45 · Le groupe au guidon

*Douze motos partent de Grenoble et huit de Chambéry. Le col ferme. Les deux ouvreurs changent d’approche et gardent le même déjeuner à midi.*

Aujourd’hui, [Android Auto](android-auto.md) affiche les pilotes qui partagent leur position et permet cinq signaux. Le [plan B](../packages/frontend/src/guide/groupTopics.ts) concerne une étape. Il reste à coordonner plusieurs itinéraires et à donner à chacun la bonne consigne.

**A · Réussir le prochain départ**

- **45.1 · Fiche de regroupement.** Réunir dernière consigne, heure de départ, fin prévue après prolongation, trajet retenu, présences reçues, personnes attendues et demandes d’aide ouvertes. Chaque rôle voit ce qui le concerne.
- **45.2 · Changement au guidon.** À l’arrêt, afficher sur Android Auto la différence entre les deux parcours, confirmer la bonne version et lancer le guidage. Le téléphone reprend le même choix après déconnexion.
- **45.3 · Feu vert du serre-file.** Le serre-file signale « Mon groupe est prêt » ou ce qui bloque. Un changement de parcours ou d’effectif rouvre la vérification. L’ouvreur décide du départ.

**B · Faire converger plusieurs groupes**

- **45.4 · Départs multiples.** Dessiner plusieurs routes d’approche avec des heures distinctes, un lieu commun et une étape partagée après la jonction. Deux groupes de même allure peuvent partir de villes différentes.
- **45.5 · Rendez-vous ajustable.** Estimer une plage d’arrivée par groupe depuis le dernier pointage ou une heure déclarée. Si les plages divergent, proposer deux lieux de rencontre accessibles aux deux groupes.
- **45.6 · Changement de groupe.** À la pause, transférer un cycliste ou un binôme moto après accord. Mettre à jour les deux appels et les futures consignes. Conserver les destinataires initiaux des positions transmises pour un incident.

**C · Réagir aux imprévus**

- **45.7 · Détachement temporaire.** Créer un petit groupe pour la station ou une panne, désigner qui accompagne, fixer le point de retour et réunir les effectifs à l’arrivée.
- **45.8 · Relève de l’ouvreur.** Transmettre au remplaçant le tronçon à guider, les confirmations manquantes et les tâches ouvertes après acceptation explicite. Les droits temporaires expirent à la fin de la relève.
- **45.9 · Briefing dans le casque.** À l’arrêt, écouter un résumé des seules modifications depuis la dernière pause. Pendant le guidage, donner la priorité aux manœuvres et garder les décisions collectives pour l’arrêt suivant.

**D · Se retrouver malgré les différences de rythme**

- **45.10 · Montée à son rythme.** Fixer un regroupement au sommet ou après une difficulté. Donner une plage d’attente d’après les passages déclarés, avec possibilité de signaler une pause ou un retour sans partage GPS permanent.
- **45.11 · Boucles courtes et longues.** Préparer des embranchements et des jonctions pour les groupes de niveaux différents. Chacun choisit sa branche à l’arrêt et sait à quelle pause on l’attend.
- **45.12 · Journée commune moto et vélo.** Prévoir des tracés et des départs indépendants avec un repas partagé. Transmettre à la personne chargée du repas les effectifs et les retards de chaque section. Chaque groupe conserve son propre guidage et ses droits d’accès.

**Essai décisif.** Sur 20 motos et 23 personnes, faire changer de groupe un binôme, publier deux variantes et couper le réseau d’un téléphone. Retrouver 20 motos et 23 personnes au total avec les confirmations de la dernière version clairement identifiées. Comparer temps de regroupement et appels avec une pause habituelle. Vérifier les commandes sur un écran Android Auto physique.

Au déjeuner, ajouter un vélo classique et un vélo électrique chargé venant d’une même boucle. Ils reçoivent les mêmes consignes vélo, gardent leurs propres carnets et estimations et ne reçoivent aucun détour moto.

## 46 · Le club sans installation

*Camille reçoit un lien sur iPhone, vote pour dimanche et trouve une selle. Elle confirme sa présence depuis le navigateur. Le lendemain, l’horaire change dans son agenda.*

La [page d’invitation](../packages/frontend/src/page/Invite.tsx) renvoie encore vers Android. Le [site connecté](../packages/frontend/src/app.tsx) limite les membres ordinaires à leur compte. Le premier investissement porte sur l’accès des participants depuis le web.

**A · De l’invitation à une place confirmée**

- **46.1 · Invitation web complète.** Prévisualiser le club, rejoindre l’association ou se connecter, puis revenir à la sortie d’origine. Prévoir un parcours de récupération si le lien a expiré.
- **46.2 · Espace membre mobile.** Depuis le navigateur, consulter les prochaines sorties, s’inscrire, suivre la file d’attente, accepter une place libérée et lire les consignes ciblées.
- **46.3 · Pass découverte.** Un invité demande une place pour une sortie précise. Le responsable valide un accès temporaire, révocable et compté dans les quotas, sans annuaire, album ni positions du groupe.

**B · Choisir la bonne balade**

- **46.4 · Du vote à l’inscription.** Proposer une alerte si le choix du membre est publié. Conserver cette demande séparément des [réponses au sondage](../packages/backend/src/main/kotlin/hollybike/api/services/polls/PollStore.kt). L’inscription reste volontaire.
- **46.5 · Sélection personnalisée.** Croiser les critères de la fiche 44.11 avec les pratiques, plages horaires et préférences privées du membre. Proposer une alerte quand une balade compatible ouvre des places et expliquer les critères incertains.
- **46.6 · Bourse aux selles.** Rapprocher demandes et offres par secteur de départ, trajet retour et horaires. Proposer un échange privé, puis confirmer le binôme à deux avant d’actualiser les places.

**C · Donner envie de revenir**

- **46.7 · Agenda personnel synchronisé.** Fournir un abonnement privé révocable avec reports et annulations. Garder les alertes directes pour les modifications urgentes.
- **46.8 · Première sortie accompagnée.** Un bénévole se propose comme référent, partage un point de rencontre et accueille le nouveau au départ. Le membre peut changer de référent ou poursuivre seul.
- **46.9 · De l’essai à l’adhésion.** Après la sortie, proposer un retour privé, une autre date adaptée et une demande d’adhésion. Si le club l’accepte, rattacher la participation au même profil sans prendre une seconde place.

**D · Organiser la saison et les rencontres**

- **46.10 · Adhésions saisonnières.** Gérer sections, renouvellements, échéances, relances et export pour le bureau. Une cotisation arrivée à échéance laisse l’accès au compte et au carnet personnel.
- **46.11 · Rencontre interclubs.** Inviter une autre association, répartir les places par parcours et désigner des référents. Ne mettre en commun que le programme et les informations nécessaires aux participants autorisés.
- **46.12 · Rallye découverte.** Créer des étapes à énigmes, des points de passage par QR et des permanences de bénévoles. Une équipe peut arriver à vélo ou à moto par son tracé. Récompenser les découvertes et l’entraide, sans classement de vitesse.

**Essai décisif.** Faire accepter la dernière place simultanément sur Android et dans le navigateur. Une seule inscription doit aboutir. Révoquer un pass et vérifier les accès côté serveur. Mesurer la part des invitations ouvertes qui mènent à une première présence, puis à une deuxième sortie. Vérifier qu’aucun des deux clubs invités ne peut parcourir l’annuaire de l’autre.

## 47 · Les cols hors réseau

*À la sortie d’un tunnel, le pilote manque une bifurcation. Sans réseau, il rejoint la prochaine pause par une route calculée sur son téléphone. Au retour, il retrouve une seule balade dans son carnet.*

Le guidage suit déjà une étape téléchargée. Le [détour vers une station](android-auto.md#prévoir-une-pause-essence) nécessite le réseau. Le journal est limité à 16 000 points sur [Android](../packages/app/lib/offline/recording.dart) et dans [l’API](../packages/backend/src/main/kotlin/hollybike/api/services/OfflineRecording.kt).

**A · Retrouver sa route en mode avion**

- **47.1 · Zone de secours téléchargeable.** Inclure autour de la route principale et des variantes les routes, les sens de circulation et les restrictions nécessaires au calcul. Choisir la largeur de la zone selon l’espace disponible.
- **47.2 · Recalcul embarqué.** Attendre une position fiable et calculer un retour au tracé selon l’activité. À l’arrêt, comparer un raccourci vers le regroupement en indiquant les étapes sautées. Transmettre les manœuvres au téléphone et à Android Auto pour la moto.
- **47.3 · Vérification avant départ.** Simuler plusieurs écarts, signaler les trous de couverture et les données datées, puis permettre de compléter le téléchargement. Hors zone, garder le tracé et signaler que le calcul est indisponible.

**B · Pouvoir changer de plan sur place**

- **47.4 · Étape de repli.** Rechercher localement une station compatible, une fontaine, un atelier ou un hébergement enregistré. Calculer le détour et le retour, avec la date des informations disponibles.
- **47.5 · Route bloquée.** À l’arrêt, barrer localement un tronçon impraticable et chercher une solution dans la zone disponible. Expirer cette exclusion à la fin du trajet ou sur demande.
- **47.6 · Rendez-vous par code QR.** Deux membres côte à côte peuvent échanger le point de rencontre et la référence d’une variante préchargée. Si les versions diffèrent, le téléphone l’indique. Seul le serveur peut confirmer une publication collective.

**C · Conserver toute la journée**

- **47.7 · Journal continu.** Enregistrer la balade par morceaux récupérables après fermeture du téléphone. Rassembler les morceaux dans une seule fiche et conserver les interruptions GPS visibles.
- **47.8 · Reprise des envois.** Transmettre uniquement les morceaux manquants après validation du membre. Reprendre après coupure sans doublon et séparer strictement les anciens relevés du direct.
- **47.9 · Autonomie du téléphone.** Estimer l’espace et la batterie nécessaires à partir d’un essai sur l’appareil. Proposer un profil écran éteint avec voix et une gestion séparée des cartes et journaux en attente.

**D · S’orienter sur les sentiers**

- **47.10 · Carte de terrain.** Télécharger courbes de niveau, relief, intersections et repères du parcours. Personnaliser les informations visibles selon le vélo, le terrain et l’échelle.
- **47.11 · Retour sur ses pas.** Retrouver le dernier embranchement connu en remontant sa trace enregistrée à vélo. Signaler les ruptures et les restrictions de retour connues avant toute proposition.
- **47.12 · Fiche de sortie de secours.** Préparer des points de sortie du massif, leurs accès et des notes à conserver hors connexion. Afficher ses coordonnées avec l’heure et la précision de la dernière mesure pour une communication manuelle.

**Essai décisif.** Dès le début de la feuille de route, tester le calcul sur un seul massif et un téléphone modeste. Mesurer place occupée, délai, batterie et respect des restrictions par activité. Puis rejouer 40 000 points avec une coupure GPS, un redémarrage et un envoi répété. Attendre une seule balade, sans doublon ni raccord inventé. Si le calcul local coûte trop cher, livrer d’abord le journal continu et les variantes précalculées.

## 48 · L’atelier de parcours

*« J’ai trois heures, dont une demi-heure de pause. Je veux découvrir des pistes sans dépasser 500 m de dénivelé positif. » Le samedi suivant, le club reprend la boucle en évitant un passage boueux signalé pendant la reconnaissance.*

Les [boucles solo](../packages/app/lib/solo/solo_plan.dart) s’appuient sur une distance et des stations comme points de passage. L’[atlas](../packages/app/lib/profile/rider/rider_atlas.dart) conserve les découvertes. L’[éditeur de roadbook](../packages/app/lib/journey/roadbook/roadbook_screen.dart) et la [copie d’une balade privée](../packages/app/lib/solo/club_copy_screen.dart) donnent le point de départ pour préparer une sortie à plusieurs.

**A · Partir avec le temps dont on dispose**

- **48.1 · Boucle à heure de retour fixée.** Indiquer son heure limite, les pauses, une marge et le point d’arrivée. Comparer les parcours possibles. Si aucun ne convient, indiquer quelle contrainte empêche le calcul.
- **48.2 · Parcours selon l’envie.** À vélo, fixer un dénivelé maximal, une part de pistes et une préférence pour le vent de dos au retour. À moto, privilégier les routes sinueuses, le panorama ou un budget carburant. Expliquer les compromis et la qualité des données.
- **48.3 · Retour anticipé.** Après une longue pause, comparer le temps restant, une boucle écourtée et un retour direct avec leurs marges estimées. Préserver les arrêts imposés ou préciser ceux qui seraient perdus.

**B · Explorer sa région**

- **48.4 · Routes encore inconnues.** Superposer le carnet personnel à la carte et proposer une part de kilomètres inédits par pratique. Distinguer une première visite d’une période sans enregistrement.
- **48.5 · Collections à compléter.** Créer une liste privée de cols, voies vertes, points de vue ou villages et trouver une boucle qui relie plusieurs envies. Partager uniquement la sélection choisie.
- **48.6 · Comparateur de créneaux.** Confronter plusieurs tracés et horaires aux prévisions disponibles le long du trajet. Repérer le vent de face, les passages exposés et les heures de pluie prévues avec l’âge des données.

**C · Reconnaître la route à plusieurs**

- **48.7 · Carnet de reconnaissance.** À l’arrêt, placer une note, une photo ou un mémo vocal sur un tronçon. Transférer au club les seules observations choisies après aperçu du parcours et masquage des zones privées.
- **48.8 · Édition collaborative.** Attribuer une portion à chaque volontaire. Commenter un virage, déposer une variante et corriger ailleurs en parallèle. Si deux personnes changent la même portion, présenter les deux versions.
- **48.9 · État des chemins.** Dater les observations de terrain, par exemple barrière, travaux, boue, portage ou fontaine tarie. Demander une nouvelle vérification après expiration et distinguer un constat de terrain d’une autorisation de passage.

**D · Améliorer chaque nouvelle édition**

- **48.10 · Répétition du parcours.** Simuler côte à côte les passages des différents groupes et les horaires de pause. Mettre en évidence un rendez-vous manqué ou une portion sans ravitaillement accessible.
- **48.11 · Publication avec historique.** Comparer les variantes sur la carte, approuver une version, conserver une solution de repli et produire les GPX par pratique. Signaler aux participants quelle copie doit être retéléchargée.
- **48.12 · Prévu et réalisé.** Comparer horaires, temps de pause, détour et budget de la sortie avec le programme initial. Proposer au responsable de reprendre les corrections dans la prochaine édition sans publier les traces individuelles.

**Essai décisif.** Demander une boucle avec 180 minutes disponibles, 30 de pause et 15 de marge. Avec 135 minutes de roulage possibles, vérifier que les variantes annoncées compatibles respectent cette estimation. Prolonger la pause, puis faire modifier le même tronçon par deux personnes. Mesurer l’écart à l’heure de retour et vérifier qu’aucune correction ne disparaît.

## 49 · Ma saison sportive

*Nora prépare une cyclosportive avec un capteur de cadence. Son partenaire roule sans capteur. Ils suivent les mêmes séances et comparent chacun leur progression sur une montée familière. Le club prépare un film de fin de saison.*

Le [bilan de trajet](journey.md#13-motorcycle-ride-debrief) décrit déjà la sortie. Le [garage](../packages/app/lib/profile/rider/garage.dart) et le [carnet d’entretien](../packages/app/lib/profile/rider/maintenance/departure_maintenance.dart) suivent les motos. Cette mise à jour relie un objectif personnel aux séances, au matériel réellement utilisé et aux souvenirs de la saison.

**A · Préparer un objectif à vélo**

- **49.1 · Calendrier d’entraînement.** Fixer un objectif, une date et ses jours disponibles. Planifier des séances de distance, de dénivelé, d’endurance ou de technique. Intégrer les sorties du club au programme personnel.
- **49.2 · Séances guidées.** Construire échauffement, blocs, répétitions et récupération en temps ou en distance. Donner les transitions dans le casque ou par vibration et suspendre les consignes sportives à l’approche d’une manœuvre.
- **49.3 · Bilan de séance.** Comparer les blocs prévus et réalisés, ajouter son ressenti, déplacer une séance et choisir la suite du programme. Une séance reste exploitable avec le GPS seul.

**B · Utiliser ses instruments**

- **49.4 · Capteurs vélo.** Associer par vélo des capteurs Bluetooth de cadence, de vitesse, de puissance et de fréquence cardiaque compatibles. Afficher leur charge quand elle est disponible, détecter les coupures et conserver les mesures manquantes comme telles.
- **49.5 · Compteurs et montres.** Importer et exporter les activités au format FIT, transférer un parcours compatible et rapprocher les doubles enregistrements téléphone et compteur. L’utilisateur choisit la source à garder.
- **49.6 · Entraînement en intérieur.** Suivre une séance sur vélo d’intérieur avec durée et mesures disponibles, sans GPS. Séparer kilomètres déclarés, temps d’entraînement et routes réellement découvertes.

**C · Mesurer ses progrès et ses coûts**

- **49.7 · Mes ascensions.** Revoir ses propres passages sur une montée en comparant régularité, dénivelé, pauses et puissance disponible. Distinguer vélo classique, assistance électrique et chargement. Garder les mesures personnelles privées par défaut.
- **49.8 · Entretien par composant.** Affecter chaînes, pneus, roues, plaquettes et batteries à la bonne monture. Suivre leurs kilomètres ou heures d’usage, transférer une paire de roues et conserver les interventions après remplacement.
- **49.9 · Coût et autonomie observés.** Enregistrer pleins complets ou partiels à moto et recharges à vélo électrique. Calculer consommation et coût par trajet lorsque les relevés suffisent. Comparer l’estimation de départ au résultat et proposer d’ajuster le profil.

**D · Progresser en club**

- **49.10 · Séances collectives.** L’encadrant prépare un même thème avec plusieurs durées ou niveaux, par exemple maniabilité VTT et endurance sur route. Chacun choisit sa variante et les résultats qu’il communique.
- **49.11 · Défis coopératifs.** Rassembler les contributions volontaires autour d’un objectif de saison, par exemple reconnaître vingt liaisons cyclables ou visiter les cols d’un massif. Prévoir des objectifs propres à chaque pratique, sans palmarès de vitesse sur route.
- **49.12 · Récit de saison.** Réunir cartes, photos, étapes marquantes et accomplissements dans un livre ou un film. Recueillir séparément les accords sur chaque photo, trace et crédit. Vérifier les choix avant chaque nouvel export et rappeler les limites du retrait pour les fichiers déjà diffusés.

**Essai décisif.** Suivre la même séance avec et sans capteur, couper la connexion Bluetooth, puis importer le fichier du compteur. Retrouver une seule séance, les lacunes visibles et les bons kilomètres d’entretien. Vérifier qu’une activité intérieure ne colore aucune route. Mesurer combien de participants reprennent une séance la semaine suivante.

## 50 · Le grand voyage

*Deux cyclistes partent cinq jours avec des sacoches. Des amis les rejoignent le samedi au déjeuner et repartent le dimanche matin. Un groupe moto retrouve tout le monde au gîte. Une seule personne réserve le dîner et chacun retrouve sa part.*

Les [journées, chambres et réservations](../packages/backend/src/main/kotlin/hollybike/api/services/trip/TripPlan.kt) existent déjà. Les [parts d’une dépense](../packages/backend/src/main/kotlin/hollybike/api/services/ExpenseSharing.kt) sont fixées à l’enregistrement. La suite consiste à relier la présence réelle, les contraintes du terrain et les dépenses de chaque étape.

**A · Construire un séjour à la carte**

- **50.1 · Découpage en journées.** Transformer une longue trace en étapes selon le temps disponible, les montées, le chargement, l’autonomie et les nuits prévues. Déplacer une halte et visualiser l’effet sur les jours suivants.
- **50.2 · Participation partielle.** Choisir son arrêt d’arrivée et de départ puis confirmer chaque repas, nuit et activité. Afficher un programme personnel et les effectifs par tronçon pour l’organisateur.
- **50.3 · Quotas par prestation.** Gérer séparément places sur les parcours, lits, couverts et traversées. Proposer une liste d’attente ciblée, une date limite et une substitution sans perdre les autres réservations.

**B · Voyager avec des sacoches**

- **50.4 · Bagages et matériel commun.** Composer des listes réutilisables, répartir tente, outils et chargeurs entre volontaires, estimer le poids par personne et repérer le matériel à réaffecter si quelqu’un se désiste.
- **50.5 · Carnet d’autonomie.** Visualiser par journée les distances sans eau, alimentation, recharge ou carburant. Renseigner volontairement ses besoins, repérer les inconnues et préparer un arrêt de repli pour chaque groupe.
- **50.6 · Nuits et étapes multimodales.** Comparer les hébergements selon abri vélo, stationnement moto, recharge ou accès tardif. Intégrer train, bac, transfert de bagages et liaison à pied au programme sans les compter comme kilomètres roulés.

**C · Tenir les horaires et garder le contact**

- **50.7 · Calcul à rebours.** Partir de l’heure limite d’un ferry ou d’un train et remonter chaque pause jusqu’au départ. Si la marge se réduit, comparer deux solutions de remplacement et signaler les réservations touchées.
- **50.8 · Dossier de voyage hors connexion.** Télécharger par personne billets, coordonnées des prestataires, adresses, parcours et solutions de repli. Distinguer document personnel et document collectif et indiquer les pièces à actualiser.
- **50.9 · Lien pour un proche.** Partager une étape, une arrivée estimée et une confirmation de retour. La position reste facultative, la date de dernière mise à jour visible et le lien révocable avec expiration automatique.

**D · Régler les comptes et repartir**

- **50.10 · Répartition selon les présences.** Proposer les bénéficiaires d’une dépense d’après la prestation choisie, permettre une correction avant validation et conserver les répartitions déjà confirmées.
- **50.11 · Règlements suivis.** Distinguer montant suggéré, envoyé, reçu et restant dû. Gérer les acomptes, remboursements partiels et factures tardives. Les paiements se font en dehors de HollyBike.
- **50.12 · Voyage réutilisable.** Transformer le séjour en modèle avec étapes, horaires relatifs, prestataires et notes de terrain à vérifier. Exclure les noms, affectations, documents privés, réservations, liens de suivi et règlements de l’édition précédente.

**Essai décisif.** Pour six personnes présentes tout le week-end et deux invités du samedi midi au dimanche matin, vérifier huit dîners et huit nuitées le samedi, puis six déjeuners le dimanche. Après un premier règlement, déplacer une étape et ajouter une facture. Aucun centime déjà reçu ne doit disparaître. Mesurer les corrections manuelles de réservation et le délai de clôture des comptes.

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
