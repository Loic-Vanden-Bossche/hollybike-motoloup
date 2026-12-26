# Liens Android de HollyBike

Une invitation conserve son URL HTTPS sur `hollybike.chbrx.com/invite`. Les e-mails, QR codes et liens copiés utilisent la même adresse. Android peut ouvrir l’application installée quand il a vérifié le domaine et que l’utilisateur autorise cette ouverture. À défaut, le navigateur affiche la [page d’invitation existante](../packages/frontend/src/page/Invite.tsx), avec l’accès à Google Play. Après installation, rouvrir le lien d’origine.

## Associer le domaine à la version distribuée

Le fichier public [assetlinks.json](../packages/frontend/public/.well-known/assetlinks.json) associe le domaine à `com.hollybike.hollybike` avec l’empreinte SHA-256 du **certificat de signature de l’application** fourni par Google Play. La [clé d’importation](google-play.md) contrôle l’envoi du bundle et peut être différente. Aucun secret ni paramètre de déploiement supplémentaire n’est nécessaire.

En cas de rotation du certificat, relever les empreintes publiques dans la section Digital Asset Links de Play Console et conserver celles des versions distribuées encore prises en charge. Actualiser ensemble le fichier public et [son test](../packages/frontend/androidAppLinks.test.ts). Consulter le [guide Android des associations de sites](https://developer.android.com/training/app-links/configure-assetlinks).

Le [workflow web](../.github/workflows/build-frontend.yml) vérifie que Vite copie le fichier à l’identique dans `dist/.well-known/`. L’image NGINX et l’artefact de publication l’incluent. Après publication du site, contrôler la réponse ci-dessous. Elle doit renvoyer **200** directement en HTTPS, avec le type `application/json` et le contenu du fichier versionné. Vérifier également le cache du proxy si la réponse contient encore du HTML ou une ancienne empreinte.

```sh
curl --silent --show-error --include https://hollybike.chbrx.com/.well-known/assetlinks.json
```

Les chemins autorisés figurent dans le [manifeste Android](../packages/app/android/app/src/main/AndroidManifest.xml). Les liens vers une sortie, un profil, un sondage, les notifications, le garage ou un parcours restent soumis aux droits du compte. Les liens web de réinitialisation de mot de passe, de confidentialité et de suppression de compte restent dans le navigateur.

## Destinations prises en charge

| Chemin sur `https://hollybike.chbrx.com` | Ouverture sur Android |
| --- | --- |
| `/invite` avec les paramètres signés par le serveur | Inscription au club, même sans session. Pour un serveur indépendant, une confirmation affiche son adresse avant la saisie. |
| `/events`, `/events/42` | Liste des sorties ou fiche de la sortie. Le paramètre `tab` accepte `info`, `map`, `group`, `photos`, `weather` et `radar`. Pour cibler une étape, utiliser par exemple `/events/42?tab=map&step=7`. |
| `/users/23`, `/polls`, `/polls/12` | Profil, liste des sondages ou détail d’un sondage. |
| `/notifications`, `/garage`, `/places` | Notifications, garage du compte actif ou carte des lieux du club. |
| `/journeys/view/15`, `/user-journey/28` | Tracé de la bibliothèque ou trajet enregistré. L’application demande le fichier à l’API avec les droits du compte. |
| `/fuel`, `/weather` | Stations ou radar. Ajouter `?event=42` pour ouvrir les stations sur le trajet ou les prévisions de la sortie. |
| `/roadbook?event=42`, `/conditions?event=42`, `/replay?event=42` | Carte de la sortie, vérification du parcours après confirmation ou film souvenir. Sans référence, l’application propose de choisir une sortie. |

Pour les outils, `?journey=15` ouvre le tracé de la bibliothèque, ou les stations sur ce tracé pour `/fuel`. Les identifiants sont donnés à titre d’exemple. Pour partager depuis l’application, utiliser le menu de la sortie ou du bilan d’un trajet de club, ou l’icône de partage du profil ou du sondage. Le lien ne contient ni fichier signé ni position GPS.

## Vérifier sur Android

Installer la version signée depuis une piste de test Google Play. Sur un téléphone de test Android 12 ou ultérieur connecté à Internet, [relancer la vérification du domaine](https://developer.android.com/training/app-links/verify-applinks). La première commande réinitialise les choix de liens de HollyBike sur cet appareil.

```sh
adb shell pm set-app-links --package com.hollybike.hollybike 0 all
adb shell pm verify-app-links --re-verify com.hollybike.hollybike
```

Attendre quelques minutes, puis vérifier que le domaine apparaît avec l’état `verified` et que l’ouverture des liens est autorisée. Ouvrir un lien sans imposer de paquet à Android pour tester le choix réel de l’application.

```sh
adb shell pm get-app-links --user cur com.hollybike.hollybike
adb shell am start -W -a android.intent.action.VIEW -c android.intent.category.BROWSABLE -d https://hollybike.chbrx.com/events
```

- Depuis un e-mail de test, toucher une invitation valide avec l’application fermée, puis déjà ouverte. Vérifier l’association et le formulaire d’inscription. Garder les liens signés hors des journaux et de l’historique du terminal.
- Tester la même invitation sur un appareil sans HollyBike et vérifier que la page web propose Google Play.
- Tester un lien de sortie avec un compte du club, sans session, puis avec un compte sans accès. Vérifier aussi qu’un lien vers la politique de confidentialité reste sur le site.
