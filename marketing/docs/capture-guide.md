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

Le téléchargement des dépendances et la compilation peuvent nécessiter le réseau. Les scénarios fonctionnent avec les données locales. Aucun identifiant de production n’est requis.

## Isolation

Réserver **HollyBike_Studio** au studio, sans compte personnel. Le CLI démarre cet AVD sur le port 5564 si nécessaire, avec le fuseau Europe/Paris et sans restauration d’instantané. Il vérifie son nom et son API avant l’installation. L’APK de débogage a le même identifiant Android que l’app. Il remplace donc une éventuelle installation sur cet AVD. Le script modifie la résolution et les réglages de cet appareil uniquement. Laisser libres les ports 5564, 5565 et 18431. Le processus démarre sans fenêtre et s’arrête après la prise si le CLI l’a lancé.

- `packages/app/tool/studio/main.dart` refuse l’exécution hors debug. Le routeur dédié, les dépôts de lecture, les BLoC et le flux de position remplacent les accès au compte. Aucun import du studio dans `lib`, aucun flavor ajouté.
- Le serveur de commande écoute dans Android sur la boucle locale, port 8431, avec redirection ADB locale sur 18431. Il fournit les couvertures graphiques fictives, les états d’affichage et les actions prévues. Le pilote arrête l’application et retire la redirection à la fin de la session.
- Les évènements commencent à J+2 puis sont espacés de sept jours. Le carnet contient six traces synthétiques. Le guidage avance par pas de 500 ms depuis le 20 septembre 2026 à 9 h 30. Aucune permission de localisation, de caméra ou de galerie personnelle à accorder. Ne pas utiliser ces tracés pour rouler.
- `PreviewTiles` refuse les requêtes. Le guidage affiche ses propres instructions hors ligne. RiderMap affiche la synthèse AtlasSketch sans charger le mode détaillé en WebView. L’atlas embarqué provient de `packages/app/tool/build_rider_atlas.py`. Aucun téléchargement massif de tuiles.

## Exécution et diagnostic

Les sorties de `marketing:capture` sont les PNG. `marketing:record` remplace les clips. `marketing:build` prend les deux pendant une même session quand les sources manquent ou divergent. Le pilote compile avec `flutter build apk --debug --no-pub --target-platform android-x64 -t tool/studio/main.dart` depuis `packages/app`.

Capture immersive à 1 080 × 2 160, densité 440, police système à 1, portrait verrouillé, interface fr-FR. Chaque étape attend un libellé et un type de widget, la fin des chargements d’images puis la stabilisation des animations. Les erreurs Flutter et l’absence de l’activité Android interrompent la prise. `adb shell screencap` fournit les pixels. `adb shell screenrecord` enregistre à 24 Mbit/s demandés sur une fenêtre de six secondes. Sa cadence variable suit les changements Android. Le montage s’appuie sur les horodatages, complète la fin fixe et normalise à 30 i/s. Les valeurs mesurées figurent dans `output/sources/fr-FR/captures.json`.

En cas d’erreur, lire le dernier scénario et examiner `marketing/.cache/failure.png` si disponible. Vérifier `adb devices`, `emulator -list-avds`, l’accélération et les ports. Un changement de libellé ou de structure doit être répercuté dans les assertions et revu à l’écran. Reprendre par `bun run marketing:build`. Chaque nouvelle prise peut différer par la date de l’agenda, la phase du paysage ou les temps de réaction. Une série inspectée reste reproductible à partir des sources conservées.

Références techniques utilisées pour le pilote et le rendu [Android Debug Bridge](https://developer.android.com/tools/adb), [options de l’émulateur](https://developer.android.com/studio/run/emulator-commandline), [Sharp](https://sharp.pixelplumbing.com/api-output/) et [FFmpeg](https://ffmpeg.org/ffmpeg-filters.html).
