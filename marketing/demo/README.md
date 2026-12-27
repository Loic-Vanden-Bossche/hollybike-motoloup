# HollyBike · Des rives du Bourget aux lacets du Galibier

Ouvrir `index.html` dans le dossier généré ou dans l’archive décompressée. La galerie et le calendrier fonctionnent hors ligne. Les activités, les achats et les membres représentés sont fictifs. L’édition du 27 décembre 2026 contient 36 profils fictifs autour du compte de présentation, 53 sorties, 32 roadbooks et 561 enregistrements de trajet.

## Démo guidée

| Où aller | Ce que l’on peut montrer |
| --- | --- |
| Agenda → Deux jours sur la Corniche d’Or | La sortie du 26 au 27 décembre. Montrer les deux étapes, l’hébergement, les 14 participants, les allures, les binômes, les signaux et l’autonomie partagée. Après la fin de la sortie, le suivi en cours laisse place à l’historique. |
| Le café des nouveaux | Préparer le départ, ouvrir le parcours, consulter la météo aux heures de passage et chercher une station avec la moto active. |
| Le relais des vignes | Gérer les deux limites et la file de quatre demandes en tant qu’organisateur. Pour montrer le point de vue du membre, ouvrir « Une table sur le canal », complète, sans inscription du présentateur. |
| Le lac à deux | Retrouver les passagers, les pilotes et les selles libres dans Groupe. |
| Sondages | Voter dans « Le grand pique-nique du club », retrouver une réponse dans « Un dimanche entre deux lacs », puis la sortie issue du vote « Rives du lac du Bourget ». |
| Les trois vallées en itinérance | Suivre les sept étapes du 2 au 4 juillet, ouvrir les réservations et la répartition des chambres. |
| Archives → La route du Galibier → Souvenirs | Choisir le **17 juillet passé**. L’autre édition est à venir. Lancer le film à six participants, retrouver les arrêts à La Grave et au col, les photos, le bilan et le partage des dépenses. |
| Profil → Mon espace moto | Parcourir les 53 trajets du présentateur, leurs dénivelés et le bilan. Passer du carnet et des badges aux deux motos disponibles et à l’ancienne Honda archivée. Ouvrir une facture, le kilométrage et les rappels. |
| Bibliothèque et club | Explorer les lieux, les avis et les roadbooks. Montrer l’identité jour et nuit, les notifications, le brouillon, une sortie annulée, une invitation expirée et le signalement d’un doublon photo. |

Pour des captures publiques, masquer l’adresse du compte de présentation et ses notifications personnelles. Une action dans le club modifie ses données, notamment un vote, une inscription ou un changement d’étape. Les tracés de relecture sont des simulations. Les coordonnées en direct, les trajets privés sur le téléphone, les prix, le trafic, la météo et le radar dépendent des fonctionnalités et services habituels. La campagne ne crée aucune alerte routière réelle.

## Rejouer la campagne

Depuis la racine du dépôt avec Python 3.11+, les fuseaux IANA, Node et les dépendances du studio installées avec Bun.

```sh
bun install --frozen-lockfile --ignore-scripts
python3 -m unittest discover -s marketing/demo
python3 marketing/demo/build.py
```

La commande génère dans `marketing/output/club/<date UTC>-cartes/` une édition à la date courante. Les sorties suivent l’heure de Paris. Les cols restent au calendrier d’été. Pour reconstituer la campagne de référence et en faire une archive, sur un poste où ce dossier n’existe pas encore, utiliser les commandes suivantes.

```sh
python3 marketing/demo/build.py --at 2026-12-27T02:21:40Z
python3 marketing/demo/archive.py marketing/output/club/20261227-022140-cartes
```

- `index.html` affiche les cartes du club dans les fiches des sorties. Les liens **Jour** et **Nuit** ouvrent les mêmes PNG de 1 000 × 600 pixels que dans la bibliothèque de l’application. Les [cartes de référence](data/README.md) sont disponibles dès l’import, hors ligne.
- `photos.html` permet d’ouvrir les photos en grand, de vérifier leur provenance et de consulter les licences. Les crédits et les chemins de chaque photo sont regroupés dans `credits.json`.
- `agenda.json` contient les dates, les distances, les effectifs et les inscriptions du présentateur.
- `campaign.json` contient les données portables, les empreintes des fichiers et des références symboliques. Le compte existant est représenté par `u0`. L’archive exclut le plan de la base et la copie destinée au stockage.
- `media/` rassemble les photographies de la campagne, les justificatifs, les aperçus et les fichiers GeoJSON. Conserver les [crédits des visuels](visuels.md) et les [sources des tracés](data/README.md) pour toute réutilisation.
- Les sources pérennes restent dans le dépôt. Les rendus et archives de chaque campagne restent locaux dans `marketing/output/`.

## Installer sur une instance de démonstration vierge

La génération seule n’ouvre aucune connexion. Une installation requiert une base HollyBike migrée, un unique administrateur actif du club HollyBike, aucune autre donnée de club et une identité encore vierge. Vérifier la cible et l’accès au stockage avant l’import. Utiliser uniquement le fichier créé par ce générateur. L’outil ne vide aucune table et refuse de superposer deux campagnes.

1. Préparer `psql` sur la cible avec la configuration de connexion habituelle et Python avec `bcrypt`. Lancer `python3 marketing/demo/install.py <dossier>`. Cette étape lit la base et crée localement `plan.json` et `storage/`. Les clés des aperçus dépendent des séquences de la cible.
2. Transférer le **contenu** de `storage/` dans le préfixe de stockage de cette instance sans écraser d’objet. Conserver les chemins relatifs et les types JPEG, PNG et GeoJSON. Vérifier chaque fichier avec les empreintes du manifeste et la correspondance `files` de `plan.json`.
3. Lancer `python3 marketing/demo/install.py <dossier> --commit` le jour de la campagne. L’import contrôle à nouveau le plan, le club et les séquences dans une transaction. Utiliser une nouvelle édition datée du jour si la sortie en cours est terminée. En cas d’interruption, revérifier les séquences et les objets déjà transférés avant toute reprise.
4. Actualiser l’agenda et le carnet. Vérifier le groupe, le film, les dépenses et le garage avec le compte existant. Les membres fictifs ont des adresses réservées en `.invalid` et aucun mot de passe distribué. Les notifications initiales alimentent uniquement la boîte de réception. Les rappels ultérieurs sont gérés normalement par HollyBike.
