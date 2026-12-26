# Vérification de HollyBike 2.7.0

Les 35 points des six phases de la [feuille de route](2-7-0.md) ont une implémentation identifiée. La revue distingue le code, les contrôles automatisés et les essais sur téléphone. Une case cochée ne certifie ni le comportement d’Android en arrière-plan ni la lisibilité sur route.

## Contrôle des parcours

Les noms de fichiers renvoient à [l’application](../packages/app/lib) et aux [tests Flutter](../packages/app/test). La dernière colonne donne les tests les plus proches du comportement, sans prétendre couvrir chaque geste sur un téléphone. Pour les tests Flutter, ajouter le suffixe `_test.dart`.

| Phase | Point | Contrôle dans le code | Tests de référence |
|---|---|---|---|
| 1 | 01 | `ride_pause.dart` limite l’arrêt à la sortie quittée. `event_details_actions_menu.dart` sépare partage et désinscription. | `ride_pause`, `event/event_lifecycle` |
| 1 | 02 | `prepareSessionChange` attend la pause. `offline/library.dart` rattache la reprise à la session et au propriétaire. | `profile_modal`, `solo` |
| 1 | 03 | `guidance.dart` et `guide_exit.dart` traitent le retour et la croix selon le mouvement et l’enregistrement actif. | `guide_exit`, `guide_tracking` |
| 1 | 04 | `club_copy.dart` contrôle les traversées de la zone privée. `club_copy_screen.dart` prévisualise la copie avant envoi. | `club_copy` |
| 1 | 05 | `event_image_picker_modal.dart` sépare l’audience du lieu et de la date, vérifie le choix précédemment enregistré et gère l’échec. | `photo_visibility`, `photo_import` |
| 2 | 06 | `login_screen.dart` et `forgot_password_modal.dart` préservent e-mail et serveur. L’invitation reste accessible par lien ou QR. | `theme`, `app_links` |
| 2 | 07 | `events_screen.dart` conserve Mes sorties, Club et Archives. Les libellés de club sont repris dans le profil, les téléchargements et les notifications. | `event/screens/events_screen`, `profile_journeys` |
| 2 | 08 | `events_screen.dart` et `events_sections_list.dart` réservent l’espace des raccourcis et de la barre de reprise. | `event/screens/events_screen`, `event/filled_layout` |
| 2 | 09 | `search_destination.dart` et `recent_tools.dart` ouvrent les outils dans leur contexte et gardent trois identifiants par session. | `search_flow`, `search_tools` |
| 2 | 10 | `home_plan.dart`, `registration_badge.dart` et `EventService.kt` distinguent l’état public, l’inscription, l’attente et la proposition privée. | `event/home`, `event/screens/events_screen`, `WaitlistTest.kt` |
| 2 | 13 | `home_card.dart` et `departure.dart` ouvrent la préparation et privilégient le rendez-vous le jour même. | `event/home`, `event/screens/events_screen` |
| 2 | 14 | `directions.dart` assure le guidage vers le rendez-vous ou un lieu du club sans activer le partage. | `departure_access`, `roadbook`, `guide_departure` |
| 2 | 15 | `solo_page.dart` distingue le guidage, Ride en libre et l’enregistrement seul. Le choix reste visible une fois les options repliées. | `solo`, `ride_mode` |
| 2 | 16 | `departure_access.dart` propose la reprise après autorisation, le test vocal et le contrôle du service de guidage. | `departure_access`, `guide_audio`, `guide_service` |
| 2 | 17 | `solo_page.dart`, `solo_options.dart` et `solo_plan.dart` conservent les trois variantes et les options de calcul. | `solo`, `solo_destination` |
| 3 | 18 | `guide_panel.dart` et `guide_session.dart` séparent consentement, réseau et retour automatique. | `guide_lifecycle`, `guide_session_scenarios` |
| 3 | 19 | `guide_scene.dart` regroupe les motards proches en mouvement, préserve les rôles et évite les légendes répétées. Le panneau distingue trafic absent et indisponible. | `guide_dashboard`, `guide_map.test.cjs` |
| 3 | 20 | `road_check_page.dart` et `passage.dart` relient risque, kilomètre, prévision et radar. Le passage reste affiché pendant l’actualisation. | `road_check`, `route_weather_screen`, `radar` |
| 3 | 21 | `notice_card.dart` et `inbox_screen.dart` hiérarchisent risques, rappels et propositions, sans bloquer l’ouverture sur l’accusé de lecture. | `notification_center`, `push_card` |
| 3 | 22 | `guide_detour.dart` et `guide_session.dart` conservent la route du groupe et son point de reprise après le détour personnel. | `guide_detour`, `guide_fuel` |
| 3 | 23 | `guide_pack.dart` et la carte du guidage utilisent le fond local, les stations disponibles puis le tracé seul en limite de couverture. | `guide_pack`, `offline`, `guide_map.test.cjs` |
| 4 | 11 | `event_details_screen.dart` et `registration.dart` actualisent la place proposée. Une réponse retardée ne réactive pas la même offre expirée. | `waitlist`, `event/event_recovery`, `WaitlistTest.kt` |
| 4 | 12 | `event_recovery.dart` permet de réessayer ou d’ouvrir la copie locale en conservant la destination. | `event/event_recovery` |
| 4 | 24 | `event_form.dart` et `confirm_publication.dart` couvrent brouillon, sondage et vérification modifiable. | `event/draft_creation`, `ride_poll` |
| 4 | 25 | `journey_import_review.dart` et `import_gpx_tool_screen.dart` permettent de revoir et de remplacer le parcours avant envoi, sans double validation. | `event/journey_import`, `journey/screen/import_gpx_tool_screen` |
| 4 | 26 | `trip_page.dart` suit le jour courant et respecte ensuite la sélection manuelle. | `trip` |
| 4 | 27 | `event_participation_actions_menu.dart` et `group_sheets.dart` distinguent les droits et les rôles sur la route. | `event/participation_actions`, `group_directory` |
| 4 | 28 | `report_action.dart` montre destinataire, cible, motif et nouvelle tentative. | `event/report_actions` |
| 5 | 29 | `film_photos.dart` et `film_screen.dart` contrôlent les droits, l’annulation de l’import et la mise à jour de l’album. | `film_import`, `ride_film` |
| 5 | 30 | `personal_balance.dart` et `expense_balance.dart` limitent le solde à son propriétaire et permettent de copier les informations de paiement. | `personal_balance`, `expense_sharing` |
| 5 | 31 | `rider_journal.dart` et `journal_filter.dart` partagent les filtres et les calculs du propriétaire. `RiderStore.kt` retrouve la destination de l’étape enregistrée. | `rider`, `profile_journeys`, `solo_history`, `JourneyHistoryApiTest.kt` |
| 5 | 32 | `rider_service.dart` et `rider_screen.dart` vérifient le propriétaire, affichent les données locales puis intègrent le club. | `rider`, `solo_history` |
| 5 | 33 | `garage.dart`, `logbook.dart` et `RiderStore.kt` acceptent marque et modèle seuls et gèrent l’archivage réversible. | `rider`, `maintenance`, `MaintenanceTest.kt` |
| 5 | 35 | `achievements.dart` relie badges et justificatifs. `rider_progress.dart` ne crédite que les seuils franchis sur les étapes retenues, hors calculs provisoires. | `rider_progress`, `rider`, `rider_atlas` |
| 6 | 34 | `unsaved_changes.dart` protège les formulaires de sortie, moto, entretien et alertes. La facture reste disponible pour réessayer. | `unsaved_changes`, `maintenance`, `notification_center`, `event/event_lifecycle` |

