# Captures du back-office HollyBike

Le client Preact du dépôt tourne sur une origine de démonstration isolée. Les prises utilisent son véritable affichage, ses dialogues, son moteur de cartes et son encodeur vidéo. Les réponses API proviennent de la campagne locale du Galibier. Les modifications restent en mémoire et ne sont jamais transmises au club. La présidente fictive Camille Roche tient le rôle du compte de présentation.

## Préparer le plateau

Depuis la racine du projet, vérifier la présence de `marketing/output/club/20261227-022140-cartes/campaign.json`, de son répertoire `media` et de ses crédits. Les données géographiques du club, les portraits, les visuels de marque et les justificatifs proviennent de ce lot. Les photographies sont documentées dans `credits.json`.

```sh
(cd packages/frontend && VITE_BACKEND_BASE_URL=http://127.0.0.1:18762/api RAYON_NUM_THREADS=1 GOMAXPROCS=1 NODE_OPTIONS=--max_old_space_size=400 bun run vite build --outDir ../../marketing/output/presentation-client/web-client)
node marketing/presentation/web/serve.mjs
```

Démarrer aussi le relais de tuiles de `marketing/presentation/maps/studio.py` sur 127.0.0.1 au port 18761. La scène de transfert réutilise le fichier `marketing/output/presentation-client/raw/maps/galibier.gpx` produit par le roadbook. Le banc local renvoie les tuiles OpenFreeMap et les reliefs Mapzen au client sans modifier la géométrie des tracés.

## Tourner

Utiliser le serveur MCP Chrome sur 127.0.0.1. Dans l’outil de lecture de code Playwright, transmettre le contenu intégral de `capture.mjs` à la place du commentaire dans l’expression suivante. Chaque appel rejoue une scène. L’onglet de travail est identifié par le nom `film-web`.

```js
async page => await (/* contenu de capture.mjs */)(page, 'join')
```

Ordre conseillé pour chaque série, en redémarrant uniquement le serveur de démonstration entre les séries pour retrouver les données initiales.

- Accès et administration avec `join account privacy intro home agenda sort brand customize places invites members reports branches conf`.
- Consultations avec `polls winner`.
- Organisation avec `create calendar copy switchstep sharing cancel`.
- Sorties du club avec `registration limits group participants kick signal live end`.
- Préparation avec `transfer gpx map variant fuel stages tripedit`.
- Après le retour avec `inbox summary finance budget receipt proof`.
- Garage et souvenirs avec `garage changebike service atlas gallery`.
- Studio avec `studio` puis `export` à la fin de l’encodage sur l’onglet visible. La vidéo WebM provient du Blob de sortie de l’application.

La lecture des cartes peut prendre plusieurs secondes sous rendu logiciel. Vérifier visuellement chaque aperçu avant le montage. Les scénarios de météo radar utilisent le lot cartographique. Les stations, prix, travaux, états des inscriptions et positions des pilotes sont simulés. Le détour autour du lac d’Annecy utilise deux géométries enregistrées, avec les mêmes points de départ et d’arrivée. La demande de calcul ne contacte aucun service de guidage.

## Vérifier

```sh
node --check marketing/presentation/web/serve.mjs
node --check marketing/presentation/web/capture.mjs
python3 marketing/presentation/web/check.py
```

Les plans et l’index de montage se trouvent dans `marketing/output/presentation-client/raw/web`. Chaque fichier JPEG mesure 1 600 × 900. Le champ `tap` éventuel désigne le point d’action en pixels depuis le coin supérieur gauche. Le contrôle vérifie les dimensions, l’unicité des noms, les références de l’inventaire et les points d’action. Les réserves de preuve visuelle sont renseignées dans `limits.json`. Les fichiers téléchargés sont vérifiés dans la session de démonstration, sans afficher le navigateur ni le gestionnaire de fichiers.

## Contrôler les téléchargements

Pour reproduire les exports, démarrer également `node marketing/presentation/web/downloads.mjs` sur 127.0.0.1 au port 18763 puis jouer les scènes `receipts` et `openfiles`. La scène `proof` montre les résultats de filtres et le bouton CSV. Le garage de la campagne comporte des valeurs kilométriques négatives pour des opérations passées. La simulation applique la même correction aux données et aux PDF via `invoice.py`, qui appelle l’utilitaire de campagne du dépôt. Les factures portent la mention d’exemple fictif.

