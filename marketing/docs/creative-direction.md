# La route du Galibier

La première image restitue le relief et la position des compagnons dans l’application. La sortie se prépare ensuite dans le club, avec son roadbook et sa météo. Le guidage conduit à la carte de groupe. Les souvenirs du col et les statistiques terminent la traversée. Cette narration réunit la préparation d’une prochaine sortie et la relecture d’une édition passée.

## Composition

- Inter, logo et mot-symbole locaux. Bleu pétrole de nuit, vert menthe, blanc givré et cuivre clair. Le dessin des courbes et le filet à double contour reprennent les motifs de l’app. Ils restent derrière les téléphones. Le relief des captures vient du moteur du produit.
- Trois photographies du massif couvrent la fresque de 11 520 × 2 560 px. Les fondus ont lieu à l’intérieur des images. Les raccords 02–03 et 06–07 traversent la route décorative. Les écrans convergent vers ces raccords en gardant les noms et commandes dans leur propre panneau. La météo, le panorama et le bilan restent frontaux.
- Le verre et le cadre sont projetés ensemble en vue orthographique. Aucun reflet sur les textes. Les prises de 1 080 × 2 160 sont redimensionnées proportionnellement. Taille, rotation et décalage figurent dans [campaign.ts](../src/campaign.ts).
- [Couverture](../output/fr-FR/feature-graphic.png) de 1 024 × 500 px obtenue depuis un rendu double. Les lacets forment le sujet. Le mot-symbole à gauche reste distinct de la commande de lecture centrale.
- Les [épreuves](../output/fr-FR/qa/) incluent la fresque, les trois premiers panneaux et les couples sans gouttière et avec 36 px d’écart. Le contrôle final compare les pixels des huit découpes et des deux diptyques avec le master.

## Montage

Les bandes-annonces durent 900 images à 30 i/s. Le téléphone occupe davantage de place en portrait. En paysage, les gros plans du relief, des consignes, des cinq motards et des souvenirs suivent exactement la vidéo de l’écran. Le roadbook et la météo conservent une vue d’ensemble à gauche pendant la démonstration.

| Images incluses | Action |
|---|---|
| 0–92 | Relief et compagnons en mouvement |
| 93–146 | Défilement de l’agenda |
| 147–203 | Survol de l’itinéraire |
| 204–275 | Prévisions puis comparaison des départs |
| 276–488 | Droite serrée, gauche, gauche serrée puis droite |
| 489–629 | Cinq motards avancent dans les lacets |
| 630–833 | Souvenirs des km 45,1 et 49,7 |
| 834–899 | Bilan et comparaison du groupe |

Le décor avance pendant les neuf dernières images de chaque plan avant le suivant. Le téléphone glisse en portrait. En paysage, sa taille et son angle se raccordent à la coupe pour garder l’écran entier. Le [montage](../src/playback.ts) conserve les intervalles relatifs des images Android et accélère chaque prise selon sa durée utile. Une prise trop courte déclenche une erreur. Les statistiques restent visibles jusqu’à la fin du film.

[Sur la route](../output/fr-FR/sur-la-route.mp4) enchaîne le groupe pendant 7,5 s, le guidage pendant 16 s et les souvenirs pendant 11,5 s. La [visite](../output/fr-FR/visite-galibier.mp4) reprend ces trois séquences et détaille les autres fonctionnalités. Elle réserve deux secondes à la liste des six motards avant la relecture. Les autres écrans proviennent des clips Android.
