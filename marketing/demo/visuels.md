# Photographies de démonstration

Ouvrir **Photothèque** depuis le guide local. Cliquer sur une photo pour afficher le JPEG à sa définition de diffusion, sur l’auteur pour consulter la source ou sur la licence pour en lire les conditions. La photothèque et le fichier `credits.json` accompagnent l’archive. Les fiches de lieux et de garage disposent de leur propre copie décompressée dans `collection/`.

Les photos illustrent une histoire fictive. Les activités, noms, dates de sortie et positions de prise de vue dans le carnet sont simulés. Les photos de lieux montrent les environs des points de rencontre. Des détails de finition et de millésime des motos peuvent varier. Les personnes photographiées ne sont pas présentées comme des membres réels ou des ambassadeurs de HollyBike. Aucune autorisation individuelle de témoignage publicitaire n’a été recueillie.

## Sélection de référence du 27 décembre 2026

| Collection | Sélection |
| --- | --- |
| Club | Deux vues de motards sur des routes alpines. Le logo officiel et ses déclinaisons jour et nuit restent les signes d’identité du club. |
| Sorties | 53 couvertures différentes, choisies selon la région, les étapes et l’activité. Les rééditions alternent entre plusieurs sujets. |
| Souvenirs | 70 photos, dont un doublon volontaire dans « Les quais au crépuscule » pour présenter le traitement des signalements. Le film du Galibier reprend les trois vues du studio et les photos de motards en grand format. |
| Membres | Les 36 profils fictifs ont des portraits distincts. Les six premiers sont ceux de la campagne de référence, dans l’ordre Lou, Maxime, Léa, Nora, Hugo et Jules. L’avatar personnel est conservé. |
| Garage et lieux | Les 39 motos et les 18 lieux disposent d’une photo. La base accepte au plus 192 Kio par pièce jointe. Les images du carnet conservent leur propre définition. |

## Sources et réemploi

Les photographies ont été sélectionnées manuellement. Aucun générateur d’images ni agrandissement artificiel n’est utilisé. Les JPEG sont issus des fichiers d’origine ou des versions diffusées par la photothèque. Les dates, les crédits et les liens des sources accompagnent les images. Pour chaque nouveau choix, contrôler le fichier, le photographe, la provenance, la date de publication ou de prise de vue et la licence. Écarter les images synthétiques ou de provenance incertaine.

- [Alpes, littoral et lieux du club](photos/alps.json) et [motos](photos/bikes.json) regroupent les fiches de Wikimedia Commons. Les crédits, les licences et les liens vers les originaux des photographies sous attribution sont aussi intégrés aux JPEG de diffusion dans un bloc XMP. Les opérations techniques comprennent le redimensionnement et la compression JPEG.
- [Motards, routes et pauses](photos/ride.json) et [portraits](photos/people.json) réunissent les clichés de PxHere publiés avant 2022 et indiqués CC0 par leurs fiches. Les liens renvoient à chaque photo. Les portraits sont cadrés au format carré.
- Le [manifeste du studio](../assets/manifest.json) référence les six premiers portraits et les trois photos historiques du massif. Le [catalogue](photos/alps.json) documente aussi leurs versions haute définition. Le [générateur](identity.py) charge ces sources locales. Le fichier [scenes.py](scenes.py) associe chaque sortie à ses photos.
- Les tracés et les miniatures cartographiques sont distincts des photos. Les [sources des tracés](data/README.md) indiquent les crédits OpenStreetMap et les conditions de réemploi. Les courbes de fond des miniatures sont décoratives.

Pour recalculer la galerie seule après génération, lancer `python3 marketing/demo/guide.py marketing/output/club/20261227-022140-photos` depuis la racine du dépôt. Les dossiers de campagne incluent toutes les photos utilisées et ne nécessitent aucune connexion pour leur affichage.
