# Développer HollyBike en local

[Présentation](../README.md) · [API](#api) · [Interface web](#interface-web) · [Android](#android) · [Tests](#tests-et-analyse) · [Publication](#publication)

Les commandes partent de la racine du dépôt sauf indication contraire. Pour travailler sur le web et l’API, les outils Android et Terraform sont facultatifs.

## Prérequis

| Usage | Outils de référence |
| --- | --- |
| Dépôt et web | Bun 1.5.0, Node.js 26.15.1 et Moon 2.6.10 via les [dépendances du projet](../package.json) |
| API | JDK 21, wrapper Gradle du dépôt et Docker Compose pour PostgreSQL 16 |
| Android | Flutter stable 3.50.4, Dart 3.14.4, Android SDK 37 et NDK 30.0.16248370 |
| Images et compilation native | Docker Buildx et GraalVM pour la cible native de l’API |
| Infrastructure | Terraform 1.17.3 |

Les [versions de Node et Bun](../.moon/toolchains.yml) et les [quatre projets](../.moon/workspace.yml) sont déclarés dans `.moon/`. Chaque projet décrit ses tâches dans son fichier `moon.yml`.

```sh
bun install --frozen-lockfile
bunx @moonrepo/cli projects
bunx @moonrepo/cli tasks
```

## API

1. Démarrez PostgreSQL avec `docker compose up -d database`. Cette commande ne démarre que le service de base de données du [fichier Compose](../docker-compose.yml).
2. Copiez [app.exemple.json](../packages/backend/app.exemple.json) dans `packages/backend/app.json`. Remplacez `security.secret` par un secret propre à votre installation. Le fichier local est ignoré par Git.
3. Vérifiez `db.url` avant le démarrage. L’API applique les [migrations Liquibase](../packages/backend/src/main/resources/liquibase-changelog.sql) automatiquement. Si la base contient déjà des données à préserver, utilisez une base de développement séparée. L’exemple stocke les fichiers sur disque.
4. Avec le JDK 21, lancez le serveur depuis `packages/backend`.

```sh
./gradlew run -Pis_on_premise=true -PlocalPort=18080
```

Sous Windows, utilisez `.\gradlew.bat` avec les mêmes arguments. Dans IntelliJ, liez `packages/backend` comme projet Gradle, sélectionnez le JDK 21 pour Gradle puis la configuration **Run backend** si elle est disponible.

Vérifiez que [la route de configuration](http://127.0.0.1:18080/api/conf-done) renvoie `{"conf_done":true}`. Laissez le processus actif et ouvrez un second terminal pour le web.

### Calcul vélo avec BRouter

Configurez `HOLLYBIKE_BROUTER_URL` avant le démarrage de l’API avec l’adresse complète de votre [serveur BRouter](https://github.com/abrensch/brouter/tree/master/brouter-server). Par exemple, utilisez `http://brouter:17777/brouter` sur un réseau privé dédié. Utilisez HTTPS pour un serveur distant. Chargez les segments de la zone à couvrir et les profils `fastbike`, `fastbike-verylowtraffic`, `trekking`, `gravel` et `mtb`.

Le calcul transmet au moteur le départ, l’arrivée, les zones à éviter et les options de parcours. Limitez la conservation des journaux contenant les URL. L’instance publique [limite les sessions simultanées](https://web.brouter.de/brouter/online.html) et [journalise les coordonnées](https://brouter.de/privacypolicy.html).

Pour vérifier l’installation, calculez un tronçon vélo sur une voie cyclable connue dans l’éditeur. Contrôlez le profil, le tracé et les surfaces reçues. Sur `POST /api/roadbooks/leg`, une configuration absente produit une réponse 503, un moteur indisponible une réponse 502 et un tronçon impossible une réponse 422. L’import GPX reste disponible. Aucun calcul automobile ne prend le relais.

### Routes à emporter pour le guidage hors connexion

Configurez `HOLLYBIKE_OVERPASS_URL` avant le démarrage de l’API. Indiquez l’adresse complète de l’interpréteur Overpass du réseau routier OpenStreetMap choisi par l’exploitant, par exemple `http://overpass:80/api/interpreter` sur un réseau privé dédié. Utilisez HTTPS pour un serveur distant. Choisissez une instance dimensionnée et autorisée pour ces téléchargements. Le service n’est pas installé par cette mise à jour. L’adresse n’accepte ni identifiants, ni paramètres, ni fragment et les redirections sont désactivées.

La route authentifiée `POST /api/offline/network` accepte quatre bornes numériques `south`, `west`, `north`, `east`. L’application demande les cellules de 0,05° qui couvrent la bande choisie. Le serveur limite chaque axe à deux pas de grille, puis construit lui-même la requête des voies, des nœuds et des restrictions de circulation. Il ne transmet ni compte, ni tracé GPS, ni identifiant de sortie à Overpass. La suite des cellules peut toutefois révéler le secteur préparé. Limitez la conservation des journaux de requêtes.

L’API autorise deux consultations simultanées par instance, limite la réponse à 8 000 000 octets et vérifie la date de la base et la liste des éléments reçus. Une requête invalide renvoie 400 ou 413. Une saturation renvoie 429, une source absente ou mal configurée 503 et un échec en amont 502. La réponse est privée et non mise en cache par HTTP.

Pour vérifier l’installation, téléchargez une courte sortie, ouvrez **Couverture hors connexion**, choisissez **500 m**, puis **Télécharger la zone** et **Tester la couverture**. Vérifiez la date, coupez les données mobiles et le Wi-Fi et essayez **Comparer les retours** à l’arrêt. Testez également une interruption d’actualisation. La précédente zone validée doit rester ouverte.

### Reprise des journaux GPS

La migration Liquibase `continuous-recordings` ajoute la table temporaire de transfert `recording_parts` et étend la capacité des journaux privés. Les données persistent entre redémarrages de l’API. Vérifiez que le proxy autorise les morceaux de 384 Kio encodés en base64 avec leur enveloppe JSON. Le plafond de 6 Mio concerne le journal reconstitué. Des fragments âgés de plus de sept jours peuvent être purgés au cours des opérations de transfert. Le téléphone conserve le journal jusqu’à confirmation et renvoie les parties qui manquent.

## Interface web

Dans `packages/frontend`, copiez [environnement/.env.example](../packages/frontend/environnement/.env.example) vers `environnement/.env.development.local`. La variable `VITE_BACKEND_BASE_URL` doit pointer vers `http://127.0.0.1:18080/api`.

```sh
bun install --frozen-lockfile
bun run dev
```

Ouvrez [localhost:5173](http://localhost:5173) ou l’adresse affichée par Vite. La configuration IntelliJ **frontend** lance aussi le serveur de développement.

## Android

Placez le fichier Firebase de votre environnement dans `packages/app/android/app/google-services.json`. Il reste hors du dépôt. Démarrez un émulateur Android puis, depuis `packages/app`, exécutez les commandes suivantes.

```sh
flutter pub get
flutter run
```

Dans l’émulateur, saisissez `http://10.0.2.2:18080` comme adresse du serveur. L’adresse `10.0.2.2` correspond à la machine hôte de l’émulateur Android.

Si votre poste utilise déjà des définitions locales dans `lib/config.json`, vous pouvez lancer `flutter run --dart-define-from-file=lib/config.json`. Dans IntelliJ, sélectionnez le même SDK Flutter que dans le terminal et la configuration **app**.

Les fichiers Dart générés (`*.g.dart`, `*.freezed.dart`, `*.gr.dart`) sont versionnés. Après une modification de leurs sources, régénérez-les depuis `packages/app` avec `dart run build_runner build --delete-conflicting-outputs`.

## Tests et analyse

Depuis la racine, exécutez les vérifications de la partie modifiée.

| Projet | Commandes |
| --- | --- |
| Android | `bunx @moonrepo/cli run app:test` · `bunx @moonrepo/cli run app:lint` |
| Web | `bunx @moonrepo/cli run frontend:lint` · `bunx @moonrepo/cli run frontend:test` · `bunx @moonrepo/cli run frontend:build` |
| API | `bunx @moonrepo/cli run backend:test` · `bunx @moonrepo/cli run backend:build` |
| Infrastructure | `bunx @moonrepo/cli run infrastructure:lint` · `bunx @moonrepo/cli run infrastructure:validate` · `bunx @moonrepo/cli run infrastructure:plan` |
| Studio | `bun run marketing:test` · [Guide des captures Android](../marketing/docs/capture-guide.md) |

Pour cibler un test de l’API, utilisez par exemple `./gradlew test --tests "hollybike.api.EventTest" --no-daemon` dans `packages/backend`.

Husky exécute `lint-staged` avant le commit. Pour relancer les mêmes vérifications, utilisez `bun run lint-staged`. Commitlint vérifie les messages selon la convention Conventional Commits.

## Publication

La [Release Pipeline](../.github/workflows/release.yml) sur `main` publie l’API, le web, la version GitHub et la piste de test interne Google Play depuis le même commit avec le même numéro de version, y compris pour un changement limité à Android. Le paramètre `expected_sha` permet de vérifier que la branche pointe toujours sur le commit testé.

La publication sur Google Play exige une version GitHub publiée et étiquetée sur ce commit. Si l’envoi échoue, relancez les tâches en échec de cette même exécution.

<details>
<summary><strong>Compilation, images et déploiement</strong></summary>

Les tâches de publication nécessitent les identifiants et variables de l’environnement cible. Les tâches d’envoi d’images et de déploiement modifient cet environnement.

| Tâche Moon | Effet et variables |
| --- | --- |
| [frontend:package](../packages/frontend/moon.yml) | Construit et envoie l’image du web avec `REGISTRY`, `IMAGE_NAME` et `VERSION`. |
| [backend:package](../packages/backend/moon.yml) | Compile l’exécutable natif. `IMAGE_NAME` vaut `hollybike_server` par défaut. |
| [backend:publish](../packages/backend/moon.yml) | Envoie l’image de l’API avec `REGISTRY`, `IMAGE_NAME`, `VERSION` et `EXECUTABLE`. |
| [app:package-aab et app:package-apk](../packages/app/moon.yml) | Produisent les fichiers Android avec la variable `VERSION` et la configuration de signature. |
| [Infrastructure](../packages/infrastructure/moon.yml) | La tâche `deploy` applique les changements Terraform. Réservez-la aux déploiements autorisés. |

Les tâches suivent la syntaxe `bunx @moonrepo/cli run projet:tâche`. Les [workflows GitHub Actions](../.github/workflows/) utilisent aussi le mode CI de Moon pour les projets concernés par une pull request. [Dependabot](../.github/dependabot.yml) suit les dépendances Gradle, Bun, Pub et Terraform.

</details>

<details>
<summary><strong>Demande de publication depuis GitHub</strong></summary>

Une [demande de version](../.github/workflows/release-request.yml) autorisée peut déclencher le déploiement complet. Sur `main`, le commit doit modifier uniquement `.github/release-request`, contenir la version demandée dans ce fichier et porter le message `chore(release): request <version>`.

Pour vérifier le déclenchement sans déployer, utilisez `check` à la place de la version dans le fichier et dans le message. Le workflow valide la demande et utilise un jeton GitHub Actions temporaire.

</details>
