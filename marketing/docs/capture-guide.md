# Reproduire les prises Android

## Poste de référence

Windows 11 x64 avec WHPX, Core i9-14900KF, Radeon RX 7900 XTX et un émulateur accéléré. Flutter stable 3.50.3, Dart 3.14.3, JDK 21, SDK Android avec plateforme 37 pour compiler, ADB 1.0.41 et image Google APIs API 36 x86_64 pour les prises. La CI Android fixe Flutter 3.50.4. Bun 1.3.0, Node 24.12, Git, FFmpeg et FFprobe 9.0.2 avec libx264, tar Windows avec ZIP. Conserver plusieurs Go libres pour l’image système, Gradle et les fichiers de travail. Le rendu contrôle un minimum de 2 Go.

Le CLI utilise `FLUTTER_ROOT` et `ANDROID_HOME` ou `ANDROID_SDK_ROOT`, puis `packages/app/android/local.properties` si présent. Sur Windows, il recherche également un JDK 21 sous `%USERPROFILE%\.jdks`. Les ajustements du PATH sont limités au processus. Une installation Flutter 3.41 avec Dart 3.11 ne suffit pas. Pour les commandes Flutter directes, sélectionner le bon SDK dans le terminal.

Le verrou racine est généré avec Bun 1.5.0 comme dans le workflow Android. Conserver cette version pour les mises à jour de dépendances afin de préserver les variantes Linux glibc et musl. L’installation figée a aussi été testée avec Bun 1.3.0.

Depuis la racine, sur un nouveau poste, installer les outils en ligne de commande et accepter les licences Android applicables. Exemple PowerShell si les outils du SDK sont déjà dans le PATH et que l’AVD n’existe pas encore.

```powershell
bun install --frozen-lockfile
Push-Location packages/app
flutter pub get --enforce-lockfile
Pop-Location
sdkmanager "platform-tools" "emulator" "platforms;android-37" "system-images;android-36;google_apis;x86_64"
'no' | avdmanager create avd -n HollyBike_Studio -k "system-images;android-36;google_apis;x86_64" -d pixel_7
bun run marketing:doctor
bun run marketing:sync-brand
bun run marketing:build
```

Le téléchargement des dépendances et la compilation peuvent nécessiter le réseau. Les prises chargent aussi les fonds OpenFreeMap et le relief Mapzen. Le trajet, les prévisions et les photographies sont locaux. Aucun identifiant de production n’est requis.

## Isolation

Réserver **HollyBike_Studio** au studio, sans compte personnel. Le CLI démarre cet AVD sur le port 5564 si nécessaire, avec le fuseau Europe/Paris et sans restauration d’instantané. Il vérifie son nom et son API avant l’installation. L’APK de débogage a le même identifiant Android que l’app. Il remplace donc une éventuelle installation sur cet AVD. Le script modifie la résolution et les réglages de cet appareil uniquement. Laisser libres les ports 5564, 5565, 18431 et 18432. Le processus démarre sans fenêtre et s’arrête après la prise si le CLI l’a lancé.

- `packages/app/tool/studio/main.dart` refuse l’exécution hors debug. Le routeur dédié, les dépôts de lecture, les BLoC et le flux de position remplacent les accès au compte. Aucun import du studio dans `lib`, aucun flavor ajouté.
- Les fichiers de `tool/studio/data` sont copiés avec ADB dans le répertoire privé de l’APK debug. Ils ne sont pas déclarés comme ressources de l’APK de production. Le serveur local au port 8431, redirigé sur 18431, distribue les JPEG, les six enregistrements GeoJSON, les actions et les états de la vue.
- La relecture représente le 18 juillet 2026 à 9 h 30. L’agenda commence le 17 juillet de la saison à venir et les autres sorties suivent à une semaine d’intervalle. La météo de démonstration de la nouvelle édition respecte les pauses et la progression. Le GPS simulé avance de 500 ms toutes les 180 ms à partir du km 48,292. La vitesse diminue selon la courbure. Le pilote de référence reste arrêté dans la vue de groupe. Le BLoC diffuse cinq positions à des vitesses distinctes toutes les 200 ms, à deux fois la cadence réelle. Les mêmes photos sont utilisées pour la liste du groupe, les marqueurs en direct et la relecture. Aucune permission de localisation personnelle n’est nécessaire.
- La WebView de cette application de débogage est redirigée localement sur 18432. Le pilote vérifie son origine et le nom de la page, attend les tuiles, vérifie le passage à l’immersion et utilise les contrôles du produit. Le curseur de relecture reçoit la valeur choisie et son événement de saisie. Le pilote ne remplace ni les composants ni le fond de carte. Il coupe les redirections et arrête l’APK en fin de session.
- Aucun téléchargement massif de tuiles. Une erreur de chargement peut interrompre les prises. Pour un remontage avec les prises conservées, les commandes de rendu n’ont pas besoin du réseau cartographique.

## Exécution et diagnostic

Les sorties de `marketing:capture` sont les PNG. `marketing:record` remplace les clips. `marketing:build` prend les deux pendant une même session quand les sources manquent ou divergent. Le pilote compile avec `flutter build apk --debug --no-pub --target-platform android-x64 -t tool/studio/main.dart` depuis `packages/app`.

Capture immersive à 1 080 × 2 160, densité 440, police système à 1, portrait verrouillé, interface fr-FR. Chaque étape attend un libellé et un type de widget, la fin des chargements d’images puis la stabilisation des animations. Les erreurs Flutter et l’absence de l’activité Android interrompent la prise. `adb shell screencap` fournit les pixels. `adb shell screenrecord` enregistre à 32 Mbit/s demandés pendant 3 à 24 secondes selon la scène. Sa cadence variable suit les changements Android. Le montage suit les horodatages, coupe les fins inactives et normalise à 30 i/s. Les photos et le relief sont préparés avant de filmer. Pendant les huit prises WebView, une sonde lit les états à environ 5 Hz. Elle contrôle le chargement, la progression, les routes et les volumes des bâtiments de Valloire, les quatre consignes de virage, le déplacement de chaque marqueur et les deux photos successives. Dans la vallée de la Romanche, les positions de démonstration des deux photos sont au km 23,8 et au km 28,7. Le pilote mesure aussi le cap et le tangage du panorama natif. Ces contrôles se répètent sur les portions retenues. Le contrôle FFmpeg recherche ensuite les arrêts de 320 ms ou plus dans la zone de carte du clip de 35 s. Vérifier visuellement les intervalles entre mesures et les deux écrans Flutter, agenda et bilan. Les valeurs mesurées figurent dans `output/sources/fr-FR/captures.json`.

En cas d’erreur, lire le dernier scénario et examiner `marketing/.cache/failure.png` si disponible. Vérifier `adb devices`, `emulator -list-avds`, l’accélération et les ports. Un changement de libellé ou de structure doit être répercuté dans les assertions et revu à l’écran. Reprendre par `bun run marketing:build`. Chaque nouvelle prise peut différer par la date de l’agenda, la phase du paysage ou les temps de réaction. Une série inspectée reste reproductible à partir des sources conservées.

Références techniques utilisées pour le pilote et le rendu [Android Debug Bridge](https://developer.android.com/tools/adb), [options de l’émulateur](https://developer.android.com/studio/run/emulator-commandline), [Sharp](https://sharp.pixelplumbing.com/api-output/) et [FFmpeg](https://ffmpeg.org/ffmpeg-filters.html).