## Parcours transversaux

- **Accueil** — les neuf situations couvrent la découverte du club, le départ libre, la position sur liste, l’offre à confirmer, la préparation, le rendez-vous du jour, la reprise GPS, le bilan et la synchronisation à terminer. Le nouveau membre est identifié par l’absence de participation et d’historique local connus. L’API inclut les demandes uniquement dans l’agenda personnel qui les sollicite. Les versions antérieures et les profils visités conservent leur liste d’inscriptions.
- **Départ** — les tests de boucle vérifient le retour à une variante sans nouveau calcul, les deux actions de départ et les petits écrans. Les tests de guidage couvrent aussi les limites de réseau et de couverture du fond de carte.
- **Retour** — les tests de bilan et de groupe distinguent distance personnelle, envoi en attente et statistiques collectives. Le carnet recalcule les seuils d’après l’historique disponible. Une balade privée intercalée entre deux étapes du club conserve ses badges. Les compteurs sans date, comme le nombre de compagnons, ne sont pas attribués rétroactivement à une sortie.
- **Historique** — le carnet utilise les étapes de la sortie depuis la suppression de la colonne `events.journey`. Pour un ancien trajet sans identifiant d’étape, il affiche la destination si une seule étape est possible. Si plusieurs étapes sont possibles, la destination reste inconnue et le trajet est compté une seule fois.
- **Changement de club** — les sorties rattachées à l’ancienne association restent dans l’historique du propriétaire. La liste visible depuis le nouveau club les exclut avant le calcul des totaux et de la pagination. Les trajets partagés sans sortie associée conservent leur visibilité antérieure.
- **Présentation** — les tests de widgets vérifient notamment le texte agrandi, les thèmes, le paysage, les commandes accessibles et la réduction des animations. Les tests de cache et de transition couvrent la reprise des miniatures. Ils ne mesurent pas la fluidité sur un téléphone.

