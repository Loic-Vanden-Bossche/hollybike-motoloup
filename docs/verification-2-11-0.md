# HollyBike 2.11.0 · Préparation de la livraison

La version commune à Android, au web et à l’API est **2.11.0**. Le code de version Android est **2011000**. La référence de départ est le tag **2.10.0**. Les modifications portent sur l’application Android, les interfaces web, les ressources graphiques et le [guide illustré](../packages/frontend/src/guide/). Le code de l’API, les migrations Liquibase et l’infrastructure restent inchangés.

La [feuille de route](feuille-de-route.md) présente les parcours et les captures de référence. Les notes destinées à Google Play sont disponibles en [français](../.github/play/2.11.0/fr-FR.txt) et en [anglais](../.github/play/2.11.0/en-US.txt).

## État après le lancement du 1er janvier 2027

La [livraison 2.11.0](https://github.com/Loic-Vanden-Bossche/hollybike-motoloup/actions/runs/53126092104) a publié le tag et déployé le web et l’API. Google Play a refusé [l’envoi automatique pour examen](https://github.com/Loic-Vanden-Bossche/hollybike-motoloup/actions/runs/53126092104/job/164518785922) sur la piste interne. L’étape de promotion des images `latest` a été ignorée.

Le 1er janvier à 12 h 44 UTC, la [reprise Android](https://github.com/Loic-Vanden-Bossche/hollybike-motoloup/actions/runs/53140134616/job/164555792368) a abouti. Google Play a confirmé le statut **`RELEASE_LIFECYCLE_STATE_PUBLISHED`** pour **2011000** sur la piste de test interne, en remplacement de **2010000**. La piste publique et les services web et API sont restés inchangés pendant la reprise.

La reprise a utilisé le fichier signé `hollybike-Android-2.11.0.aab` de l’[archive Android-AAB d’origine](https://github.com/Loic-Vanden-Bossche/hollybike-motoloup/actions/runs/53126092104/artifacts/18396429968), sans recompilation. Son empreinte SHA-256 vérifiée est `62bf013019727999d930001a6950c7780fba988c1c2c909a4dc016e98fbc9939`.

## Vérifier le candidat

1. Comparer les sources de `main` sur GitHub à celles du candidat testé, y compris les ressources de carte et les captures du guide. Vérifier que le dossier `packages` diffère de celui de la 2.10.0.
2. Conserver le SHA complet du commit distant pour `expected_sha`. Si `main` change, vérifier les écarts et refaire les contrôles concernés. La préparation se termine avant le lancement de [Release Pipeline](../.github/workflows/release.yml).
3. Lors de la publication, utiliser cette même révision pour les trois livrables. Contrôler la compilation signée et les [vérifications Google Play](google-play.md) avant de diffuser le paquet Android.

## Parcours à vérifier avant diffusion

| Zone | Résultat attendu |
| --- | --- |
| Identité du club | Comparer Virage et une palette personnalisée en clair et en sombre. Le tracé se distingue du fond, les commandes actives sont lisibles et les photos des membres conservent leurs couleurs. Vérifier aussi les illustrations de remplacement et les notifications sur un téléphone. |
| Départ et guidage | À moto puis à vélo, sélectionner des lieux, vérifier l’ordre de passage et lancer le guidage. À l’arrêt, tester une pause hors connexion avec une copie existante. Contrôler le retour au tracé et le verrouillage des commandes en mouvement. |
| Vie du club | Sur un écran étroit avec texte agrandi, ouvrir un sondage, préparer une journée et contrôler les réservations. Annuler la demande de partage GPS et vérifier qu’il reste désactivé. |
| Récit de saison | Autoriser un contenu puis le sélectionner pour le montage. Modifier la sélection pendant la préparation de l’aperçu et vérifier qu’un ancien aperçu ne permet pas l’export. |
| Web | Ouvrir le portail et le guide sur téléphone et ordinateur. Vérifier les couleurs du club, les images de remplacement et les repères du guide avec et sans zoom. |

## Retour arrière

Avant le déploiement, relever les versions et empreintes des images en service. Si le web ou l’API régresse, rétablir les images précédemment vérifiées et contrôler la santé des services. Aucune migration supplémentaire n’est prévue par rapport à la 2.10.0. Pour Android, suspendre la diffusion concernée et préparer un correctif avec un code de version supérieur à celui déjà accepté par Google Play.
