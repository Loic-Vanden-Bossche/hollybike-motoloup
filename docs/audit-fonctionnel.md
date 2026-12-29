# HollyBike · Audit fonctionnel et idées 28 à 43

28 décembre 2026 · Code local `8ee4f4cc` · Android, Android Auto, web et API.

La [feuille de route moto et vélo](feuille-de-route.md) reprend les propositions de l’audit et les regroupe en sept grandes mises à jour numérotées de 44 à 50.

## Suivi des cinq fonctionnalités retenues

Les cinq parcours sont intégrés dans le code Android, web et API. Les constats de l’audit ci-dessous décrivent la version examinée avant ces ajouts. Les [articles du guide](../packages/frontend/src/guide/groupTopics.ts) détaillent chaque parcours.

| Ordre | Fonctionnalité | Vérification à faire en sortie |
|---|---|---|
| 19 | [Messages et annonces](mdr.md#19-messagerie-dédiée-à-chaque-sortie) | Modifier une consigne ciblée et vérifier que seule la dernière version compte pour les confirmations. |
| 28 | Appel au regroupement | Compter séparément un pilote et son passager, écarter les départs du total attendu et envoyer les pointages locaux au retour du réseau. |
| 13 | [Incidents et assistance](mdr.md#13-incidents-et-assistance) | Reprendre une demande, passer le relais et vérifier la disparition du point facultatif à la clôture. |
| 30 | Plan B collectif | Préparer une variante sur Android ou depuis deux roadbooks avec horaires sur le web. Publier, comparer les choix et ouvrir une copie téléchargée hors connexion. |
| 29 | Prolongation de sortie | Ajouter 30 ou 60 minutes avant la fin, dans la limite de trois heures cumulées. Vérifier sur deux téléphones que seul celui qui renouvelle son accord peut continuer à partager sa position en direct. |

## Recommandations initiales

**Je commencerais par l’appel à chaque regroupement, puis la prolongation d’une sortie et le plan B collectif.** Ces trois fonctions répondent à une même difficulté. Lorsque la balade change en chemin, l’ouvreur et le serre-file doivent pouvoir vérifier qui repart, jusqu’à quelle heure et sur quel tracé. HollyBike dispose déjà des groupes d’allure, des pauses, du guidage et des cartes hors ligne.

Si le frein principal du club est le recrutement, **l’espace web membre (32)** passe en tête. L’invitation actuelle oriente vers Android et le site réserve presque tout le parcours aux administrateurs.

## Les 16 propositions

Le classement privilégie les difficultés observables dans le produit, le nombre de personnes concernées et la possibilité de tester une première version limitée. L’effort est relatif. **M** désigne plusieurs écrans avec un changement d’API, **L** un chantier plus large de droits, de synchronisation ou de guidage. Les indicateurs sont à mesurer.

### À essayer en premier

| Idée | Ce qui manque aujourd’hui | Première version proposée | Effort et mesure |
|---|---|---|---|
| **28 · Appel à chaque regroupement** | La [présence](../packages/backend/src/main/kotlin/hollybike/api/services/group/RideGroup.kt#L45) vaut pour la sortie entière. Les positions visibles ne couvrent que les personnes qui partagent. | L’organisateur transforme une pause en regroupement. À l’arrêt, le serre-file coche par allure les personnes présentes, attendues ou parties de leur côté. Compter séparément motos et personnes. Distinguer une réponse locale d’une confirmation reçue. | **M** · Temps nécessaire pour vérifier le groupe et nombre d’appels manuels par pause. |
| **29 · Prolonger la sortie** | [Sans heure de fin, la sortie se termine après 4 h](../packages/backend/src/main/kotlin/hollybike/api/types/event/EEventStatus.kt#L25). Les [dates sont bloquées en cours de route](../packages/backend/src/main/kotlin/hollybike/api/services/EventService.kt#L856) et le [tableau de groupe ferme à la fin](../packages/backend/src/main/kotlin/hollybike/api/services/group/RideGroupStore.kt#L52). | Afficher l’heure de fin effective dès la préparation. Avant cette échéance, permettre à l’organisateur d’ajouter 30 ou 60 minutes, prévenir les inscrits et conserver l’échéance initiale du partage GPS de chacun sauf nouvel accord. | **M** · Sorties où le tableau ferme avant le dernier regroupement. |
| **30 · Plan B collectif** | La [variante calculée](../packages/app/lib/journey/conditions/road_check_page.dart#L608) guide un pilote sur une étape. Les autres gardent le parcours initial. | Préparer une variante téléchargeable, comparer kilomètres, minutes et pauses. À l’arrêt, l’organisateur publie le tracé retenu et le lieu de regroupement. Chaque pilote choisit de basculer. Afficher les versions confirmées et les réponses manquantes. | **L** · Part des pilotes ayant confirmé la même version avant le départ. |
| **31 · Du vote à l’inscription** | Le [sondage](../packages/backend/src/main/kotlin/hollybike/api/services/polls/PollStore.kt#L140) crée un brouillon puis efface les réponses individuelles. Les votants doivent retrouver la sortie publiée. | Ajouter « Préviens-moi si ce choix est retenu ». Conserver séparément cette demande temporaire, sans le budget. À la publication, ouvrir directement l’inscription ou l’attente, sans réserver automatiquement de place. | **M** · Part des personnes prévenues qui s’inscrivent ou rejoignent la file sous 48 h. |
| **32 · Espace web membre** | Le [site](../packages/frontend/src/app.tsx#L90) limite le membre à son compte même s’il organise une balade. L’[invitation web](../packages/frontend/src/page/Invite.tsx#L24) renvoie vers Android. | Depuis un téléphone ou un ordinateur, accepter l’invitation du club, voter, consulter le programme, s’inscrire et confirmer une place. Vérifier les droits pour chaque sortie côté API. Garder la gestion du club réservée aux administrateurs. | **L** · Part des invitations ouvertes sur le web suivies d’une première inscription. |

**Essai sur une sortie fictive.** Douze personnes sur dix motos se retrouvent à La Grave. Deux ne partagent pas leur position. Une passagère arrête la balade et un pilote rejoint directement le prochain arrêt. L’ouvreur doit retrouver dix personnes sur neuf motos au départ de la pause. Si un téléphone n’a plus de réseau, sa version du plan B reste indiquée comme inconnue tant que le groupe n’a pas reçu sa confirmation.

### Pour organiser la prochaine sortie

| Idée | Première version et bénéfice | Effort et mesure |
|---|---|---|
| **33 · Cette sortie me convient-elle ?** | Le [niveau du sondage](../packages/app/lib/event/polls/ride_poll.dart#L12) passe dans le texte du brouillon. Le reprendre comme filtre, avec l’allure, le revêtement indiqué par l’organisateur, le plus long tronçon sans pause et l’heure de retour estimée. Un débutant peut choisir avant de s’inscrire. | **M** · Retours « rythme conforme à l’annonce » après la balade. |
| **34 · Participer à une partie du voyage** | Déclarer « je rejoins samedi au déjeuner et repars dimanche matin ». Produire les effectifs par repas, nuit et étape à partir des [journées du voyage](../packages/backend/src/main/kotlin/hollybike/api/services/trip/TripPlan.kt#L16). Commencer par des listes prévisionnelles, sans modifier les quotas ni les dépenses passées. | **M** · Corrections manuelles des réservations par séjour. |
| **35 · Suivre les remboursements** | Les [virements proposés](../packages/backend/src/main/kotlin/hollybike/api/services/ExpenseSharing.kt#L39) sont calculés. Ajouter « envoyé », « reçu », un montant partiel et le reste dû. Conserver les règlements confirmés si une facture arrive ensuite. Le paiement reste externe. | **M** · Délai entre la dernière dépense et la clôture des comptes. |
| **36 · Agenda synchronisé** | L’[export web](../packages/frontend/src/club/calendar.ts#L24) est ponctuel et [Android prévient du risque de doublon](../packages/app/lib/event/widgets/details/status/event_scheduled_status.dart#L73). Proposer un abonnement privé révocable à mes inscriptions, avec reports et annulations, sans liste de participants. Garder les alertes pour les changements urgents. | **M** · Reports correctement répercutés dans les agendas testés. |
| **37 · Choisir qui apparaît dans le film** | La [visibilité des photos](../packages/app/lib/event/widgets/images/event_images_visibility_dialog.dart#L50) est commune à l’auteur pour la sortie. Le [film](../packages/backend/src/main/kotlin/hollybike/api/services/film/RideFilm.kt#L73) rassemble les inscrits actifs et des contenus liés. Séparer l’accord pour le générique, la trace et chaque photo. Prévisualiser le montage avant l’export et revérifier ces choix. Les fichiers déjà exportés restent hors de contrôle. | **M** · Aucun élément exclu dans les scénarios d’export Android et web. |
| **38 · Tenir les horaires du voyage** | Partir d’une contrainte réelle, par exemple un ferry à 17 h. Calculer à rebours l’heure limite de départ et les marges après les pauses. Recueillir volontairement l’autonomie prévue avant le voyage, séparément du [partage en direct limité à l’étape active](../packages/backend/src/main/kotlin/hollybike/api/services/fuel/FuelRange.kt#L46). Indiquer les données manquantes. | **L** · Conflits de réservation ou de ravitaillement corrigés avant le départ. |

### Pour les longues balades et la vie du club

| Idée | Première version et bénéfice | Effort et mesure |
|---|---|---|
| **39 · Journal continu sur longue distance** | Le [journal local](../packages/app/lib/offline/recording.dart#L55) et l’[API](../packages/backend/src/main/kotlin/hollybike/api/services/OfflineRecording.kt#L20) limitent un enregistrement à 16 000 points. Enchaîner automatiquement des segments synchronisables séparément et les réunir dans un seul bilan. Respecter les coupures GPS. | **L** · Test à 32 001 points avec interruption et nouvel envoi, sans doublon ni perte. |
| **40 · Recherche de passager ou de pilote** | L’[offre de selle](../packages/backend/src/main/kotlin/hollybike/api/services/waitlist/Registration.kt#L281) dépend des quotas. L’ouvrir aux sorties sans limite et permettre à un passager de se proposer. Former le binôme après accord des deux personnes. | **M** · Demandes aboutissant à un binôme confirmé. |
| **41 · Carnet de reconnaissance** | À partir d’une [balade privée](../packages/app/lib/solo/club_copy_screen.dart#L70), marquer à l’arrêt un parking trop petit, un demi-tour difficile ou une bonne pause. Au retour, choisir les notes transférées dans le roadbook du club. Dater les observations et préserver les zones masquées. | **M** · Notes reprises ou actualisées lors de la préparation suivante. |
| **42 · Rentrer à l’heure en solo** | En complément des [boucles et destinations](../packages/app/lib/solo/solo_plan.dart), fixer une heure de retour et une marge. Après une pause plus longue que prévu, comparer à l’arrêt la boucle restante à un raccourci vers le point choisi. Afficher l’incertitude si le calcul est indisponible. | **L** · Retours dans la plage voulue et écarts entre estimation et arrivée. |
| **43 · Adhésions par saison** | En complément de la [gestion des comptes](../packages/frontend/src/guide/web.ts#L163), suivre l’année d’adhésion, l’échéance et les renouvellements. Préparer les relances et exporter la liste du bureau. Séparer cotisation et accès au compte. | **M** · Temps consacré aux relances. À valider auprès du bureau avant développement. |

## Ce que couvre déjà HollyBike

L’inventaire regroupe les 95 fiches du guide [membres](../packages/frontend/src/guide/members.ts), [moto](../packages/frontend/src/guide/ride.ts) et [web](../packages/frontend/src/guide/web.ts). La revue croise les [écrans Android](../packages/app/lib/app/app_router.dart), les [accès web](../packages/frontend/src/app.tsx) et les [contrôleurs de l’API](../packages/backend/src/main/kotlin/hollybike/api/Api.kt#L71). Les numéros entre parenthèses renvoient aux [idées 1 à 9](idees-produit.md) et [10 à 27](mdr.md).

| Parcours | Fonctions repérées et limites importantes |
|---|---|
| Accès et profil | Invitations par lien, QR ou e-mail, connexion, récupération du mot de passe, changement de compte, serveur, profil, photo et suppression du compte sur le web. Un compte reste nécessaire pour rouler en solo. |
| Accueil et recherche (7) | [Accueil selon la situation](../packages/app/lib/event/home/home_plan.dart), sorties personnelles, club et archives, recherche de membres, sorties et outils, raccourcis récents, reprise du GPS, liens directs, guide web public. |
| Administration | [Back-office](back-office.md), personnalisation, rôles, suspension, invitations limitées, modération des profils, photos et sorties, statistiques, rapports CSV, gestion multiclub selon l’installation et configuration de l’auto-hébergement. |
| Agenda et sondages (17) | Dates et destinations, difficulté, budget privé et passager, classement des choix, conversion en brouillon. Création, aperçu, publication, report, annulation, clôture, coorganisation, calendrier ponctuel et réemploi du trajet. |
| Inscription (4, 18) | Quotas distincts de personnes et motos, pilotes et passagers, offre de selle, file d’attente, priorité, réservation temporaire, rappel, acceptation ou refus. |
| Alertes | [Centre de notifications](../packages/backend/src/main/kotlin/hollybike/api/services/notifications/Inbox.kt#L47), rappels de départ et de bilan, places à confirmer, catégories, heures silencieuses et [affichage discret](notifications-android.md). La réception dépend des réglages et des autorisations. |
| Roadbooks et adresses (5, 14, 15) | Bibliothèque, import GPX et GeoJSON sur le web, export GPX, points modifiables, boucles, profils de route, exclusions, pauses, horaires et survol. Lieux du club avec avis, photos, vérification et modération. |
| Voyage (16) | Journées, étapes, repas, hébergements, réservations, chambres, budgets et téléchargement par jour. L’inscription reste liée à la sortie. |
| Préparation (2, 3, 12) | [Avant le départ](../packages/app/lib/event/home/departure.dart), rendez-vous, échéances moto, météo au passage, comparaison d’horaires, radar, avis routiers à couverture partielle, variantes, stations, carburants, prix, coût du détour et autonomie. |
| Route (1, 10) | Mode Ride, guidage visuel et vocal, intercom, écran verrouillé, estimation d’arrivée, alerte de réserve, détour station, écart et liaison de retour en ligne. [Android Auto](android-auto.md) reprend le guidage ou lance un parcours, y compris une étape téléchargée. |
| Groupe (4, 11) | Allures, ouvreur, serre-file, binômes, retard, partage volontaire, positions récentes et [détection d’écarts](../packages/app/lib/event/group/crew_tracker.dart). Cinq statuts à l’arrêt et guidage vers un regroupement. Le web permet de suivre le groupe. |
| Hors connexion (9) | Téléchargement de cartes autour du tracé, étapes, rendez-vous et données disponibles, avertissement de copie périmée, guidage local, enregistrement et synchronisation différée. Le direct et le calcul des détours nécessitent le réseau. |
| Balade privée (24) | Libre, destination ou boucle, calcul en France, photos locales, reprise, sauvegarde privée et récupération sur un autre appareil. Export GPX et copie volontaire vers un brouillon du club avec masquage des extrémités. |
| Dépenses (20) | Budget associatif, avances, bénéficiaires, parts égales ou personnalisées, justificatifs, soldes personnels, compensation entre membres et export CSV selon les droits. |
| Album et film (6) | Photos du club ou des inscrits, choix du partage de la date et du lieu, immersion, relecture en 3D et film d’une sortie terminée pour les inscrits. MP4 sur Android, WebM sur le web compatible. |
| Bilan et carnet (8) | [Analyse des trajets](journey.md#13-motorcycle-ride-debrief), pauses, dénivelé, virages, vitesse, comparaison des participants par étape, carnet privé, atlas des pays, départements et cols, badges et niveaux. |
| Garage (8, 22) | Motos, photos, attribution des trajets, kilométrage estimé et relevé manuel, archivage, restauration, interventions, factures et [échéances avant voyage](../packages/app/lib/profile/rider/maintenance/departure_maintenance.dart). |

## Sept idées déjà proposées qui méritent une suite

Ces pistes conservent leurs numéros historiques. Les deux premières complètent directement les priorités 28 et 30.

| Idée | Prochaine étape utile |
|---|---|
| **19 · Messagerie de sortie** | Commencer par une consigne ciblée qui montre l’ancien et le nouveau rendez-vous. La notification indique actuellement que le programme a changé. Demander une confirmation explicite de la dernière version et relancer seulement les personnes concernées. Réutiliser ce mécanisme pour le plan B. |
| **13 · Assistance** | À partir du statut « Problème mécanique », permettre au serre-file de déclarer « Je m’en occupe », puis de confirmer la résolution avec le pilote. |
| **21 · Invités ponctuels** | Proposer un aperçu temporaire et une demande de place à valider. L’espace web 32 concerne les adhérents. Un invité n’accéderait ni à l’annuaire ni aux positions. |
| **23 · Consommation réelle** | Exploiter les pleins complets et partiels, litres, prix et kilométrage pour comparer consommation observée et estimation de la moto. |
| **25 · Routes inédites** | Relier la carte personnelle au générateur de boucles et proposer une part de kilomètres encore jamais parcourus, calculée sur le carnet disponible. |
| **26 · Prévu et réalisé** | Compléter la comparaison entre pilotes par les écarts de temps, pauses, trajet et budget du groupe avec le programme initial. Proposer des corrections à la prochaine édition. |
| **27 · Partage avec un proche** | Commencer par une heure d’arrivée estimée et une confirmation volontaire de retour, avec expiration et révocation. Garder la position facultative. |

## Comment trancher après les premiers essais

Sur une sortie témoin, compter les appels et messages nécessaires au départ de chaque pause. Refaire la mesure avec le pointage 28 sur une sortie comparable. Demander à l’ouvreur et au serre-file s’ils ont pu distinguer un départ volontaire, un retard et une absence de réponse. Vérifier aussi le cas du passager, du téléphone hors réseau et du pilote sans partage GPS. Un simple comptage agrégé suffit.

Si les clubs signalent surtout des invitations abandonnées, tester d’abord le parcours 32 avec un membre qui utilise uniquement un navigateur. Si les votants peinent à retrouver la sortie publiée, essayer le 31 avant d’élargir le portail.

### Portée de la vérification

La revue concerne le code local. Les priorités sont des hypothèses produit, sans données de fréquentation ni entretiens. Les 303 tests ciblés réussis couvrent des composants et des règles métier. Le serveur en production, le comportement sur route, l’intercom et un écran Android Auto physique restent hors de cette vérification.

- `node --test --test-concurrency=2 packages/app/test/*.test.cjs` · 155 tests.
- `bun test ./packages/frontend/*.test.ts ./tools/e2e/{club,event-values,film}.test.ts` · 27 tests.
- Depuis `packages/app`, `flutter test --no-pub --concurrency=1 test/{ride_group,trip,waitlist,ride_poll,guide_detour,guide_pack,club_copy,ride_debrief,expense_sharing,notification_center,ride_film,solo_history}_test.dart` · 121 tests.