## Rejouer les contrôles

La passe de vérification de la 2.7.0 a couvert 768 tests Flutter dans 111 fichiers, 137 tests JavaScript de cartes et de navigation, cinq tests unitaires Kotlin et trois scénarios d’intégration de l’API. L’analyse statique Flutter n’a signalé aucune anomalie.

Depuis la racine du dépôt, avec les dépendances installées et Java 21 pour le serveur, les contrôles mobiles se lancent avec les commandes suivantes.

```sh
bunx --no-install @moonrepo/cli run app:lint -- --no-pub
bunx --no-install @moonrepo/cli run app:test -- --no-pub --concurrency=1
(cd packages/app && node --test --test-concurrency=1 test/*.test.cjs)
```

Les tests serveur ciblés se trouvent dans [les tests de l’API](../packages/backend/src/test/kotlin/hollybike/api). `RiderTest` et `JourneyHistoryTest` sont unitaires. `WaitlistTest`, `JourneyHistoryApiTest` et `MaintenanceTest` exercent le serveur avec une base PostgreSQL de test initialisée par Liquibase. Sur le serveur de développement partagé, la vérification utilise une base éphémère isolée et le stockage local. Les services FTP et S3 ne sont pas sollicités.

## Recette sur Android à effectuer avant diffusion

1. Suivre A, quitter B avec et sans réseau, comparer la croix et le retour système, puis changer de compte pendant une trace simulée.
2. Ouvrir une vraie notification de place, confirmer, décliner, puis essayer une offre expirée. Contrôler aussi les [liens d’invitation](android-app-links.md) avec et sans l’application distribuée par Play.
3. Essayer libre, destination et boucle, avec refus puis rétablissement des autorisations, voix sur intercom Bluetooth et écran verrouillé.
4. Depuis une alerte, comparer la prévision et le radar au même point, ajouter une station, puis retrouver la route du groupe.
5. En mode avion, ouvrir une sortie téléchargée et une balade privée, puis rétablir le réseau. Vérifier la synchronisation unique et la conservation des filtres.
6. Passer du brouillon à la publication, vérifier les vues pilote et passager et reprendre un voyage au troisième jour. Tester l’import dans la WebView Android.
7. Contrôler l’audience et le masquage du domicile depuis un second compte. Retrouver bilan, film, badges et facture après archivage.
8. Comparer les temps d’accès et le défilement à froid et à chaud en mode profil. Vérifier TalkBack, le contraste en extérieur, les deux thèmes, les petits écrans, la rotation et les animations réduites.
