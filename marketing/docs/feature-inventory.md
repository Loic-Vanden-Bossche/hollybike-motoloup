# Le Galibier dans HollyBike

Les [prises Android](../output/sources/fr-FR/) utilisent les écrans du projet et leurs cartes. Le [journal](../output/sources/fr-FR/captures.json) relie chaque affiche et enregistrement à un scénario. [Le pilote Flutter](../../packages/app/tool/studio/main.dart) ouvre les vues réelles. [Le pilote des WebView](../src/webview.ts) actionne leurs commandes et attend le chargement. Les actions ne dessinent aucune interface.

| Ordre | Preuve et écran | Action ou donnée visible |
|---|---|---|
| 01 | [Relecture](../output/sources/fr-FR/immersion.png) · `UserJourneyMapScreen` | Sélection de l’immersion, passage de Rues à Panorama, lecture de la montée sur le relief. |
| 02 | [Agenda](../output/sources/fr-FR/agenda.png) · `EventsScreen` | Onglet Club, défilement, trois photos, dates, inscriptions et distances. |
| 03 | [Roadbook](../output/sources/fr-FR/roadbook.png) · `PublishedRoadbook` puis `RoadbookScreen` | Carte, six points, deux pauses, horaires et action Survol. L’export GPX est visible, sans téléchargement. |
| 04 | [Météo](../output/sources/fr-FR/meteo.png) · `RouteWeatherScreen` | Conditions au Lautaret puis au tunnel, vent, rafales et comparaison de neuf départs. |
| 05 | [Guidage](../output/sources/fr-FR/guidage.png) · `GuidancePage` | Activation de la météo à l’arrêt, bulletin de trafic et progression de la position vers la bifurcation. |
| 06 | [Groupe](../output/sources/fr-FR/groupe.png) · `RideMap` et `RideStage` | Passage à la vue du groupe. Cinq positions, distances avant la pause et la station. Le pilote de référence est arrêté, son heure d’arrivée reste indéterminée. |
| 07 | [Souvenirs](../output/sources/fr-FR/souvenirs.png) · `UserJourneyMapScreen` | Photo au km 45,1 sur le panorama, ouverture de l’album et passage à la photo suivante. |
| 08 | [Bilan](../output/sources/fr-FR/bilan.png) · `UserJourneyModal` | 56 virages dont 22 épingles dans la simulation. Histogramme, temps de route et comparaison à la médiane des cinq autres participants. |

La [visite de 60 s](../output/fr-FR/visite-galibier.mp4) alterne 8 clips, 3 captures principales et 9 vues complémentaires. Les [20 chapitres](../output/fr-FR/visite-galibier.json) enregistrent la source, son empreinte et la durée de lecture. Les [dix vues de détail](../output/sources/fr-FR/details/) incluent aussi la dernière photo ouverte dans l’album. Le [studio](../output/fr-FR/qa/index.html) permet d’agrandir chaque vue.

Les scénarios de démonstration privilégient les cartes, le guidage et les souvenirs. Les écrans d’administration, l’authentification, les badges, la création de boucle et le carnet global restent hors de cette sélection. Aucune promesse de couverture exhaustive, de météo observée ou de suivi d’utilisateurs réels.
