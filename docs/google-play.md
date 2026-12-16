# HollyBike sur Google Play

## Contrôles automatisés

Le workflow Android utilise Flutter 3.50.3, Java 21, le SDK Android 37 et le NDK 30.0.16248370. Il lance l’analyse et les tests Flutter. Pour les versions signées, il vérifie aussi le bundle avant de le transmettre au workflow de diffusion.

Depuis `packages/app`, avec le JDK sur le PATH et [bundletool 1.18.3](https://github.com/google/bundletool/releases/tag/1.18.3) installé, on peut répéter le contrôle local.

```sh
python3 tool/check_play_bundle.py build/app/outputs/bundle/release/app-release.aab /chemin/bundletool.jar
```

Le script vérifie la signature JAR, la structure du bundle, l’identifiant, la cible API 37, le type du service de suivi et les permissions après fusion des manifestes. Il contrôle aussi la configuration ZIP et les segments ELF des bibliothèques ARM64 et x86-64 pour les [pages de 16 Ko](https://developer.android.com/guide/practices/page-sizes). Il ne compare pas le certificat à la clé enregistrée dans Play Console.

Les tâches Moon de livraison acceptent les versions stables `1.5.0` ou `v1.5.0`. La formule est `major × 1 000 000 + minor × 1 000 + patch`. Les deux derniers champs sont limités à 999. Avant le premier envoi, comparer le résultat de `dart tool/version_code.dart 1.5.0` au plus grand code déjà utilisé sur toutes les pistes. Chaque nouvel envoi nécessite un code inédit. Ne pas publier un bundle de test local.

## Vérifications avant soumission

- [ ] Comparer la clé d’importation, le code de version et l’identifiant `com.hollybike.hollybike` à Play Console. Vérifier les [exigences de niveau d’API](https://support.google.com/googleplay/android-developer/answer/11926878?hl=fr) et les alertes du SDK Index.
- [ ] Ouvrir la [politique de confidentialité](https://hollybike.chbrx.com/privacy-policy) hors connexion à un compte. Vérifier l’identité de l’éditeur, les contacts, les destinataires, les durées de conservation et les modalités d’effacement pour chaque déploiement.
- [ ] Tester le parcours « Supprimer mon compte » depuis le profil et depuis un navigateur déconnecté. La [rubrique publique des droits](https://hollybike.chbrx.com/privacy-policy#droits) doit expliquer la procédure et mener à [la confirmation après connexion](https://hollybike.chbrx.com/account/delete). Contrôler l’effacement effectif avec un compte jetable et renseigner le lien public dans Play Console selon les [règles de suppression](https://support.google.com/googleplay/android-developer/answer/13327111?hl=fr).
- [ ] Rapprocher le formulaire Sécurité des données des flux réels du serveur et des SDK, notamment les comptes, photos, positions, trajets, identifiants Firebase et données Mapbox. Vérifier les déclarations de partage et de chiffrement, y compris pour les serveurs auto-hébergés.
- [ ] Déclarer le service de premier plan de type `location`. Préparer une vidéo montrant le consentement, le démarrage volontaire, la notification persistante et l’arrêt. Justifier la précision continue par l’enregistrement du parcours et le partage avec les participants. Vérifier les [règles Android 17 sur la localisation](https://support.google.com/googleplay/android-developer/answer/17033915?hl=en) pour tout nouvel usage ponctuel.
- [ ] Fournir un accès de démonstration fonctionnel aux examinateurs avec une invitation et un événement actif. Vérifier la classification, le public cible, les procédures de signalement et la modération des contenus partagés.
- [ ] Sur une piste interne, tester l’installation et la mise à jour depuis la dernière version publique. Inclure un appareil Android 17 à pages de 16 Ko, le refus des permissions, la position approximative, l’écran verrouillé, l’arrêt du suivi, les notifications après reconnexion, le QR code, la photo, le calendrier, le téléchargement et l’import GPX. Examiner le rapport de pré-lancement.

## Dépendances à surveiller

`flutter_inappwebview` est épinglé à `6.2.0-beta.3` pour la compatibilité avec AGP 9. Repasser sur une version stable compatible après un test d’import GPX. Les extensions `add_2_calendar_new`, `flutter_downloader` et `flutter_image_compress_common` imposent encore le mode de compatibilité Kotlin. Réévaluer les deux options Android correspondantes à leur prochaine mise à jour.
