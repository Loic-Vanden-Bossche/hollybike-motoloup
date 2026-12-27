# HollyBike · La route du Galibier

Ce dossier isole les pilotes de démonstration et la chaîne de montage du produit. Le point d’entrée pour une réunion est `marketing/output/presentation-client/final/index.html`. Le rendu n’a besoin d’aucun serveur de production. Le téléphone utilise le moteur de tests Flutter. Les écrans Preact, les cartes et leurs données locales sont documentés dans les trois procédures de tournage.

## Restaurer un poste de montage

Lancer les commandes depuis la racine du dépôt. Prévoir Python 3.13, Bash, FFmpeg avec libx264, AAC et libmp3lame, FFprobe, une base de fuseaux horaires et au moins 16 Gio libres pour un nouveau rendu. Deux cœurs suffisent. Pour les outils installés dans le cache du projet, le script prend en compte les répertoires ci-dessous.

```bash
uv venv --python 3.13 marketing/.cache/studio
uv pip install --python marketing/.cache/studio/bin/python -r marketing/presentation/requirements.txt
mkdir -p marketing/.cache/bin
ln -s "$(marketing/.cache/studio/bin/python -c 'import imageio_ffmpeg as f; print(f.get_ffmpeg_exe())')" marketing/.cache/bin/ffmpeg
npm install --prefix marketing/.cache/av --no-audit --no-fund @ffprobe-installer/linux-x64
ln -s "$PWD/marketing/.cache/av/node_modules/@ffprobe-installer/linux-x64/ffprobe" marketing/.cache/bin/ffprobe
```

Conserver localement les sources suivantes. Le dépôt seul ne contient pas les rushes ni la bande originale.

- La campagne photographique `marketing/output/club/20261227-022140-cartes`, son dossier media et son fichier de crédits.
- Sous `marketing/output/presentation-client`, les dossiers `raw`, `audio/raw` et les index JSON, dont les prises de complément et les téléchargements. Sauvegarder les WAV originaux. Les fichiers de reprise privés de Sound sont conservés à part des livrables et ne doivent pas être diffusés.
- L’inventaire et le storyboard initiaux dans `inventory`, ainsi que `JOURNAL.md`. Le rapport final apporte les ajouts faits après relecture. L’export du Galibier sous `docs/medias` reste intact.

## Refaire une prise

Les recettes concernent [Flutter](mobile/README.md), [les cartes](maps/README.md) et [le bureau](web/README.md). Utiliser exclusivement des services locaux de démonstration, avec le serveur MCP Chrome sur 127.0.0.1. Les pilotes de test sont dans `packages/app/tool/presentation`. Les dernières reprises de l’agenda, des nuitées et du budget se font avec `python3 packages/app/tool/presentation/followup.py` dans le même environnement Flutter. Les scénarios sont indépendants. Sauvegarder l’index et le fichier de prise avant une nouvelle capture. Un même nom de fichier ne doit pas servir à deux prises distinctes.

La variante du parcours du Galibier utilise les fonctions de `maps/variant.js` et `maps/flight.js`. Pour le survol, encoder les fichiers numérotés de `raw/maps/survol` à 30 images/s avec libx264, CRF 15, format yuv420p et dimensions paires, sous `raw/maps/option-survol.mp4`. Une nouvelle ligne dans un fichier extras.json peut définir son voisin précédent avec le champ after. Respecter l’ordre des dépendances.

## Reconstruire

```bash
marketing/presentation/rebuild.sh 8 13
marketing/presentation/rebuild.sh
```

La première commande ne rend que deux chapitres et écrit edit-partial.json. La seconde reconstruit le montage complet. Les plans sont mis en cache dans masters et les images témoins dans qa. La clé inclut la prise et les choix de montage. Après un changement de dessin global, changer la révision de rendu dans movie.py. Les valeurs par défaut de HB_CRF et HB_PRESET sont 15 et veryfast. La cadence reste fixée à 30 images/s, soit 1 600 échantillons stéréo par image. La commande complète reconstruit la bande-son et les exports à partir des pistes sauvegardées, sans requête de génération. Une modification de la durée impose un nouveau contrôle de la durée musicale dans mix.py.

Les analyses de qualité décodent la piste visuelle commune, vérifient son identité dans les versions complètes et mesurent le son. Examiner les planches de raccord et de mouvement dans previews, puis les fichiers de final. L’examen humain des écarts reste nécessaire après toute modification. La galerie s’ouvre localement. Le serveur facultatif `python marketing/presentation/preview.py` autorise aussi les essais de lecture avec requêtes partielles sur 127.0.0.1. L’arrêter après le contrôle. Aucun envoi, déploiement ou renouvellement automatique de campagne.

## Vérifier et transporter la projection

Le dossier de livraison conserve les quatre versions MP4, les chapitres indépendants, le master MOV, les bandes-son, les captures, la galerie et les rapports. Le fichier `manifest.json` donne la taille et la somme SHA-256 de chaque fichier livré, sauf lui-même. Les pièces de travail restent hors du dossier de projection.

Après un arrêt, vérifier la chronologie et les dates du dernier montage avant de reprendre une étape. Utiliser le même environnement que `rebuild.sh`. Le contrôle du flux visuel mémorise chaque tranche de 48 plans dans `qa/decodage`. Relancer la même commande après une interruption. Le contrôle couleur est indépendant. Les commandes ci-dessous supposent la présence du master silencieux définitif et des WAV synchronisés.

```bash
export PATH="$PWD/marketing/.cache/bin:$PWD/marketing/.cache/studio/bin:$PATH"
P=marketing/presentation
python "$P/package.py"
python "$P/quality.py"
python "$P/quality.py" colour
python "$P/quality.py" audio
python "$P/report.py"
python "$P/verify.py"
```

Le contrôle de cohérence compare les repères des cinq fichiers longs, les horodatages des images des 24 chapitres, les liens des guides et les preuves de la matrice. La dernière commande vérifie l’archive de projection avant de la rendre disponible sous `marketing/output/presentation-client/HollyBike-Projection.zip`. Pour présenter le film sur un autre ordinateur, extraire intégralement l’archive et ouvrir `HollyBike/index.html`. La copie de projection laisse les fichiers audio de production, le master MOV et le rapport de mesure sur le poste de montage.

Les fonctions dont le résultat n’est pas observable restent signalées dans `Limites.md`. Une nouvelle capture exige une relecture des preuves dans `report.py`. Le décompte vérifie le montage documenté par la grille de contrôle, il ne certifie pas les services d’un appareil en circulation.
