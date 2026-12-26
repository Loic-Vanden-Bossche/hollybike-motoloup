# Fonctions montrées et preuves

Chemins relatifs à `packages/app/lib`. Chaque ligne a une prise fixe et un enregistrement de l’écran du même nom. Les [temps d’action et empreintes](../output/sources/fr-FR/captures.json) relient les scénarios de [capture.ts](../src/capture.ts) aux [fichiers ordonnés](../output/fr-FR/listing-assets.json). Les minutes, badges, trajets et participants sont des données de démonstration. Les contrôles et les calculs affichés proviennent des écrans Flutter.

| Ordre et prise | Vue de production | État contrôlé et action filmée | Portée de la promesse |
|---|---|---|---|
| 01 [agenda](../output/sources/fr-FR/agenda.png) | `event/screens/events_screen.dart` et `event/home/home_card.dart` | « Le tour des Bauges », défilement vers « Les balcons du lac » | Retrouver les sorties du club |
| 02 [boucle](../output/sources/fr-FR/boucle.png) | `solo/solo_page.dart` | « Environ 80 km », passage de Libre à Boucle | Choisir le mode et la distance souhaitée |
| 03 [guidage](../output/sources/fr-FR/guidage.png) | `journey/navigation/{guidance,guide_canvas,guide_panel}.dart` | Mention « HORS CONNEXION », instruction à droite puis diminution de la distance sur la trace | Suivre un itinéraire déjà disponible sur le téléphone. Le calcul initial en ligne est hors champ |
| 04 [bilan](../output/sources/fr-FR/bilan.png) | `user_journey/widgets/user_journey_modal.dart` et `user_journey/debrief/turn_profile.dart` | « Bilan moto », histogramme des virages et défilement vers « Temps de route » | Consulter le bilan d’un trajet enregistré |
| 05 [groupe](../output/sources/fr-FR/groupe.png) | `user_journey/debrief/ride_comparison.dart` | Sélection de « Comparer », médiane du groupe et durée | Comparer des observations du même trajet, sans palmarès |
| 06 [carnet](../output/sources/fr-FR/carnet.png) | `profile/rider/{rider_screen,atlas_sketch}.dart` | Cumul de six trajets, ouverture de « Mes routes » | Retrouver sa pratique et ses balades |
| 07 [atlas](../output/sources/fr-FR/atlas.png) | `profile/rider/{rider_map,route_picker}.dart` | Atlas de synthèse, « Choisir un trajet », sélection proposée des Aravis | Voir les tracés et accéder à la liste |
| 08 [badges](../output/sources/fr-FR/badges.png) | `profile/rider/{rider_level,achievements}.dart` | « Mes badges » en mode clair, filtre « Obtenus » et défilement | Suivre sa progression privée dans l’application |

## Ce qui reste hors campagne

L’identification standard a été ouverte sans compte. Les vues de détail d’évènement, le partage de photos et la carte détaillée existent respectivement sous `event/screens/event_details_screen.dart`, `event/fragments/details/event_details_images.dart` et `journey/widgets/ride_map.dart`. Les services de position en arrière-plan sont sous `positions/background`. Ces parcours ne sont pas validés de bout en bout avec un serveur ou un club. Aucun envoi, import, appel GPS réel, calcul routier en ligne ou suivi d’autres motards n’est revendiqué. La présence d’un bouton dans une prise ne constitue pas un test de son service distant.

L’injection du studio instancie les écrans de production avec AutoRoute, Provider et BLoC. Les scénarios peuvent ouvrir directement une page ou une feuille. Les changements d’onglet passent par les gestes Flutter. Les écrans montrés correspondent à des moments distincts de la pratique, et le montage les sépare par des transitions externes.
