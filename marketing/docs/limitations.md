# Portée de la campagne et crédits

- **Français.** `lib/app/app.dart` déclare `Locale('fr', 'FR')`. Les vues contiennent aussi des textes français dans les widgets. L’anglais exige de vraies prises localisées. Les deux [galeries tablette](../google-play/fr-FR/README.md) ont été contrôlées sur émulateur Android 36.
- **Démonstration.** Les écrans, la navigation et la relecture sont ceux d’Android. La trace suit les routes du Bourg-d’Oisans à Valloire par le Lautaret et le tunnel du Galibier. Les événements, les participants, les heures, les vitesses, les positions partagées, les bulletins météo et trafic, les pauses, les statistiques et les emplacements des souvenirs ont été simulés. Les photos illustrent le secteur de La Grave et du Galibier. Elles ne documentent pas une sortie de ce groupe. La prévision d’été est un exemple de fonctionnement.
- **Périmètre.** Les essais vérifient la présentation et les actions à l’écran sur émulateur. Ils ne valident ni la navigation sur route, ni les conditions de circulation, ni la fiabilité des données météo, ni le suivi entre appareils. Aucun compte de production ou service d’authentification n’est sollicité. Les ressources cartographiques sont chargées via Internet.
- **Reproduction.** Les fichiers sous `marketing/output` sont locaux et ignorés par Git. Archiver les sources, les masters et les rendus ensemble pour conserver la même édition. Les tuiles, les dates de l’agenda et la cadence Android peuvent changer à la prochaine prise. La revue est liée aux empreintes des fichiers. Les tests de contrat restent légers. La prise, l’encodage et la lecture ont été réalisés sur Windows x64, hors CI.
- **Diffusion.** Deux films muets de 30 s dans le ZIP de la fiche. Un extrait de la relecture 3D de 18 s, un clip de 35 s et une visite d’une minute sont proposés dans le studio. Les lecteurs peuvent sauter des images sous charge, en particulier pendant des captures d’écran. Le contrôle des fichiers s’effectue séparément avec FFmpeg et FFprobe. Le rendu de YouTube et les masques de Play Console restent à vérifier au dépôt.
- **Coût.** Rendu local sur le [poste de référence](capture-guide.md). Les JSON des films donnent les temps d’encodage du tirage. Aucun service de rendu payant, générateur d’images ou de vidéos ni musique.

## Origines et réutilisation

Le [registre](../assets/manifest.json) répertorie les fichiers, auteurs et liens directs. Les logos proviennent du dépôt HollyBike. La police locale [Inter](https://rsms.me/inter/) est sous SIL OFL 1.1.

| Photo et source | Auteur | Licence |
|---|---|---|
| [Col du Galibier, France](https://commons.wikimedia.org/wiki/File:Col_du_Galibier,_France_(7956727872).jpg) | Robbie Shade | [CC BY 2.0](https://creativecommons.org/licenses/by/2.0/) |
| [20190625 10 Col du Galibier](https://commons.wikimedia.org/wiki/File:20190625_10_Col_du_Galibier_(48127375947).jpg) | Sjaak Kempe | [CC BY 2.0](https://creativecommons.org/licenses/by/2.0/) |
| [La Grave -531](https://commons.wikimedia.org/wiki/File:La_Grave_-531.jpg) | MOSSOT | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| [The French Alps, La Meije](https://commons.wikimedia.org/wiki/File:The_French_Alps_(Unsplash).jpg) | Thomas Jarrand | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |

Sources Wikimedia Commons. JPEG redimensionnés à 1 600 px de large, sans métadonnées. Recadrage, fondu et assombrissement des fonds. Les affiches et les films portent une attribution courte. Le crédit de la bannière figure dans la description de la fiche. Pour toute diffusion séparée de la bannière, joindre le titre, le nom du photographe, la source, le lien de licence et les adaptations indiquées dans la [checklist de publication](publishing-checklist.md). Les prises brutes et planches servent à l’inspection.

Six portraits de motards casqués proviennent de [PxHere](https://pxhere.com/en/license) sous [CC0](https://creativecommons.org/publicdomain/zero/1.0/). Le registre indique les pages des six clichés et leurs recadrages. Des marques de casque peuvent rester visibles. Les prénoms de démonstration sont fictifs, sans association revendiquée avec les personnes photographiées ou les fabricants.

Le [tracé dérivé](../../packages/app/tool/studio/data/galibier.json), issu d’un calcul [OSRM](https://project-osrm.org/), est fourni sous [ODbL 1.0, © contributeurs OpenStreetMap](https://www.openstreetmap.org/copyright). La requête d’origine est indiquée dans le registre. Les 4 086 triplets longitude, latitude, altitude combinent la géométrie routière et un échantillonnage [Mapzen / Tilezen](https://github.com/tilezen/joerd/blob/master/docs/attribution.md) Terrarium au zoom 11, avec médiane glissante sur 17 points au maximum. L’altitude est indicative, particulièrement aux tunnels et aux viaducs. Les fonds réels emploient [OpenFreeMap](https://openfreemap.org/), OpenMapTiles, OpenStreetMap et Mapzen. Le roadbook conserve sa mention IGN native. La géométrie de démonstration a été calculée avec OSRM.

Les binaires du moteur de rendu restent hors de l’archive. La validation technique ne vaut ni avis juridique ni accord de publication.
