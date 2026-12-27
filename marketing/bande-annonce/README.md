# HollyBike · On roule où dimanche ?

Bande-annonce indépendante de 1 min 56 s, en français, sans voix off. Les 47 plans accompagnent une sortie du premier vote au bilan. Les dix chapitres MP4 permettent de revenir directement à une fonctionnalité en démonstration. La musique originale est calée à 120 BPM. Le plan du Galibier à 36 s est une animation de montage réalisée avec les altitudes Mapzen et le tracé du club.

Les livrables sont dans `marketing/output/bande-annonce/`.

- `HollyBike-Bande-Annonce.mp4` pour la projection, 1920 × 1080 à 30 images/s avec son stéréo AAC.
- `HollyBike-Leger.mp4` pour le partage, 1280 × 720, avec la même durée et les mêmes chapitres.
- `HollyBike-Bande-Annonce.jpg` pour l’affiche, extraite du film.
- `Credits.md` et `sources/` à conserver avec la vidéo.
- `controle/` pour la vérification des deux encodages et les planches de contrôle.

## Restaurer le poste de montage

Depuis la racine du dépôt, utiliser le [studio de présentation](../presentation/README.md) pour Python 3.13, FFmpeg et FFprobe. Prévoir un compilateur C++17 et libEGL.so.1. Sur la machine de montage, libEGL est extraite dans `marketing/.cache/trailerlib/` sans installation système.

```bash
uv pip install --target marketing/.cache/trailerlib --python marketing/.cache/studio/bin/python \
    --no-deps skia-python==144.1 pybind11==3.1.0
source marketing/bande-annonce/env.sh
```

Conserver localement les éléments suivants, hors Git.

- La campagne `marketing/output/club/20261227-022140-cartes/` avec ses images et son registre.
- Les dossiers `raw/{maps,mobile,web}`, `final/{effets,ambiances,sources,assets}` dans `marketing/output/presentation-client/`. Le montage lit uniquement les prises et ressources de ce dossier.
- Les tuiles d’altitude de la traversée dans `marketing/.cache/film-tiles/dem/`, aux niveaux 10 à 12. Le plan intermédiaire `work/massif.mp4` suffit pour remonter le film sans recalculer le relief.
- La bande originale `marketing/output/bande-annonce/son/sommets.wav` en stéréo à 48 kHz et son fichier de travail associé. L’enregistrement original est nécessaire pour retrouver la même interprétation.

## Reconstruire la bande-annonce

```bash
source marketing/bande-annonce/env.sh
python "$T/massif.py"               # seulement pour recalculer le relief
python "$T/scenes.py"               # disponibilité des prises et durée
python "$T/render.py" preview       # aperçu des compositions
python "$T/render.py"               # clips puis assemblage
python "$T/audio_mix.py"
python "$T/deliver.py"
python "$T/verify.py"
```

Pour changer une séquence, éditer son entrée dans `scenes.py`. Les temps de début sont en secondes. Les champs `offset` et `speed` s’appliquent aux vidéos. Le préfixe `v:` désigne un film, `m:` une carte et `w:` un écran web. Les autres prises sont des écrans Android. Le rendu préserve les proportions de chaque interface et garde les titres à l’extérieur. Les photos d’ambiance peuvent occuper toute l’image.

La commande `python "$T/render.py" 24` recalcule uniquement le plan de guidage si sa composition a changé. Relancer ensuite le rendu sans arguments pour assembler tous les clips. Après une modification de durée, revoir les points de synchronisation dans `audio_mix.py` et les chapitres dans `deliver.py`.

La vérification décode les deux fichiers en entier, contrôle la durée, la cadence, les pistes audio, les chapitres, les aplats de transition et le poids du fichier léger. Les planches `montage-0.jpg` à `montage-4.jpg` sont extraites du MP4 Full HD pour la revue visuelle des titres, des commandes et des changements de direction.
