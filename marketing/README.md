# HollyBike · studio Google Play

[Voir la bande-annonce sonorisée](https://www.youtube.com/watch?v=FqwB0uIFPao) · [Ouvrir le film souvenir Android](../docs/medias/galibier.mp4?raw=true) · [Présentation de HollyBike](../README.md)

Le studio produit huit affiches de téléphone, une couverture et deux montages muets de 30 s en français. Trois autres montages verticaux présentent la relecture 3D, les scènes de route et la visite complète. Les écrans, la navigation et la relecture 3D proviennent de l’app. Une sortie de démonstration associe un itinéraire routier du Galibier, quatre photographies du massif, six portraits de motards et des données simulées. Le studio compose les prises sur une fresque et les anime avec Bun, TypeScript, Skia et FFmpeg. Les originaux et les archives restent locaux dans `marketing/output`. Les [médias du README](../docs/medias/) sont des versions allégées.

## Faire une démo du club

Le [parcours de démonstration HollyBike](demo/README.md) reprend les personnages et les lieux du studio. Il contient le calendrier, le générateur et les instructions de réemploi. Chaque campagne a sa propre galerie hors ligne dans `marketing/output/club/`.

## Voir la campagne

La [fiche française](google-play/fr-FR/README.md) regroupe les textes, les crédits et l’aperçu des 24 captures pour téléphone et tablettes. Le [manifeste du lot complet](google-play/fr-FR/manifest.json) identifie les fichiers de la livraison locale. Le ZIP du studio décrit ci-dessous couvre les formats téléphone et les deux bandes-annonces.

![Film souvenir sur Android, du Bourg-d’Oisans à Valloire](google-play/fr-FR/film-souvenir.webp)

Depuis la racine du dépôt, sur le poste de rendu avec les sorties déjà produites, lancer `bun run marketing:studio` puis ouvrir [le studio local](http://127.0.0.1:4381/). Arrêter avec Ctrl+C dans le terminal qui l’a lancé. Le [fichier HTML](output/fr-FR/qa/index.html) est aussi consultable directement. Comparer les sources avec « Captures brutes », changer l’espacement, cliquer sur une affiche pour l’ouvrir à sa taille native et utiliser les chapitres du film. Les marges de contrôle et le masque de lecture restent dans la galerie.

| Contenu local | Accès |
|---|---|
| Livraison | [Nom du ZIP, taille et SHA-256](output/package.json) |
| Captures et clips Android | [Sources](output/sources/fr-FR/) et [journal de prise](output/sources/fr-FR/captures.json) |
| Ordre et descriptions | [Manifeste](output/fr-FR/listing-assets.json) et [textes alternatifs](output/fr-FR/alt-text.json) |
| Fiche | [Téléphone](output/fr-FR/phone/) et [couverture](output/fr-FR/feature-graphic.png) |
| Films | [Google Play 16:9](output/fr-FR/trailer-16x9.mp4) et [variante 9:16](output/fr-FR/trailer-9x16.mp4) |
| Film souvenir de l’app | [Le Galibier en 60 secondes](output/film-souvenir/galibier.mp4) · [Données et crédits](assets/manifest.json) |
| En mouvement | [Immersion 3D et souvenirs, 18 s](output/fr-FR/immersion-3d.mp4), [35 s sur la route](output/fr-FR/sur-la-route.mp4) et [douze images du film](output/fr-FR/qa/mouvement.png) |
| Visite complémentaire | [10 chapitres en 60 s](output/fr-FR/visite-galibier.mp4), [sources et crédits](output/fr-FR/visite-galibier.json) et [10 vues détaillées](output/sources/fr-FR/details/) |
| Masters | [Panorama](output/masters/fr-FR/panorama.png), [02–03](output/masters/fr-FR/pair-23.png), [06–07](output/masters/fr-FR/pair-67.png), [couverture HD et films](output/masters/fr-FR/) |
| Contrôle | [Planche](output/fr-FR/qa/contact-sheet.png), [galerie](output/fr-FR/qa/index.html), [rapport](output/fr-FR/qa/validation.json) |

## Régénérer

Pour un nouveau poste, suivre d’abord le [guide Android](docs/capture-guide.md). Il précise les versions, l’installation des dépendances et la création de l’émulateur dédié. La première exécution peut installer l’APK de débogage sur cet AVD. Aucun compte de production.

```sh
bun run marketing:doctor
bun run marketing:sync-brand
bun run marketing:test
bun run marketing:build --locale fr-FR
bun run marketing:studio
```

`build` contrôle les prérequis, synchronise la marque si elle a changé, réutilise les prises vérifiées ou les refait, compose les PNG, monte les films, produit les épreuves et valide le résultat. Une série déjà inspectée est empaquetée. Si les pixels ou les sources ont changé, la galerie reste disponible pour la nouvelle inspection. `--strict` exige une revue valide.

### Reproduire le film souvenir de l’app

Depuis `packages/app`, exécuter `flutter test --no-pub --dart-define=FILM_FULL=true tool/studio/preview_film_test.dart -r expanded` avec Flutter, curl et FFmpeg dans le PATH. Sans `FILM_FULL`, le test produit une épreuve d’une image par seconde dans le cache. Le film utilise les images du même `FilmPainter` que le lecteur et l’export MP4 de l’app. FFmpeg encode ici les 1 440 images à 24 i/s au format 720 × 1 280. L’export sur téléphone emploie l’encodeur Android.

Sur cette sortie, vérifier les rues et les bâtiments entre 5 et 9 s au Bourg-d’Oisans puis entre 44 et 48 s à Valloire. Le panorama suit la route et les six traces horodatées entre les deux villages. Les trois photos apparaissent aux km 23,8, 28,7 et 45,1. Les plans rapprochés dépendent des données cartographiques disponibles près des extrémités de l’itinéraire prévu. Les hauteurs des bâtiments peuvent être estimées.

La démo suit six enregistrements simulés. Le trajet prévu permet de préparer les tuiles OpenFreeMap des deux villages et le relief Mapzen. Les hauteurs des bâtiments proviennent du fond de carte et peuvent être estimées. Les vues rapprochées dépendent des données disponibles. Sans itinéraire prévu, l’app ne demande aucune tuile à partir des positions des motards ou des photos. Les sources et licences du [manifeste](assets/manifest.json) accompagnent la démo, qui reste hors du ZIP Play.

### Travailler sur une étape

```sh
bun run marketing:capture
bun run marketing:record
bun run marketing:render:images --panel 02 --preset preview
bun run marketing:render:images --target feature-graphic
bun run marketing:render:images
bun run marketing:render:videos --preset preview
bun run marketing:render:videos --preset final --target 16x9 --force
bun run marketing:render:videos --preset final --jobs 2
bun run marketing:tour
bun run marketing:validate
```

Les trois films supplémentaires de 18 s, 35 s et 60 s restent séparés du ZIP Google Play. Les deux premières commandes refont respectivement les photos d’écran et les prises animées. Les exécuter uniquement pour remplacer les sources. Les rendus d’images partiels et tous les aperçus vont dans `qa`. La commande images sans filtre écrit les PNG finaux. La vidéo accepte `16x9` et `9x16`. Un film à la fois par défaut, deux au maximum. `--force` réencode les films. Les épreuves basse résolution sont destinées à l’itération.

### Relire et livrer

1. Vérifier les sources, les textes et la [provenance](assets/manifest.json). Examiner toutes les images à plusieurs tailles, les raccords et la couverture. Lire les cinq films en entier et ouvrir les planches de transitions.
2. Après une nouvelle inspection, consigner dans [review.json](review.json) la valeur `fingerprint` du rapport, la date, le relecteur, les noms effectivement vus, la méthode, les corrections, les droits et la source officielle vérifiée. Le pipeline ne renouvelle jamais cette attestation automatiquement.
3. Exécuter les deux commandes suivantes. Le ZIP ne contient que les onze médias et quatre fichiers de métadonnées. Suivre la [checklist de publication](docs/publishing-checklist.md).

```sh
bun run marketing:validate --strict
bun run marketing:package
```

## Modifier la campagne

- [Audit de marque](docs/brand-audit.md), [inventaire des vues](docs/feature-inventory.md), [direction créative](docs/creative-direction.md) et [limites](docs/limitations.md).
- [Données de démonstration](../packages/app/tool/studio/fixtures.dart), [point d’entrée isolé](../packages/app/tool/studio/main.dart) et [scénarios](src/capture.ts). Tester avec `flutter test test/studio_test.dart` dans `packages/app`.
- [Textes, cadrages et chronologie](src/campaign.ts), [illustration et téléphone](src/art.ts), [découpes](src/stills.ts) et [montage](src/video.ts). Le paramètre `masterCrf` pilote la qualité du master vidéo.
- [Contrôles](src/validation.ts) et [tests](tests/contracts.test.ts). L’empreinte des prises couvre les sources Flutter, ressources, manifestes de dépendances, scénarios, contrat de marque et lanceur de capture. Le calcul du [trajet, des positions et du bulletin](../packages/app/tool/studio/pass.dart) reste dans le lanceur debug. Les clés de rendu ajoutent les médias concernés, le code graphique et le verrou Bun. Un changement de fichier non lié au produit, comme une note de documentation, n’impose aucune nouvelle prise.
