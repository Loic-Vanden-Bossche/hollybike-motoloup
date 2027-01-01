# HollyBike sur Google Play

## Contrôles automatisés

Le workflow Android utilise Flutter 3.50.4, Java 21, le SDK Android 37 et le NDK 30.0.16248370. Il lance l’analyse et les tests Flutter. Pour les versions signées, il vérifie aussi le bundle avant de le transmettre au workflow de diffusion.

Depuis `packages/app`, avec le JDK sur le PATH et [bundletool 1.18.3](https://github.com/google/bundletool/releases/tag/1.18.3) installé, on peut répéter le contrôle local.

```sh
python3 tool/check_play_bundle.py build/app/outputs/bundle/release/app-release.aab /chemin/bundletool.jar
```

Le script vérifie la signature JAR, la structure du bundle, l’identifiant, la cible API 37, le type du service de suivi et les permissions après fusion des manifestes. Pour Android Auto, il vérifie aussi la déclaration du descripteur, le niveau minimal de l’API, les permissions de navigation et le filtre du service exporté. La visibilité dans le lanceur reste à vérifier sur un écran compatible avec la version de test interne. Il contrôle aussi la configuration ZIP et les segments ELF des bibliothèques ARM64 et x86-64 pour les [pages de 16 Ko](https://developer.android.com/guide/practices/page-sizes). Le SHA-256 du certificat signataire doit correspondre à celui du fichier public `upload_cert.der` fourni par Play Console. En cas de rotation autorisée, actualiser `UPLOAD_SHA256` en utilisant la rubrique Clé d’importation. La section Digital Asset Links affiche la clé de distribution.

Les tâches Moon de livraison acceptent les versions stables `1.5.0` ou `v1.5.0`. La formule est `major × 1 000 000 + minor × 1 000 + patch`. Les deux derniers champs sont limités à 999. Avant le premier envoi, comparer le résultat de `dart tool/version_code.dart 1.5.0` au plus grand code déjà utilisé sur toutes les pistes. Chaque nouvel envoi nécessite un code inédit. Ne pas publier un bundle de test local.

## Envoi pour examen

Dans **Release Pipeline**, laisser cochée l’option relative à l’envoi manuel pour examen. La livraison dépose le bundle sur la piste de test interne avec [`changesNotSentForReview`](https://developers.google.com/android-publisher/api-ref/rest/v3/edits/commit) activé. Google Play peut publier directement une [mise à jour de test interne](https://support.google.com/googleplay/android-developer/answer/9859654?hl=fr).

Après le dépôt, consulter le résumé de l’exécution GitHub. Il affiche le code Android et [l’état de cette version sur la piste interne](https://developers.google.com/android-publisher/api-ref/rest/v3/applications.tracks.releases) fourni par Google Play.

- **`RELEASE_LIFECYCLE_STATE_PUBLISHED`** confirme la publication pour les testeurs internes.
- **`RELEASE_LIFECYCLE_STATE_NOT_SENT_FOR_REVIEW`** demande une intervention dans **Vue d’ensemble de la publication** sur [Play Console](https://play.google.com/console/). Vérifier aussi les autres changements en attente avant l’envoi.
- Si le statut reste non confirmé, vérifier la piste avant toute nouvelle tentative. Un échec de lecture après le dépôt ne déclenche aucun nouvel envoi.

Si Google demande explicitement de retirer cette option, le lancement manuel permet de la décocher pour une prochaine livraison. Ne pas basculer automatiquement dans l’autre mode après une erreur. L’envoi pour examen engage aussi les autres changements sélectionnés dans la console.

### Reprendre un dépôt refusé après la publication GitHub

1. Vérifier la version déployée du web et de l’API, le tag GitHub et la dernière tâche en échec. Si seule l’étape Play a échoué, conserver le tag et les images de cette version. [Relancer la même exécution GitHub](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/re-run-workflows-and-jobs) réutilise la révision initiale.
2. Dans Play Console, rechercher le code de version sur la piste de test interne et dans la bibliothèque. Si la bonne version attend déjà un examen, vérifier directement **Vue d’ensemble de la publication**. Si seul le bundle existe, utiliser **Ajouter à partir de la bibliothèque** pour la [version de test interne](https://support.google.com/googleplay/android-developer/answer/9859348?hl=fr).
3. Si le bundle est absent, télécharger l’artefact **Android-AAB** de l’exécution initiale et extraire le fichier `.aab`. Vérifier sa signature et son code de version avant l’import. Utiliser les notes de la même version dans [les textes Google Play](../.github/play/).
4. Contrôler la piste, la version, les éventuels motifs de refus et les [modifications à envoyer pour examen](https://support.google.com/googleplay/android-developer/answer/9859654?hl=fr). La disponibilité auprès des testeurs se vérifie dans Play Console. Une reprise dans la console laisse l’exécution GitHub d’origine en échec et ne lance pas l’étape de promotion des images `latest`.

## Écart entre la production et le dépôt au 16 décembre 2026

La Play Console indique une version de production 1.3.6 (136) et une version de test interne 1.4.0 (140). La page Conformité aux règles ne signale pas de problème pour la version publiée. La rubrique Contenu de l’application n’affiche aucune demande en attente. Ces observations ne préjugent pas de l’examen d’un nouveau bundle.

- Un bandeau demande de déclarer le statut de professionnel. Seul l’éditeur peut confirmer sa situation.
- Le formulaire actuel mentionne quatre types de données et la permission `ACCESS_BACKGROUND_LOCATION`. Le nouveau bundle retire cette permission. Vérifier les autres versions encore distribuées avant d’actualiser les déclarations, y compris les usages de localisation quand l’écran est éteint.
- L’URL de suppression déclarée est `https://hollybike.chbrx.com/account`. Elle mène directement à la connexion. La page publique de confidentialité était accessible sans connexion et portait la date du 17 février 2026. Déployer la nouvelle page, puis vérifier le lien public et la redirection vers la confirmation de suppression avant d’actualiser le formulaire.
- Le code ne crée plus de seconde copie de débogage des parcours. Les anciennes copies éventuellement présentes en production doivent faire l’objet d’un inventaire et d’une décision de conservation par l’exploitant. Aucune suppression rétroactive automatique.

## Vérifications avant soumission

- [ ] Comparer la clé d’importation, le code de version et l’identifiant `com.hollybike.hollybike` à Play Console. Vérifier les [exigences de niveau d’API](https://support.google.com/googleplay/android-developer/answer/11926878?hl=fr) et les alertes du SDK Index.
- [ ] Ouvrir la [politique de confidentialité](https://hollybike.chbrx.com/privacy-policy) hors connexion à un compte. Vérifier l’identité de l’éditeur, les contacts, les destinataires, les durées de conservation et les modalités d’effacement pour chaque déploiement.
- [ ] Tester le parcours « Supprimer mon compte » depuis le profil et depuis un navigateur déconnecté. La [rubrique publique des droits](https://hollybike.chbrx.com/privacy-policy#droits) doit expliquer la procédure et mener à [la confirmation après connexion](https://hollybike.chbrx.com/account/delete). Contrôler l’effacement effectif avec un compte jetable et renseigner le lien public dans Play Console selon les [règles de suppression](https://support.google.com/googleplay/android-developer/answer/13327111?hl=fr).
- [ ] Rapprocher le formulaire Sécurité des données des flux réels du serveur et des SDK, notamment les comptes, photos, positions, trajets, identifiants Firebase et requêtes de tuiles cartographiques auprès d’OpenFreeMap et d’Amazon S3. Vérifier les déclarations de partage et de chiffrement, y compris pour les serveurs auto-hébergés.
- [ ] Déclarer le service de premier plan de type `location`. Préparer une vidéo montrant le consentement, le démarrage volontaire, la notification persistante et l’arrêt. Justifier la précision continue par l’enregistrement du parcours et le partage avec les participants. Vérifier les [règles Android 17 sur la localisation](https://support.google.com/googleplay/android-developer/answer/17033915?hl=en) pour tout nouvel usage ponctuel.
- [ ] Fournir un accès de démonstration fonctionnel aux examinateurs avec une invitation et un événement actif. Vérifier la classification, le public cible, les procédures de signalement et la modération des contenus partagés.
- [ ] Sur une piste interne, tester l’installation et la mise à jour depuis la dernière version publique. Inclure un appareil Android 17 à pages de 16 Ko, le refus des permissions, la position approximative, l’écran verrouillé, l’arrêt du suivi, les notifications après reconnexion, le QR code, la photo, le calendrier, le téléchargement et l’import GPX. Examiner le rapport de pré-lancement.

## Parcours locaux de bout en bout

Depuis la racine, utiliser Java 21, Bun 1.5.0, Docker, OpenSSL, Node avec npx et Chrome. Installer les dépendances du frontend avec `bun install --frozen-lockfile` depuis `packages/frontend`. Le serveur et ses données sont temporaires. PostgreSQL et Mailpit écoutent uniquement sur la boucle locale. Le serveur SMTP de test accepte STARTTLS avec un certificat éphémère. Aucun message ne sort de la boîte locale.

```sh
bun tools/e2e/run.mjs
bun tools/e2e/run.mjs --web
bun tools/e2e/run.mjs --interactive
```

- Le scénario API part de la migration Liquibase et des comptes de test. Il couvre invitation reçue par courriel, inscription, renouvellement de session, profil, planification, participants et rôles, GPX, photos, signalements entre clubs, dépenses, export, annulation, changement de mot de passe par courriel et suppression du compte. Il vérifie le rejet des anciens accès ainsi que les abonnements WebSocket avant et après désinscription et entre clubs.
- L’option `--web` ajoute Chrome avec un profil neuf. Playwright ouvre la politique publique, suit le lien de suppression, teste le démarrage du back-office, crée une invitation et contrôle les listes et les signalements. Le port local est 18088 pour le web seul.
- L’option `--interactive` garde le serveur disponible sur le port 18087 pendant 45 minutes. Pour terminer plus tôt, créer un fichier vide nommé `stop` dans le dossier temporaire affiché. Utiliser uniquement des données fictives.

Pour Android, installer Python 3, renseigner `ANDROID_HOME` et installer les outils en ligne de commande Android, l’émulateur et l’image `system-images;android-37.0;google_apis_ps16k;x86_64`. Le script utilise la virtualisation et le GPU de l’hôte. L’option `--api36` utilise `system-images;android-36;google_apis;x86_64`. Compiler d’abord un APK de débogage depuis `packages/app`. Les services tiers configurés dans cet APK peuvent recevoir les appels habituels des SDK. Ne pas utiliser de compte réel.

```sh
flutter build apk --debug --target-platform android-x64
cd ../..
bun tools/e2e/run.mjs --android
bun tools/e2e/run.mjs --android --api36
```

Le scénario réserve `emulator-5584`, crée un appareil temporaire et vérifie son identité avant toute installation. Il ouvre un événement actif, vérifie le consentement, accorde les permissions via Android, injecte des positions GPS simulées avec l’application en arrière-plan et termine le trajet depuis la notification. Une deuxième connexion WebSocket observe les points, puis la fin du partage. Le test vérifie l’arrêt du service, la distance enregistrée dans PostgreSQL et l’absence de copie de débogage. Pour conserver une vidéo locale, définir `HB_E2E_VIDEO` avec un nouveau chemin absolu se terminant par `.mp4`. Vérifier le résultat avant tout partage.

Ces essais n’exercent pas les clés Play, les pistes de distribution, la signature de Google, les notifications FCM réelles, un appareil physique, le stockage cloud ni les droits de l’exploitant. Les résultats d’un test local sur APK de débogage ne valident pas le binaire distribué par Google.

## Modération et dépendances

Déployer la migration et l’API avant les clients. Chaque association doit désigner des administrateurs chargés d’examiner régulièrement la rubrique Signalements et d’agir sur les abus. Vérifier les [règles de contenu généré par les utilisateurs](https://support.google.com/googleplay/android-developer/answer/9876937?hl=fr) et les besoins de blocage en cas de messagerie individuelle ou d’ouverture publique. Valider le texte des CGU et les procédures des comptes existants avec l’éditeur.

Les actions de calendrier et de téléchargement passent par Android. Le traitement des photos est réalisé dans Flutter, sans les trois anciennes extensions qui empêchaient la migration vers Kotlin intégré à AGP 9.

Dans les souvenirs de sortie, les photos sont visibles par l’association par défaut pour les nouvelles participations. Vérifier qu’un choix existant limité aux inscrits reste inchangé. À chaque ouverture de l’import, le partage du lieu et de la date est précoché. Tester les deux choix avec un JPEG géolocalisé et vérifier que décocher la case retire ces données avant l’envoi sans modifier l’original. Android peut déjà avoir retiré ces données.

`flutter_inappwebview` est épinglé à `6.2.0-beta.3` pour la compatibilité avec AGP 9. Vérifier la prochaine version stable avec un import GPX. La génération AutoRoute dépend de `build` 4. Garder la version résolue de `build_runner` jusqu’à sa compatibilité avec le reste de la chaîne. Vérifier `dart pub outdated`, régénérer les sources et relancer les tests après chaque évolution du SDK.
