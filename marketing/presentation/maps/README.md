# Cartes de la présentation client

Le banc exécute les fichiers HTML et JavaScript de `packages/app/assets/ride_map` dans un onglet Chrome MCP isolé. Le radar temporel utilise l’écran Preact du club. Les situations GPS sont alimentées par `GuideSession`, `GuideScene` et `GuideMapFrames`. Les contrôles visibles au-dessus de la carte proviennent du rendu Flutter transparent `GuidePanel` correspondant à la position exacte du moteur. Le banc ne nécessite aucun compte.

L’inventaire initial figure dans `audit.json`. Le catalogue de prises `shots.txt` est à lire avec `limits.json` et les preuves des autres bancs. Une action commandée par l’hôte mobile ou web peut être couverte par un autre chapitre. Les données de placement et de prix des stations, les mouvements des participants, la circulation, la météo, le radar et les arrêts sont simulés. Les géométries, les photos et les avatars proviennent du studio et de la campagne locale. Le détour carburant reprend la géométrie disponible sur le GPX. La liaison de l’exercice de sortie du tracé rejoint ce GPX depuis une position simulée près de La Grave. Aucune de ces données ne constitue une consigne routière réelle.

## Préparation

Depuis la racine, avec le SDK Flutter et les dépendances du projet installés, FFmpeg et FFprobe sur le PATH ou dans `marketing/.cache/bin`, exécuter les commandes suivantes. Le serveur local n’est utile que pendant la capture.

```bash
(cd packages/app && flutter test --no-pub --concurrency=1 tool/presentation/guide.dart tool/presentation/map_stills.dart)
dart marketing/presentation/maps/passage.dart
python3 marketing/presentation/maps/loop.py
python3 marketing/presentation/maps/studio.py
```

Le serveur écoute uniquement sur `127.0.0.1:18761`. Les cartes vectorielles OpenFreeMap et les altitudes Mapzen sont chargées à travers le cache du projet. Les sorties sont écrites dans `marketing/output/presentation-client/raw/maps/`. Le radar Preact nécessite aussi le serveur web de présentation sur le port 18762. Utiliser un nouvel onglet Chrome MCP réservé à ces prises avec `isolatedContext` égal à `film-maps` et l’URL `http://127.0.0.1:18761/`.

## Rejouer les prises

Les scripts de caméra constituent des fonctions à insérer entre parenthèses dans le script Playwright du MCP Chrome. La variable `page` est l’onglet local. Charger le code du fichier avec le module Chrome MCP et le passer comme fonction. Ne pas l’injecter comme élément visuel. Les fichiers `bridge.js` et `scenario.js` sont servis automatiquement. Le premier prépare le pas de temps des animations et le second fournit les données aux fonctions de l’application. Les états de transition doivent être résolus avant la capture.

- `direct(page, 'guide', {}, 414, 798, 1)` lance le guidage. Attendre `ready && guideMap.areTilesLoaded()`. Enregistrer de petits lots successifs contigus avec `capture(page,'guide',first,last,500/7,500/7,1)`. Les bornes vont de 0 inclus à 672 exclus. Sept prises font avancer d’une position GPS de 500 ms. Le montage est accéléré à 30 images/s.
- `extra(page,direct,still,key,frame)` utilise l’objet de chaque clef de `extra.json`. Répéter avec `explore` sur la position `depart` pour filmer le déplacement à l’arrêt et le retour. Pour `radar`, passer la position `travaux` après installation du texte de `rain.js` via `page.addInitScript({content})`. La date de calcul du bulletin de guidage est transposée dans la fenêtre autorisée par le service. Seules les heures apparaissent sur la carte.
- `direct(page,'live',{},794,476,1)` lance le suivi de groupe. Sur la page, appeler `studio.sendCrew(0)`, activer le bouton `crew`, attendre le cadrage et les tuiles, rappeler `studio.sendCrew(0)` et figer l’horloge par `filmClock.freeze()`. Pour 240 images utiliser `capture(page,'groupe',first,last,200,200,1)`. Le déplacement dans le temps de deux traces produit la décélération de Nora et l’arrêt de Maxime.
- Pour le relief, ouvrir `direct(page,'index',{day:true},914,484,1)`, déplacer le curseur par `studio.input('seek',3330)`, activer `mountain` puis `perspective` pour le panorama. Attendre `captured && !street && !playing`, figer l’horloge puis cliquer `play`. Avancer de 26 ms par image sur 360 images, sans injections GPS. Pour les rues de Valloire, réouvrir à 762 × 478, choisir le curseur 9805 et le mode Rues, charger jusqu’à 9970 avant le retour à 9805 puis avancer de 44,1 ms par image sur 124 images.
- Les prévisions utilisent `direct(page,'weather',{},928,636,1.3)`. Choisir `compare` puis les créneaux de départ 11 h 30 et 9 h 30 sur le même point du Galibier. Le bouton de lecture anime les prévisions avec un pas de capture de 105 ms sur 90 images. Pour le radar Preact employer `radar(page,action,rain)` avec les actions `open`, `launch`, `record` et `exit` dans cet ordre. Après chaque ouverture, attendre l’iframe prête et les tuiles chargées. Le texte de `rain.js` simule une série de 13 observations en PNG sur une grille kilométrique. Le bouton Lire, le curseur, les horodatages et les cartes sont ceux du site.
- Pour les stations, lancer `direct(page,'fuel',{},980,682,1.3)`. Passer sur le trajet avec `along`, sélectionner E10, trier par prix, puis revenir au SP98. Dans `assistant`, modifier la valeur du champ `available` de 83 à 82 via `edit-bike`, enregistrer, puis ouvrir la fiche proposée.
- Le roadbook complet s’ouvre avec `direct(page,'roadbook',{},1036,706,1.3)`. L’action `export` enregistre le GPX réalisé par la page. Pour le brouillon vierge passer `{initial:0}` puis ajouter le départ et l’arrivée par la recherche, une halte par clic de carte près de [6.30672,45.045409] et une pause de quinze minutes. `variant.js` et `flight.js` complètent la couverture du roadbook.
- `loop_camera.js` prend la fonction de `loop.js`, la fonction de `still.js` et le contenu du fichier `loop.json` compressé par gzip, encodé en base64. Les trois segments d’Annecy, de l’Arly et des Aravis alimentent la recherche. Le moteur de boucles de l’application décide de l’admissibilité du trajet. Une seule proposition est éligible sur ce réseau limité.

