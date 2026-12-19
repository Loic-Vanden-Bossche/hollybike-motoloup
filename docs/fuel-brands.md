# Enseignes dans Pause essence

L’API rapproche les [prix de la DGCCRF](https://www.prix-carburants.gouv.fr/rubrique/opendata/) et le [référentiel Chiffrex et OpenStreetMap](https://www.data.gouv.fr/datasets/referentiel-des-noms-et-enseignes-de-stations-service-enrichi-par-openstreetmap) par l’identifiant officiel de chaque station. Le téléchargement du référentiel est national et indépendant des recherches des utilisateurs.

Noms et enseignes des stations : Chiffrex (chiffrex.fr), d’après OpenStreetMap – © les contributeurs d’OpenStreetMap, [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/).

Le serveur recharge le référentiel au démarrage puis toutes les 24 heures. En cas d’échec, il conserve la dernière copie valide en mémoire et réessaie une heure plus tard. Le champ facultatif `brandsImportedAt` indique l’heure d’import en millisecondes Unix. La date de relevé des prix reste indépendante.

## Affichage

L’application conserve le nom de l’enseigne et utilise le logo du réseau, par exemple Esso pour Esso Express. Si le réseau est inconnu, la liste affiche le nom avec un pictogramme de pompe et la carte affiche le prix seul. Sans champ `brand`, la ville et l’adresse restent visibles.

Pour ajouter une enseigne, déposer son visuel dans `packages/app/assets/ride_map/fuel_brands/`, déclarer ses variantes dans `fuel_brands.js` et compléter `packages/app/test/fuel_plan.test.cjs`. Vérifier les deux thèmes et la lisibilité à 23 pixels. L’application charge uniquement des fichiers locaux.

## Origine des logos

Les logos appartiennent à leurs titulaires respectifs. Les liens ci-dessous identifient les fichiers utilisés pour la compilation.

| Fichier | Provenance |
| --- | --- |
| `as24.png` | [Source](https://www.as24.com/sites/default/files/header-logo2.png) |
| `auchan.png` | [Source](https://www.auchan.fr/favicon.ico) |
| `avia.png` | [Source](https://www.avia-france.fr/wp-content/uploads/2024/12/cropped-AVIA_International_logo_couleur-192x192.png) |
| `bp.png` | [Source](https://www.google.com/s2/favicons?domain=www.bp.com&sz=128) |
| `carrefour.png` | [Source](https://www.google.com/s2/favicons?domain=www.carrefour.fr&sz=128) |
| `dats24.svg` | [Source](https://a.storyblok.com/f/235908/121x42/5f30577b8b/dats_logo_rounded_svg.svg) |
| `dyneff.svg` | [Source](https://upload.wikimedia.org/wikipedia/commons/9/92/Logo_Dyneff.svg) |
| `elan.svg` | [Source](https://upload.wikimedia.org/wikipedia/commons/0/02/Logo_Elan.svg) |
| `eni.png` | [Source](https://www.google.com/s2/favicons?domain=www.eni.com&sz=128) |
| `esso.svg` | [Source](https://upload.wikimedia.org/wikipedia/commons/2/22/Esso_textlogo.svg) |
| `fulli.jpg` | [Source](https://upload.wikimedia.org/wikipedia/commons/4/47/Logo_fulli.jpg) |
| `g20.jpg` | [Source](https://www.supermarchesg20.com/favicon.jpg) |
| `gulf.png` | [Source](https://upload.wikimedia.org/wikipedia/commons/7/70/Gulf_logo.png) |
| `intermarche.svg` | [Source](https://upload.wikimedia.org/wikipedia/commons/9/96/Intermarch%C3%A9_logo_2009_classic.svg) |
| `leclerc.png` | [Source](https://www.google.com/s2/favicons?domain=www.e.leclerc&sz=128) |
| `match.svg` | [Source](https://upload.wikimedia.org/wikipedia/fr/a/ad/Logo_Supermarch%C3%A9_Match.svg) |
| `netto.png` | [Source](https://www.google.com/s2/favicons?domain=www.netto.fr&sz=128) |
| `shell.png` | [Source](https://www.shell.fr/etc.clientlibs/amidala/clientlibs/theme-base/resources/favicon/apple-touch-icon.png) |
| `spar.png` | [Source](https://www.google.com/s2/favicons?domain=spar-international.com&sz=128) |
| `totalenergies.svg` | [Source](https://upload.wikimedia.org/wikipedia/fr/f/f7/Logo_TotalEnergies.svg) |
| `u.png` | [Source](https://www.google.com/s2/favicons?domain=www.magasins-u.com&sz=128) |
| `vito.png` | [Source](https://vito-corse.corsica/wp-content/uploads/2023/04/cropped-Logo-ViTO-837x837-1-192x192.png) |
