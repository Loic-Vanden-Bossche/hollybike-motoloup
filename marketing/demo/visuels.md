# Visuels de la campagne du club

Depuis la racine, `python3 -B marketing/demo/build.py` produit le jeu de données et ses médias dans `marketing/output/club/<date UTC>/`. Les fichiers publiables se trouvent sous `media/galibier-<date UTC>/`. Les dépendances Node `@napi-rs/canvas` et `sharp` sont déclarées dans le [manifeste racine](../../package.json). La génération fonctionne hors ligne avec les dépendances installées.

- `club/` contient les logos jour et nuit, la bannière du club et la couverture par défaut. [identity.py](identity.py) reprend la [palette de la marque](../assets/brand.json) et calcule les couleurs lisibles sur chaque thème.
- `portraits/` reprend les six portraits du studio dans l’ordre Lou, Maxime, Léa, Nora, Hugo et Jules. Les autres membres fictifs ont des monogrammes. Le compte de présentation conserve son portrait.
- `covers/` et `albums/` contiennent les couvertures et les souvenirs. [art.mjs](art.mjs) compose des paysages et des cartes postales de 1 200 × 800 pixels. Le choix du décor dépend du titre, des villes, de la saison et de l’identifiant stable de la sortie. Les motos du garage sont des illustrations stylisées.
- `previews/` contient les miniatures de jour et de nuit. La ligne suit les points du [roadbook](data/README.md) en projection Mercator, nord en haut. Les courbes de fond sont décoratives.

## Régénérer uniquement les miniatures

Depuis la racine, préparer un fichier JSON indexé par identifiant de trajet. Chaque point porte la longitude, la latitude, puis l’altitude. Cet exemple réduit illustre le format.

```json
{
  "test": {
    "city": "Chambéry",
    "end_city": "Chambéry",
    "coords": [[5.92, 45.57, 270], [5.89, 45.63, 310], [5.95, 45.61, 282], [5.92, 45.57, 270]],
    "km": 17
  }
}
```

```sh
mkdir -p marketing/.cache/vignettes
node marketing/demo/previews.mjs marketing/.cache/vignettes < routes.json
python3 -B -m unittest marketing.demo.test_identity
```

Le moteur écrit `test.png` (nuit) et `test-light.png` (jour) en 1 000 × 600 pixels dans le dossier indiqué. Une seule étiquette marque la boucle lorsque les deux points coïncident.

## Crédits à conserver lors du réemploi

Les [sources de la campagne](../assets/manifest.json) répertorient les fichiers d’origine, les auteurs et les licences. Les photos de Wikimedia Commons ont été redimensionnées en JPEG.

- [Galibier](https://commons.wikimedia.org/wiki/File:Col_du_Galibier,_France_(7956727872).jpg) © Robbie Shade et [alpages](https://commons.wikimedia.org/wiki/File:20190625_10_Col_du_Galibier_(48127375947).jpg) © Sjaak Kempe, [CC BY 2.0](https://creativecommons.org/licenses/by/2.0/).
- [La Grave](https://commons.wikimedia.org/wiki/File:La_Grave_-531.jpg) © MOSSOT, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/).
- Portraits du studio issus de PxHere, [CC0](https://creativecommons.org/publicdomain/zero/1.0/). Les personnages et leurs activités sont fictifs.
- Tracés © [contributeurs OpenStreetMap](https://www.openstreetmap.org/copyright), ODbL 1.0. Les détails figurent dans les [sources des tracés](data/README.md).