## Validation

Les listes d’images et la chronologie sont contrôlées avant l’encodage. Une requête de tuile hors champ peut être active pendant un panoramique. La planche de contrôle privilégie ces instants, à inspecter également dans le rendu final. Aucune image signalée en chargement par le contrôle de l’interface n’est acceptée dans les séquences.

```bash
cd marketing/presentation/maps
for name in guide groupe panorama rues weather
do
  python3 check.py "$name"
done
python3 native.py
python3 encode.py guide 672 30
python3 encode.py groupe 240 15
python3 encode.py panorama 360 30
python3 encode.py rues 124 15
python3 encode.py weather 90 15
python3 encode.py radar 13 1.5
python3 encode.py
```

Le fichier `index.json` contient uniquement les prises présentes sur disque. Le nom, le titre, la légende et les fonctionnalités de chaque prise y sont inscrits. Vérifier la lisibilité et la durée de toute nouvelle prise avant de relancer le montage. Fermer l’onglet réservé et arrêter uniquement le serveur de ce banc après utilisation.

## Compléments de contre-vérification

Les fichiers `suite-*` sont distincts des prises initiales. `python3 marketing/presentation/maps/complements.py` produit le fichier `extras.json` et vérifie que chaque point d’insertion existe. Pour reproduire ces prises indépendamment, conserver le serveur local et les fonctions de caméra ci-dessus.

- Lancer `flutter test --no-pub --dart-define=REJOIN_ONLY=true tool/presentation/map_stills.dart` depuis `packages/app`. La session intégrée poursuit effectivement le déplacement jusqu’à la fin de la liaison. Le test vérifie que l’itinéraire actif redevient le trajet d’origine et que le GPS est valide. Capturer la trame `origine` de `rejoin.json` puis superposer `hud-extra/origine.png` avec FFmpeg comme dans `native.py`, vers `suite-origine.jpg`.
- En mode Ride, passer `{rideForward:true}` à `direct` à 794 × 476. À l’arrêt, le bouton `rest` ouvre la planification. Choisir le premier bouton de `distances`, puis rouvrir le dialogue et retirer ce repère par `clear`. Réinjecter `studio.sendCrew(0)`, figer le temps, exécuter `studio.sendCrew(1)`, avancer de 225 ms puis enregistrer `suite-ride` avec les deux pas à 200 ms. Conserver les 105 premières images à 15 i/s pour arrêter la prise avant le lacet. Appeler seulement `encode("suite-ride",105,15)` du module Python `encode`.
- Dans la relecture, passer à 4410 puis choisir le mode Rues, ouvrir `moment`, avancer via `next` puis cliquer `passage`. À 6931 sur la réglette, passer en panorama par `perspective`. Sur le relief stabilisé, glisser de (552,232) à (346,258).
- Dans le roadbook à six points, ouvrir `order`, choisir « Inverser » puis valider. Sur la cinquième halte, changer le libellé en « La Grave · pause café » puis valider. Fermer et recharger la page avec `{restore:true}`. Contrôler le libellé et l’ordre des six lieux, inverser de nouveau, puis rétablir le nom initial.
- Dans la recherche de stations, l’option `{locate:true}` permet de partir du lieu de départ, d’utiliser la commande GPS pour consulter la position simulée 820 m plus loin puis de choisir E10.
- Après rotation du panorama, activer le bouton `recenter`. Vérifier que le suivi est rétabli, que le zoom revient à 1 et que la lecture reste en pause à 6931 sur la réglette. Enregistrer `suite-centre`.
- Pour le suivi sur une balade libre indépendante à La Grave, ouvrir deux fois `direct(page,'live',options,794,476,1)`, avec `{free:28670,speed:9}` puis `{free:28920}`. La WebView reçoit un itinéraire vide et uniquement les positions du journal déjà parcourues. Contrôler que `session.track.length === 0` et que la vitesse retombe à zéro entre les deux prises. Utiliser `still` pour enregistrer `suite-libre-roule` et `suite-libre-arret`.
- Dans le radar web à 9 h 30, une fois les tuiles chargées, glisser de (640,525) à (522,564), attendre 300 ms et relâcher. Enregistrer la carte décalée, cliquer sur Recentrer puis vérifier le retour de la longitude 6,3553 à 6,0312. Les deux captures `suite-radar-libre` et `suite-radar-centre` reprennent le cadrage de `radar.js` et la découpe 640 × 916 du film radar.
