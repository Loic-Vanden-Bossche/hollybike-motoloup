# HollyBike sur Android · audit de marque

Relevé du 26 décembre 2026. Chemins Flutter relatifs à `packages/app`. Le point d’entrée habituel a été lancé sur Android 36 jusqu’à l’identification. L’observation des vues connectées repose sur les widgets de l’application alimentés localement. Les [prises Android](../output/sources/fr-FR/) et [la galerie](../output/fr-FR/qa/index.html) permettent de comparer le résultat. Les éléments du back-office web n’interviennent pas dans cette campagne.

## Source de vérité

- `lib/theme/holly_theme.dart`, `lib/theme/spacing.dart` et `lib/theme/widgets/brand.dart` définissent la hiérarchie. `lib/theme/widgets/ride_trail.dart` fournit le vocabulaire du tracé. `lib/event/home/home_landscape.dart` dessine les reliefs, la lumière et la moto selon l’heure. L’accueil nocturne et le carnet clair ont été observés directement.
- `tool/studio/export.dart` lit les thèmes, les styles de titres, RideSpacing, AtlasPaper et les durées des pages. Il peint aussi le vrai HomeLandscape par temps clair à 19 h le 10 juillet, sur une surface logique de 720 × 300 au facteur 4. Le résultat est dans [assets/brand.json](../assets/brand.json) et [landscape.png](../assets/landscape.png). Les champs `reference` reprennent des constantes privées relevées dans les composants. Les champs `poster` relèvent uniquement de la composition.
- `brand.lock.json` lie cet export aux fichiers d’origine, au générateur, à la police et aux marques. Une divergence impose de resynchroniser et de vérifier visuellement les constantes reportées. Les captures dépendent en outre de tout `lib` et des assets.

| Usage | Nuit | Jour |
|---|---|---|
| Fond et surface basse | #0A151C / #060F15 | #EFF5F4 / #E0EBEA |
| Carte et bord | #13252E / #496572 | #FFFFFF / #9DB4B7 |
| Texte principal et secondaire | #ECF7F6 / #A7BFC3 | #132E36 / #48616A |
| Sélection et itinéraire | #55E1C3 | #00695F |
| Action et texte associé | #FF9456 / #0A151C | #B04416 / #FFFFFF |
| Graphique et repère chaud | #90BFFF / #FFC071 | #215FAD / #A45108 |
| Erreur | #FF899A | #BC3049 |
| Papier, terre, eau de l’atlas | #0C202A / #253639 / #102B40 | #FFF9E9 / #F1ECD9 / #ACD6D7 |
| Tracé et épingle de l’atlas | #6EF0D2 / #FFAB6B | #005950 / #EF8345 |

## Lecture et formes

Inter variable est déclarée dans `pubspec.yaml`. Titres de 28 à graisse 800, approche −0,8, puis 18 à 700, approche −0,4 et 14 à 700. Petits contrôles autour de 13 à 600–700. Les chiffres importants sont isolés avant les unités. Les CTA en cuivre gardent un contraste fort. Les sélections emploient un voile de menthe à environ 12 %. Espacements logiques de 8, 12, 16 et 24. Boutons de rayon 14 avec léger relief vertical, cartes de rayon 22–24, liseré fin, ombre diffuse. Les courbes topographiques de RideBackdrop restent discrètes, autour de 13 % d’opacité.

`tool/render_brand.dart` et `assets/icon/{icon,brand}.png` fournissent le symbole et la signature bicolore. Le composant de marque associe un symbole de 54 à un nom d’environ 30, graisse 810, approche −1,45 et espace de 12. Les compositions réutilisent leurs pixels originaux, recadrent le transparent et conservent leurs proportions. Sur fond sombre, le nom reste clair et menthe. La couverture réserve le centre au bouton Play et laisse une marge à gauche du nom. Pour cette campagne, garder au moins une demi-hauteur du symbole libre autour du bloc dans les nouvelles compositions.

## Carte et mouvement

`lib/journey/navigation/guide_canvas.dart` oriente un tracé lisible en menthe #53EDCB de nuit ou vert #006052 de jour avec des changements de direction #FFA361. `lib/profile/rider/{atlas_paper,atlas_sketch}.dart` superpose papier, aplats par département, frontières, repères et tracés à double contour. Les secteurs de `lib/user_journey/debrief/turn_profile.dart` alternent accents menthe et bleu. Conserver les couleurs des données et leurs légendes.

`lib/app/route_motion.dart` associe translation verticale de 1,8 % et fondu easeOutCubic en 220/170 ms, fondu easeInOut entre onglets. `lib/app/app_router.dart` module les durées selon la navigation. Transition de thème en 220 ms. Le paysage vit à une échelle plus lente. Le film garde les mouvements de Flutter et des cartes Android. Les prises GPS sont accélérées. Les gros plans du convoi, du guidage et de la relecture suivent le téléphone image par image.

## Transposition

Une action ou un résultat concret par vue, vocabulaire du club et de la balade, vouvoiement et deux lignes courtes. L’approche serrée des titres, les bleus pétrole, la forêt, la lumière cuivrée et le trajet relient les huit vues. Le cuivre adouci #FFAB6B distingue météo, guidage et bilan. Les vues de la campagne utilisent les styles natifs de cartography.js et le relief de terrain.js. Les photos du Galibier et de La Grave remplacent l’illustration du paysage dans le décor des affiches. La projection, le cadre aluminium et son ombre appartiennent à l’affiche. Éviter les écrans recomposés, les fausses cartes, le néon, les paysages photo génériques, les reflets sur le texte, les promesses de vitesse, de sécurité ou de classement.
