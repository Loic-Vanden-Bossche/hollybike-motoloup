# Tracés de la campagne

Le catalogue contient 32 itinéraires routiers en France. Le montage fonctionne hors ligne. Les noms de départ et d’arrivée désignent des communes, pas des adresses de membres. Les durées, pauses, horaires, groupes et mesures des motos sont simulés. Les passages et l’ouverture des cols sont à vérifier avant toute sortie réelle.

## Origines

- Les géométries proviennent des données © [contributeurs OpenStreetMap](https://www.openstreetmap.org/copyright). Les lignes dérivées de ce répertoire sont fournies sous la même licence [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
- Le parcours `galibier` relit les 4 086 points de la [campagne Play](../../../packages/app/tool/studio/data/galibier.json). La [fiche des sources](../../assets/manifest.json) et les [crédits du studio](../../docs/limitations.md) en décrivent les origines. Les arrêts du roadbook incluent La Grave et les deux panoramas du Galibier. Les horodatages des participants et des photos utilisent le même départ.
- Les variantes `grave`, `alpages` et `lac` sont des itinéraires calculés avec [OSRM](https://project-osrm.org/). Dans [roads.json](roads.json), la propriété `source` donne la requête publique d’origine de chacun des quatre itinéraires OSRM. Le fichier contient les principales bifurcations et les ronds-points. Le relief reprend celui de la campagne sur les tronçons communs. Ailleurs, les altitudes sont estimées par lecture des hauteurs Terrarium au zoom 11 et médiane glissante sur 17 points au maximum. Crédits à [Mapzen / Tilezen et aux fournisseurs du modèle de terrain](https://github.com/tilezen/joerd/blob/master/docs/attribution.md). Les altitudes sont approximatives, en particulier dans les tunnels.
- Les 28 autres itinéraires réemploient les lignes planifiées du précédent jeu de démonstration HollyBike, calculées sur le réseau OpenStreetMap par [Valhalla](https://valhalla.github.io/valhalla/). La navigation y conserve le guidage géométrique de l’application. Aucun enregistrement personnel, fichier de connexion, identifiant serveur ou historique de navigation n’est inclus.

## Cartes jour et nuit

Les 64 PNG de `maps/` sont les rendus originaux produits par le service `JourneyThumbnails` de HollyBike le 27 décembre 2026 pour les 32 GeoJSON de la campagne. Chaque image conserve le tracé, le fond de carte, les repères et les crédits du moteur `JourneyPreview`. Fonds [OpenFreeMap](https://openfreemap.org/), © [OpenMapTiles](https://openmaptiles.org/), © [contributeurs OpenStreetMap](https://www.openstreetmap.org/copyright), relief [Mapzen](https://github.com/tilezen/joerd/blob/master/docs/attribution.md).

La génération vérifie [l’index des empreintes SHA-256](maps/index.json). Déplacer les dates d’une campagne conserve les miniatures. En cas de modification du tracé, importer le nouveau GeoJSON dans une bibliothèque de test HollyBike. Attendre la paire `map-v3-` du serveur puis conserver les fichiers `preview_image` et `preview_image_light` sous `maps/<nom>.png` et `maps/<nom>-light.png`. Vérifier les deux cartes avant d’actualiser les empreintes `dark` et `light` des PNG et `geometry` de l’objet GeoJSON `geometry` sérialisé par `json.dumps(geometry, sort_keys=True, separators=(",", ":")).encode()`. Les anciens aperçus `route-v3-` restent éligibles à la régénération automatique du serveur.

## Réemploi

Dans `roads.json`, chaque clé est un nom stable du calendrier. Le tableau plat `xyz` contient des triplets de différences entières cumulées à partir de zéro, dans l’ordre longitude et latitude en millionièmes de degré, puis altitude en décimètres. Le tableau de `galibier` reste vide pour éviter une seconde copie de la fiche du studio.

Le module [tracks.py](../tracks.py) décode les points et génère des GeoJSON éditables. Les lignes du roadbook ont deux coordonnées par point conformément au lecteur de l’application. L’altitude est dans le tableau `rawAltitude`. Les enregistrements simulés possèdent leurs propres points 3D, dates UTC, vitesses, indicateurs de virages et profils de route. La moto de présentation reçoit aussi les séries détaillées du bilan télémétrique.

Depuis la racine, `python3 -B marketing/demo/test_tracks.py` contrôle les distances, le profil, les pauses et la synchronisation des motos. Avec Node installé, le même test ouvre les 32 itinéraires dans le lecteur JavaScript HollyBike et en vérifie l’export GPX.
