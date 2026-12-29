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

Installez les [versions de Node et Bun indiquées dans `engines`](../package.json) avant de lancer Moon. Les workflows GitHub les installent déjà. Moon utilise les exécutables du `PATH` pour éviter un téléchargement supplémentaire de plugins sur GHCR. Les [quatre projets](../.moon/workspace.yml) conservent leurs tâches et leurs dépendances dans leurs fichiers `moon.yml`.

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

### Atelier de parcours

La [cinquième mise à jour](feuille-de-route.md#48--latelier-de-parcours) réutilise les moteurs de l’éditeur. Pour une boucle, l’API transmet les tronçons à IGN à moto et au service BRouter configuré à vélo. Les coordonnées suivent l’ordre longitude puis latitude. Les dates de départ et de retour sont des millisecondes depuis l’époque Unix, les durées de roulage des tronçons sont en secondes et les pauses en minutes. Conservez ces unités lors d’un import.

| Route | Contrôle d’intégration |
| --- | --- |
| `POST /api/roadbooks/loops` | Envoyer une activité, un départ et une limite de retour à trois heures, avec `pause=30` et `margin=15`. Vérifier `available=135` et contrôler `compatible` avant tout remplacement. Un calcul peut retourner à la fois des propositions et des liaisons impossibles. |
| `POST /api/roadbooks/slots` | Comparer un même parcours à deux horaires. Les passages sont ordonnés par distance et tiennent compte de la position des pauses. Une valeur météo absente doit rester inconnue. |
| `GET` et `POST /api/rider/collections` | Opérations privées `save`, `delete`, `share` et `revoke`. Renvoyer la révision lue lors d’une modification. Après un conflit, recharger avant de proposer un nouvel enregistrement. |
| `POST /api/collections/shared` | Lecture publique des seuls points partagés. Le navigateur lit la clé dans le fragment de `/collection` et la transmet dans le corps de la requête. Vérifier la réponse 410 après révocation. |
| `GET` et `POST /api/events/{eventId}/workshop` | Les membres inscrits voient les étapes autorisées. Les propositions et publications désignent une étape et sa base. Un refus d’accès renvoie 403 et une modification concurrente 409. Ne pas rejouer automatiquement une publication. L’action `simulate` renvoie les horaires sans modifier la sortie. L’action `next` crée un brouillon distinct. |
| `GET /api/events/{eventId}/workshop/{step}/gpx?version=1` et `GET /api/events/{eventId}/workshop/media/{note}` | Vérifier les droits pour chaque lecture, y compris après un changement de compte. Les anciennes copies Android sans numéro explicite correspondent à la version 1. |

Le calcul des créneaux et l’option de vent au retour consultent Open-Meteo avec des points arrondis à deux décimales. Le secteur de la balade peut être déduit de ces points. Aucun nom de membre, tracé complet ou horaire du groupe n’est requis par ce fournisseur. En cas d’indisponibilité, garder les heures calculées et afficher les trous de couverture. Les essais automatiques injectent des réponses météo et des tronçons locaux.

Les deux changements Liquibase `private-route-collections` et `route-workshop` ajoutent les collections, la version et le responsable de relecture d’une étape ainsi que les commentaires, les géométries conservées et les constats. Prévoir la croissance de PostgreSQL et de ses sauvegardes. Une géométrie conservée est limitée à 6 Mio et une pièce de constat à 2 Mio. Éviter la journalisation des corps des requêtes, des clés de partage et des contenus privés. Sur Android, le micro est facultatif. Vérifier l’autorisation refusée, l’arrêt de la capture en arrière-plan et la reprise d’une copie après perte de la réponse du serveur.

### Ma saison sportive

La [sixième mise à jour](feuille-de-route.md#49--ma-saison-sportive) utilise deux ensembles de routes authentifiées. Le serveur déduit le propriétaire du compte connecté et répond avec `Cache-Control: private, no-store`. Conserver cette séparation dans les caches et exclure des journaux HTTP les corps des demandes, les fichiers de mesures, les liens signés et les livres. Les dates JSON sont des millisecondes depuis l’époque Unix, les durées des secondes, les distances des mètres et les coûts des centimes.

| Route | Contrat à respecter |
| --- | --- |
| `GET` et `POST /api/season` | L’état privé contient la révision, le calendrier, les résumés, les montures, les pièces et les relevés. Envoyer la révision avec les modifications. Recharger en cas de réponse 409. Un bilan final identique peut être renvoyé. Une tentative de modification d’un bilan déjà enregistré est refusée. Limite de 3 000 000 octets par demande JSON et 7 200 échantillons par séance guidée. |
| `GET /api/season/record?key=…` et `GET /api/season/compare` | Les préfixes des clés distinguent sortie de groupe (`j:`), balade privée synchronisée (`p:`), séance (`t:`) et activité importée (`f:`). Charger les échantillons à la demande. Pour comparer, fournir `first`, `second` et, si nécessaire, `from` et `to` en mètres sur la première trace. Une donnée absente ne participe pas aux moyennes. |
| `POST /api/season/importPreview` puis `POST /api/season/import` | Envoyer deux fois les mêmes octets FIT bruts, la deuxième fois avec `revision` et éventuellement `replace` dans la requête. Seule une correspondance proposée peut être écartée. Le serveur vérifie de nouveau le fichier et les correspondances. Une empreinte détecte les doublons par propriétaire. Le serveur conserve les mesures décodées, le fichier original reste chez le membre. |
| `GET /api/season/export?key=…` et `GET /api/season/course/{journey}` | Distinguer une activité personnelle, qui peut inclure fréquence cardiaque, puissance et positions, et un parcours accessible au membre, qui transmet uniquement les données d’itinéraire. Le transfert de parcours exige une ligne continue. La réponse binaire est une pièce jointe FIT. |
| `GET` et `POST /api/season/club` | Le serveur vérifie le club, l’inscription et le rôle de l’appelant. Corps JSON de 32 Kio au maximum. Pour le livre, transmettre le titre et les listes ordonnées `events`, `keys` et `challenges` avec l’action `preview`. Retirer les éléments signalés dans `missing`, puis refaire l’aperçu. Envoyer `export` avec la même sélection et la révision reçue. En cas de conflit, demander une nouvelle validation humaine. |

Les changements Liquibase `private-sport-season` et `club-sports-and-books` ajoutent deux tables privées et cinq tables de club. Les capteurs et positions sont isolés dans `rider_sport_tracks`, à part du calendrier `rider_seasons`. Les variantes, choix, défis, découvertes et autorisations restent distincts. Prévoir la croissance de PostgreSQL et des sauvegardes. Une autorisation est propre au membre, à la sortie et à l’élément. Le serveur vérifie le contenu et la génération des accords, puis relit la sélection après construction du livre. Les fichiers sources d’un livre sont limités à 24 Mio au total. Le HTML autonome intègre les images et dessins de traces. Ne pas mettre cette réponse en cache public.

**Interopérabilité.** [Le codec Kotlin](../packages/backend/src/main/kotlin/hollybike/api/services/season/SeasonFit.kt) lit un sous-ensemble du [protocole FIT](https://developer.garmin.com/fit/protocol/). Pour importer un [fichier d’activité](https://developer.garmin.com/fit/file-types/activity/), le serveur vérifie son intégrité et attend une seule séance de cyclisme ou de moto. Il accepte au maximum 4 Mio, 30 000 points et sept jours. Les [parcours FIT](https://developer.garmin.com/fit/file-types/course/) sont destinés à l’export. Les champs propriétaires ne sont pas restitués. Le numéro de série d’export est commun au logiciel. Les horodatages de sortie sont complets et la puissance négative est omise du champ FIT non signé. Les essais Kotlin couvrent notamment les horodatages compressés en entrée et le refus d’un fichier tronqué.

**Essai sur téléphone.** Les capteurs Android utilisent Bluetooth LE pour la vitesse et la cadence cyclistes, la puissance cycliste, la fréquence cardiaque et les données de vélo d’intérieur FTMS. Vérifier la permission de recherche sur Android 11 et les appareils à proximité à partir d’Android 12. Tester d’abord sans capteur, puis déconnecter et reconnecter l’appareil au milieu d’un bloc. Contrôler les lacunes au bilan, le retour après verrouillage et la priorité du guidage à une bifurcation. Répéter en intérieur sans autoriser le GPS. Vérifier le fichier sur le compteur physique visé avant de diffuser des parcours au club.

### Le grand voyage

La [septième mise à jour](feuille-de-route.md#50--le-grand-voyage) conserve le programme par journée et la répartition des frais de la sortie. Les trois changements Liquibase `multi-day-voyages`, `voyage-private-folders` et `expense-payments` ajoutent quatre tables et un indicateur sur les constats de l’atelier. L’API et les deux clients doivent connaître les nouveaux contrats. Prévoir de la place pour les documents et leurs sauvegardes. Une sauvegarde de la base peut contenir des billets nominatifs et des coordonnées. Les exclure des données de démonstration et des journaux, tout comme les liens privés.

#### Programme et réservations

| Route | Utilisation et contrôles |
| --- | --- |
| `GET` et `POST /api/events/{eventId}/trip` | L’API historique conserve la date dans la commande d’édition. Chaque journée reçoit un identifiant numérique stable. Pour les anciennes journées dépourvues d’identifiant, la date d’origine donne la valeur initiale. Un déplacement garde cet identifiant et décale les services et leurs échéances. Pour supprimer une journée comportant des données de voyage, avertir de la perte des documents privés et partagés, puis envoyer `confirmRemoval` à `true` après confirmation explicite. |
| `GET` et `POST /api/events/{eventId}/voyage` | Le serveur vérifie l’inscription et la révision. Les modifications de la sortie sont sérialisées. Une action de participation peut être réconciliée avec les demandes simultanées si le programme et la réponse du membre sont inchangés. Pour les autres conflits, recharger après une réponse 409 et faire confirmer les nouveaux choix. Les commandes JSON sont limitées à 128 000 octets. |
| `POST /api/voyage/split` | Simulation privée authentifiée à partir de 2 à 30 000 points, pour un corps de 3 000 000 octets maximum. Envoyer une seule ligne ordonnée de longitudes, latitudes et altitudes facultatives. En groupe, les actions `split` et `applySplit` demandent au serveur de relire la géométrie accessible. Seule la deuxième conserve le résultat. |
| Actions `clock`, `template` et `reuse` | Les deux premières simulent respectivement le départ et le contenu du modèle. La dernière génère un événement en brouillon à partir d’une édition terminée. Les identifiants des étapes et journées sont remappés. Les contrôles de terrain à reprendre portent le marqueur `copied_for_review`, effacé à la vérification. |

Les horaires utilisent l’époque Unix en millisecondes et un décalage UTC en minutes au départ et à l’arrivée. Les décalages sont saisis pour la date considérée. Revoir les horaires après un changement de date, notamment au passage à l’heure d’été ou d’hiver. Le calcul du découpage pondère la distance par la durée et l’autonomie déclarée. À vélo, il ajoute une estimation du temps lié à la charge et aux mètres de montée. Aucun service de billetterie, de disponibilité ou de réservation externe n’est interrogé.

Les limites par séjour sont de 400 prestations, 5 000 lots de matériel dont 500 lots privés par membre, 2 000 haltes et 500 hébergements. Les options non acceptées cessent d’occuper une place à leur échéance. Contrôler qu’un désistement partiel libère uniquement les lots et places des journées concernées. L’identité d’une inscription tient compte de sa date pour éviter qu’un retour au groupe restaure d’anciennes affectations.

#### Dossier, proches et règlements

| Route | Utilisation et contrôles |
| --- | --- |
| `GET` et `POST /api/events/{eventId}/voyage/documents` | Le manifeste présente les pièces privées du membre et celles du groupe. Les actions `put`, `fetch` et `remove` contrôlent propriétaire, inscription, visibilité et version. Une mise à jour vérifie `updated` et conserve la visibilité initiale. La réponse à `fetch` transporte une seule pièce en base64. Les autres réponses ne contiennent aucun fichier. |
| `GET` et `POST /api/events/{eventId}/voyage/family` | Le propriétaire crée, actualise, confirme ou révoque un partage. Le jeton est fourni une seule fois à la création. La base conserve son empreinte. Seules les coordonnées explicitement indiquées sont partagées. Une confirmation d’arrivée supprime la position. |
| `POST /api/voyage/family` | Le navigateur lit le jeton dans le fragment de `/proche` et le transmet dans le corps. Cette consultation sans compte renvoie le titre, les horaires, le décalage et éventuellement le point choisi. Le destinataire ne reçoit aucun identifiant interne. Une page ouverte revérifie le lien toutes les 30 secondes et au retour au premier plan. L’expiration, la révocation ou la perte d’accès interdisent la consultation. |
| `GET /api/events/{eventId}/expenses/balance` | La liste `benefits` fournit les identifiants des bénéficiaires confirmés à l’organisateur. Le choix reste corrigeable avant enregistrement du `split`. Le montant et les parts sont des centimes entiers. `net` et `transfers` ne tiennent compte que des réceptions confirmées. `suggestions` tient aussi compte des envois en attente. |
| `POST /api/events/{eventId}/expenses/payments` | Envoyer `send` avec date, destinataire, montant et clé de requête unique. Réutiliser la même clé pour une nouvelle tentative du même envoi. Seul l’émetteur peut annuler une déclaration en attente avec `cancel`. Seul le destinataire peut la confirmer avec `receive`. La réponse actualise le bilan. Les règlements confirmés restent distincts des nouvelles factures. |

**Copies Android.** Le stockage documentaire utilise le répertoire privé de la session sous `offline-v1`, exclu de la sauvegarde et du transfert Android. Une pièce est limitée à 3 Mio, une note à 12 000 octets, un compte à 100 pièces et 50 Mio par voyage. Le PDF est rendu page par page dans un service Android isolé. Le nouveau fichier est écrit avant le remplacement du manifeste. Le contrôle des droits à l’ouverture, au retour au premier plan et périodiquement pendant la consultation retire les documents devenus inaccessibles dès que le réseau le permet. Les cartes suivent le mécanisme de téléchargement des journées déjà existant.

**Recette.** Les tests ciblés couvrent `VoyageTest`, `TravelTest`, `TripTest`, `WorkshopTest`, `ExpenseApiTest` et `ExpenseSharingTest`. Côté Android, lancer `flutter test test/grand_trip_test.dart test/travel_tools_test.dart test/trip_test.dart test/expense_sharing_test.dart`. Côté web, lancer `bun test ./voyage.test.ts ./guide.test.ts`. Sur appareil, essayer un PDF multipage, une interruption de téléchargement et un passage en mode avion, puis changer de compte et révoquer une pièce partagée depuis un autre compte organisateur. Revenir en ligne et vérifier la disparition de la copie.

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
