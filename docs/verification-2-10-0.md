# HollyBike 2.10.0 · Préparation de la livraison

## Périmètre

La version commune à l’API, au web et à Android est **2.10.0**. Le code de version Android est **2010000**. La référence de départ est le tag **2.9.1**. Le détail des sept mises à jour figure dans la [feuille de route](feuille-de-route.md) et la [revue des 84 fonctions](audit-parcours-44-50.md). La version inclut également les finitions animées du club et le réglage Chrome de Moto-Loup.

La préparation synchronise les sources sur `main`. Pour la livraison, le workflow [Release Pipeline](../.github/workflows/release.yml) reçoit `version` et le SHA complet de la révision GitHub vérifiée dans `expected_sha`. Si la branche a avancé, contrôler le nouveau candidat avant tout lancement. Le workflow publie Android sur la piste **interne** avec les notes [françaises](../.github/play/2.10.0/fr-FR.txt) et [anglaises](../.github/play/2.10.0/en-US.txt).

## Services cartographiques

Au contrôle du 29 décembre 2026, les deux adresses ci-dessous étaient absentes de la configuration de l’API en service. Les services externes ne sont pas installés par la livraison. Le choix de l’hébergement doit tenir compte des zones couvertes et des coordonnées transmises.

| Variable attendue par l’API | Impact en son absence | Vérification avant ouverture de la fonction |
|---|---|---|
| `HOLLYBIKE_BROUTER_URL` | Le calcul cyclable en ligne répond 503. Le suivi d’un GPX reste disponible. | Calculer une liaison sur une voie verte connue et vérifier les profils route, balade, gravel et VTT. |
| `HOLLYBIKE_OVERPASS_URL` | Le chargement de nouvelles données routières pour le recalcul hors connexion répond 503. | Télécharger une petite zone de secours, vérifier la couverture, puis simuler un écart sans réseau. |

Voir [la configuration des moteurs et les contrôles d’erreur](developpement.md). Une adresse publique choisie sans accord risquerait de transmettre des données de parcours à un tiers.

## Migration et retour arrière

Les treize nouveaux changements du [journal Liquibase](../packages/backend/src/main/resources/liquibase-changelog.sql) ont été rejoués par SQL sur des bases fictives PostgreSQL 16 et 17 à partir du schéma de la 2.9.1. La vérification inclut une sortie antérieure, un incident et plusieurs cas de correspondance avec Moto-Loup. Le passage par Liquibase dans le workflow reste à contrôler.

1. Avant livraison, vérifier la disponibilité d’une sauvegarde restaurable et relever les versions et empreintes des images en service. Vérifier également l’identité visuelle du club concerné. Contrôler le plan Terraform et l’absence de livraison concurrente.
2. Le changement `moto-loup-chrome` recherche un seul club nommé Moto-Loup ou Motoloup. Il conserve les images et les textes, incrémente la révision et modifie les couleurs. L’effet et son intensité sont isolés dans deux colonnes facultatives pour que la 2.9.1 puisse toujours lire le JSON de l’association. Une correspondance ambiguë ou un choix d’effet déjà inscrit dans le JSON empêche l’application du préréglage.
3. Après livraison, contrôler les images réellement servies, la disponibilité de l’API, la connexion au club, une sortie moto existante, un GPX vélo, les réservations et le rendu des deux thèmes. Sur Android, vérifier les permissions du microphone et des capteurs Bluetooth, y compris le refus, et revoir les informations de confidentialité et les déclarations Play avant diffusion publique.
4. En cas d’incident, suspendre la diffusion et examiner les écritures intervenues pendant la transition avant de rétablir les images précédentes. Conserver les nouvelles données. Un retour d’image seul ne restaure ni les anciennes couleurs ni les écrans liés aux nouveaux voyages. Pour rétablir les couleurs, comparer le relevé initial et la révision courante afin de préserver les modifications des administrateurs. Vérifier les accès, l’historique, les comptes et la reprise GPS après le retour.