```sh
uv pip install --target marketing/.cache/web-pdf --no-deps pypdfium2
PYTHONPATH=marketing/.cache/web-pdf python3 marketing/presentation/web/open_invoice.py
```

Jouer ensuite la scène `pdf`. Elle affiche le spécimen rendu par PDFium dans Chrome. Les fichiers CSV et ICS s’ouvrent en texte brut dans ce navigateur. Ces vues de vérification restent en annexe dans `raw/web/exports`. L’examen complémentaire de la couverture est consigné dans `review.json`. Arrêter les deux serveurs éphémères à la fin de la séance.

## Note de revue sur les variantes routières

La première version de l’inventaire attendait pour `web.alternate` une « proposition modifiable ». La vérification du composant [Alternative](../../../packages/frontend/src/club/RideTools.tsx#L63-L167) établit que le calcul conserve les arrêts et affiche deux cartes à comparer, sans mettre à jour la sortie. L’inventaire a été corrigé pour décrire ce comportement. Les prises `0811-avis.jpg` et `0812-variante.jpg` montrent le lancement du calcul et la comparaison obtenue. La séquence démontre cette comparaison uniquement.

## Compléments de la revue indépendante

Le lot supplémentaire s’appuie sur le même client et sur le même serveur de tuiles. Il conserve ses propres captures et son propre index dans `raw/complement`. L’inventaire `complement.json` ajoute dix objectifs aux références de `audit.json`.

```sh
node marketing/presentation/web/serve.mjs --complement
```

Jouer les séquences suivantes via MCP Chrome sur l’origine locale. Le préfixe de fichier protège le premier lot de captures. Pour les deux séries de gestion et la série de contrôle, redémarrer le serveur de démonstration entre les séries pour retrouver les données de départ.

- `addimage`, `memberaccess`, `invitemail` ajoutent une photo, modifient puis retirent un compte de test et sollicitent le service local d’invitation. Les valeurs masquées sont fictives, aucune messagerie n’est contactée.
- `addspot`, `addsite`, `sitephoto` se jouent dans cet ordre. Chaque clic sur la carte utilise la projection des coordonnées par MapLibre. Le commentaire et la confirmation de passage restent dans le serveur éphémère. Le lieu de l’Oisans, sa promotion et sa galerie sont créés dans cette simulation.
- `addimage`, `checkpassword`, `checkcapacity`, `checkmembers`, `checkreport`, `checkgarage`, `checkqr`, `checkpublish`, `checkmovie` complètent la démonstration avec les preuves initialement manquantes. La photo signalée est ouverte dans son onglet de consultation. Le PNG est relu à partir du téléchargement Chrome. La vidéo lue par Chrome provient du fichier WebM encodé dans le premier lot.

Exécuter `python3 marketing/presentation/web/check.py --complement` pour contrôler l’intégrité du lot et les références aux deux inventaires. Les vues de la confirmation native du retrait d’une participation et des effectifs agrégés par rythme restent absentes du complément. La suppression d’un utilisateur dans les prises 2315 et 2316 concerne le compte fictif et constitue un parcours distinct.

## Reprises sur la capacité et la copie du parcours

Démarrer le relais de tuiles et `node marketing/presentation/web/serve.mjs --extras`. Le pilote MCP Chrome utilise les scènes `checkkick` et `checkcopy`. Les six prises supplémentaires totalisent 25 secondes. Elles sont consignées dans `raw/complement/extras.json` et contrôlées avec `check.py --complement`.

- Les prises 2360 et 2361 complètent le retrait de Lou des plans 0724 et 0725. Le compteur passe de sept inscrits sur huit à six sur huit. Le navigateur a vérifié puis accepté la confirmation native prévue par [EventParticipants.tsx](../../../packages/frontend/src/events/EventParticipants.tsx#L128). Seuls le bouton, la participante, les deux compteurs et le message de succès sont visibles dans les prises.
- Les prises 2362 à 2365 suivent le plan 0810. La Grave est renommée dans la copie et sa pause passe de quinze à quarante-cinq minutes. Au retour dans la version de la bibliothèque, le nom et les quinze minutes d’origine restent visibles.
- Les [présences](../../../packages/frontend/src/events/EventGroup.tsx#L143) sont comptées pour la sortie entière. Les [lignes des membres](../../../packages/frontend/src/events/EventGroup.tsx#L207-L216) montrent le rythme et le rôle de chacun. Elles ne présentent aucun sous-total par rythme. Les plans 0716 et 0717 restent les preuves de la répartition individuelle.
