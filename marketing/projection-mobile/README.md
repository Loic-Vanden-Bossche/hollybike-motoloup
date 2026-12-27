# HollyBike · On roule ensemble ?

Présentation Android en mode clair pour téléviseur et projecteur. Le montage dure trois minutes, en 57 plans et 14 chapitres. Les écrans présentent plusieurs sorties fictives. On suit le fil d’une balade, du premier vote au prochain départ. Il n’y a ni voix off ni séquence d’administration.

## Choisir une version

Dans `marketing/output/projection-mobile/`, les trois MP4 ont les mêmes repères et fonctionnent sans réseau.

| Fichier | Usage | Image et son |
|---|---|---|
| HollyBike-Projection.mp4 | Commenter la démo en direct avec la fiche | 1080p, musique en retrait |
| HollyBike-Mobile.mp4 | Montrer le film seul | 1080p, mixage complet |
| HollyBike-Partage.mp4 | Envoyer une copie de moins de 25 Mo | 720p, mixage complet |
| HollyBike-3min.zip | Télécharger en une fois la vidéo HD, la fiche et les crédits | Moins de 25 Mo |
| Repères.pdf | Imprimer une page A4 pour la personne qui présente | 14 prises de parole suggérées |
| HollyBike-Mobile.jpg | Annoncer la projection | Image extraite du film |

Conserver `Credits.md` et le dossier `sources/` avec les vidéos. Les fichiers contiennent aussi les mentions cartographiques et photographiques dans leurs métadonnées.

Pour une projection, régler le téléviseur sur le format original 16:9, sans agrandissement. Faire un essai à 1 min 20 s pour régler le niveau sonore et vérifier la lisibilité du guidage. Les chapitres permettent de reprendre une fonction depuis le lecteur.

## Reproduire le montage

Depuis la racine du dépôt, utiliser le [poste de montage](../bande-annonce/README.md) et les ressources du [studio de présentation](../presentation/README.md). Le montage utilise les photos de la campagne, Inter, les éléments d’identité HollyBike et les cartes déjà capturées. Aucun rendu du film long ni de la bande-annonce précédente n’est nécessaire.

Les sources suivantes restent locales, hors Git.

- Les [prises des widgets de l’application](prises/README.md) dans `marketing/output/projection-mobile/mobile/`.
- Les [captures cartographiques en mode jour](cartes/README.md) dans le dossier voisin `maps/`.
- La composition originale Sound de trois minutes à 120 BPM dans `son/echappee.wav` (48 kHz, stéréo). Garder son fichier de continuation privé avec le master de travail.
- Les plans `raw/maps/panorama.mp4` et `raw/maps/rues.mp4` et les dossiers `final/{effets,ambiances,assets,sources}` de `marketing/output/presentation-client/`. Le film souvenir intégré au téléphone provient de `docs/medias/galibier.mp4` et garde ses couleurs d’origine.

Le projet utilise Python 3.13, skia-python 144.1, Pillow, fontTools, NumPy, SoundFile, FFmpeg et FFprobe. Les scripts lisent les ressources de campagne du montage précédent via `sequence.py`.

```bash
source marketing/bande-annonce/env.sh
D=marketing/projection-mobile
python "$D/sequence.py"
python "$D/monter.py" preview
python "$D/monter.py"
python "$D/son.py"
python "$D/livrer.py"
python "$D/fiche.py"
python "$D/verifier.py"
python "$D/partager.py"
```

## Validation

Les rendus intermédiaires sont sous `work/`. Les captures de l’interface restent entières, sans zoom sur un fragment. Les repères tactiles se placent dans les coordonnées relatives de chaque capture. Vérifier leurs positions après tout changement de disposition. Les paysages en mouvement et les photos peuvent occuper tout le cadre.

`verifier.py` décode les trois exports, contrôle le format, la durée, le son, les chapitres et l’absence d’écran vide avant le fondu final. Examiner les planches `controle/montage-*.jpg` pour contrôler les cadrages des 57 plans et 22 instants supplémentaires. Les rapports JSON du même dossier contiennent les mesures et les empreintes des fichiers. Les commandes de livraison et de vérification acceptent également les noms `projection`, `mobile` ou `partage` pour travailler sur une seule copie.
