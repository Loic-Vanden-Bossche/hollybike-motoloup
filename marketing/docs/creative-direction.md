# Du départ au carnet

La première image doit répondre à « Qu’est-ce que je peux faire avec mon club ? ». Les deux suivantes passent du choix d’une boucle au premier virage. Le regard suit ensuite le tracé, des virages du jour à l’ensemble des sorties. L’écran clair des badges clôt la séquence sur un retour à la lumière du jour.

## Une seule fresque

[La planche](../output/fr-FR/qa/contact-sheet.png) sert à lire les titres à largeur réduite. [Le panorama](../output/masters/fr-FR/panorama.png) permet de contrôler le dessin en continu. Le relief procédural emploie les silhouettes emboîtées, les conifères, la lune et le soleil de l’accueil. Les courbes suivent le terrain. Le chemin menthe et ses points cuivre sont décoratifs. La géographie de l’application reste à l’intérieur des écrans et de la loupe d’atlas.

[art.ts](../src/art.ts) dessine une surface de 11 520 × 2 560. [stills.ts](../src/stills.ts) prélève huit fenêtres contiguës, origine horizontale `index × 1440` à partir de zéro. Les raccords supportent une gouttière ou un affichage séparé.

- 01, écran de face, signature au-dessus du titre et premier évènement immédiatement lisible.
- 02–03, le soleil à la jonction et les inclinaisons opposées conduisent de la boucle au guidage. Les écrans, instructions et titres restent entiers.
- 04–05, les appareils agrandis cadrent le graphique puis les écarts. La comparaison place son titre en bas pour ménager le contenu du tableau. Les bords de l’appareil et les suites de listes peuvent sortir du cadre.
- 06–07, la loupe traverse la séparation. Elle provient des pixels de l’atlas sur la prise 07. Les deux écrans complets et le crédit cartographique restent indépendants.
- 08, la carte de niveau, la progression et les premiers badges forment la conclusion.

Le téléphone générique est un volume extrudé en projection orthographique. Rotation latérale limitée à 13°, roulis à 5°, verre, tranches, boutons et texture à la même échelle. Les coupes hautes ou basses sont volontaires. Aucun reflet sur les données. La marge de travail nominale est de 92 px et la mesure réelle de la ligne laisse au moins 73 px de chaque côté. Le titre reste sur deux lignes. Vérifier les extrémités optiques après chaque changement de texte.

## Film et couverture

Les compositions horizontale et verticale partagent [une chronologie](../src/campaign.ts). Le téléphone dispose de sa propre trajectoire dans chaque cadre. En horizontal, la consigne de guidage agrandie réutilise la même image vidéo à la même seconde. Le raccord du carnet à l’atlas aligne les deux appareils. Les accroches s’effacent avant la traversée de leur colonne.

| Images incluses à 30 i/s | Scène |
|---|---|
| 0–99 | Défilement de l’agenda |
| 100–201 | Sélection de la boucle |
| 202–330 | Approche du virage |
| 331–439 | Lecture du bilan |
| 440–527 | Passage à la comparaison |
| 528–628 | Ouverture de la carte |
| 629–733 | Choix d’un trajet |
| 734–789 | Badges obtenus |
| 790–839 | Fondu vers la signature et la moto |

Les glissements occupent les 18 dernières images de chaque changement de scène. L’app apparaît dès la première image. Environ 94 % de la durée précède le carton final. La couverture 1 024 × 500 reprend le paysage Flutter et la signature à gauche. Le centre porte le ciel et le lac pour absorber l’icône de lecture. La moto et le nom restent visibles dans la simulation de recadrage.

## Points de contrôle

Comparer les [trois premières vues](../output/fr-FR/qa/first-three.png), le [carrousel espacé](../output/fr-FR/qa/carousel-gaps-preview.png), les deux diptyques et les [transitions horizontales](../output/fr-FR/qa/trailer-16x9-transitions.png). Lire les deux films en entier. Contrôler le rapprochement de la consigne, les raccords à 14,67 et 17,60 s, l’ouverture du sélecteur et la fin. Les corrections de la version examinée sont consignées dans [review.json](../review.json).
