# Captures des cartes mobiles en mode jour

Les prises utilisent les WebViews de `packages/app/assets/ride_map` en thème clair. Les positions, la météo, la pluie et les stations sont simulées localement. Les composants de navigation se superposent à la carte avec les contrôles Flutter des mêmes points GPS. Le radar montre la carte de l’application sans le panneau web. Créditer RainViewer, OpenFreeMap, OpenMapTiles, OpenStreetMap et Mapzen lors de la diffusion.

## Ressources locales

Les pilotes lisent les fichiers `studio.json` et `loop.json` du [studio cartographique](../../presentation/maps/README.md) dans `marketing/output/presentation-client/raw/maps/`, le cache de tuiles dans `marketing/.cache/film-tiles` et les ressources de campagne sous `packages/app/tool/studio/data`. Une tuile manquante produit une erreur locale 404. Le serveur ne la télécharge jamais.

Depuis la racine, avec le SDK et les ressources des [prises mobiles](../prises/README.md) disponibles, préparer les commandes de guidage et démarrer le serveur de capture.

```bash
python3 marketing/projection-mobile/prises/guide.py
python3 marketing/projection-mobile/cartes/local.py
```

## Enregistrement

Créer un onglet Chrome MCP isolé, nommé `hb-projection-day`, à l’adresse `http://127.0.0.1:18761/`. Depuis la racine, passer le texte produit par `python3 marketing/projection-mobile/cartes/browser.py setup` au champ `code` de `browser_run_code_unsafe` pour limiter les requêtes à cette origine. Pour chaque ligne du tableau, réutiliser cette commande en remplaçant `setup` par l’action, puis exécuter les lots indiqués de façon consécutive dans le même onglet. Par exemple, lancer `guide`, puis `guide 6`, `guide 32` et la suite. Les trois séquences animées ont une horloge contrôlée. Reprendre une séquence interrompue depuis sa première commande.

| Action | Commandes de suite | Résultat |
|---|---|---|
| groupe | groupe avec indices 5, 17, 29, 41, 53, 65, 77, 89, 101, 113, 125, 137 | 9,6 s de suivi des 5 autres motards |
| solo | aucune | Balade libre au-dessus de La Grave |
| guide | guide avec indices 6, 32, 58, 84, 110, 136, 162 | 12 s de guidage sur le Galibier |
| weather | weather avec indices 6, 14, 22, 30, 38, 46, 54, 62, 70, 78, 86 | 6 s du Bourg-d’Oisans à Valloire |
| radar | pluie | 13 images simulant les observations de 7 h 30 à 9 h 30 |
| roadbook | aucune | Les six points et leur ordre |
| fuel | aucune | Stations proches, sur le trajet et fiche de l’arrêt |
| boucle | aucune | Génération d’une boucle sur les routes de la campagne |

Fermer uniquement cet onglet et interrompre le serveur de capture. Avec FFmpeg et FFprobe sur le PATH, générer les fichiers finaux des cartes.

```bash
python3 marketing/projection-mobile/cartes/render.py
```

Le rendu assemble des lots à 15 prises par seconde, avec un changement d’interface GPS toutes les trois prises, puis encode les clips à 30 images/s. Le radar passe à l’observation suivante tous les deux tiers de seconde. Tous les fichiers sont sous `marketing/output/projection-mobile/maps/`. Les plans originaux restent séparés.

## Contrôle visuel

Écarter les écrans de chargement et vérifier les changements de tuiles signalés pendant les mouvements de caméra. Sur le suivi du groupe, privilégier les huit premières secondes. Quand le groupe se resserre, certains noms se superposent. Le passage à un autre niveau de détail dans la dernière demi-seconde peut entraîner la disparition de certaines routes périphériques avec le cache disponible.
