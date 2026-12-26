# Notifications Android de HollyBike

Dans **Notifications → Mes alertes → Suivi en direct**, les réglages du téléphone restent accessibles hors ligne. Les exemples de suivi, de guidage et d’écran verrouillé utilisent des données fictives. Pour contrôler le rendu de System UI, démarrer une balade de test et déplier la notification. Les aperçus Flutter ne reproduisent pas les surcouches des constructeurs.

## Présentation et confidentialité

Le projet utilise Flutter, Kotlin, les ressources Android et le SDK de compilation et de ciblage 37. Le minimum suit Flutter. Les textes suivent l’application en français, les distances en mètres ou kilomètres et les vitesses en km/h. L’heure d’arrivée utilise le format horaire du téléphone.

| Choix | API 24 à 35 | API 36 | API 37 et suivantes |
| --- | --- | --- | --- |
| Automatique | Cockpit | Si éligible, guidage en ProgressStyle et suivi standard Android. Sinon cockpit | Si éligible, guidage en ProgressStyle et suivi en MetricStyle quand des valeurs existent. Sinon cockpit |
| Live Updates | Choix indisponible. Une préférence restaurée garde le rendu standard | Styles Android avec demande facultative de mise en avant | Idem, avec MetricStyle pour le suivi renseigné |
| Cockpit personnalisé | RemoteViews compactes et dépliées | Identique | Identique |
| Minimaliste | Modèle simple | Modèle simple | Modèle simple |

Une erreur de construction ou de publication du rendu riche déclenche un essai simple. Sur l’écran verrouillé et l’écran éteint, le service publie directement une carte native de guidage avec uniquement la manœuvre, sa distance et l’état du GPS. Elle peut être mise en avant par Android et conserve les commandes de voix quand les indications sont autorisées. La commande de fin reste accessible après déverrouillage. La carte détaillée porte aussi une version publique réduite, utilisée par Android pendant la transition vers le verrouillage. Désactiver les indications publiques conserve une carte générique et masque le texte de la puce. Le mode discret du guidage masque les détails de l’itinéraire même après déverrouillage.

La [mise en avant Android](https://developer.android.com/develop/ui/views/notifications/live-update) dépend de l’autorisation, du canal, du modèle et du système. La puce reste facultative. Une suppression détectée par le service coupe les nouvelles demandes de promotion pour cette session. Un canal bloqué reste bloqué. Le service utilise les permissions existantes, démarre depuis une activité visible et ne demande pas de localisation permanente.

Le canal **Guidage moto** est créé sans son ni vibration, avec une importance normale à sa première création. Les réglages déjà choisis pour ce canal sont conservés. Le raccourci **Réglages Android du guidage** ouvre ce canal. Le réglage système de l’écran verrouillé décide si la carte peut apparaître, notamment lorsque le téléphone filtre les notifications silencieuses.

## Qui publie quoi

Les chemins Kotlin partent de `packages/app/android/app/src/main/kotlin/com/hollybike/hollybike`. Les chemins Flutter partent de `packages/app/lib`.

| Producteur et contenu | Publication | Action et migration |
| --- | --- | --- |
| `tracking/TrackingForegroundService.kt`, suivi club, hors connexion ou personnel | ID 444, canal silencieux `tracking_channel` | `RecordingNotification` ouvre la sortie ou le journal actif. L’arrêt ou la pause requiert une confirmation à l’arrêt. |
| Même service, manœuvres, signal et alertes de guidage | Même ID 444, canal silencieux `ride_guidance` | `GuideNotification` prend la priorité. Voix, répétition et retour au guidage. Quitter le guidage rend la place au suivi restant. |
| `offline/library.dart`, pause personnelle explicite | `tracking_channel`, ID −444, tag `ride_pause`, 24 h maximum | Rouvre le brouillon pour reprendre ou terminer. Cette carte temporaire n’entretient pas le GPS. |
| `notification/background/push_card.dart`, participation, modifications, proposition de sortie | `rides_registration`, `rides_changes`, `rides_club` | ID du message et tag `ride_<id>`. Le serveur vérifie le reçu avant l’ouverture de la sortie. |
| Même producteur, veille, départ imminent, météo | `rides_day`, `rides_hour`, `rides_weather` | Même dédoublonnage, actions autorisées selon la famille et l’échéance. |
| Sauvegarde locale et rappel « Bilans et souvenirs » | `rides_recap`, ID négatif et tag `ride_summary_<clé>` | Une carte par compte et sortie, ou par balade personnelle. Le rappel ajoute les accès au groupe et aux souvenirs dans les deux ordres d’arrivée. |
| Anciens messages FCM mixtes en arrière-plan | Android et Firebase | Le gestionnaire Dart ignore les messages déjà affichés par Android. Leur présentation et leur fusion échappent au client. |
| Téléchargements confiés à Android | DownloadManager | Le système conserve la progression, les droits et la fin du téléchargement. |

Les sept canaux du club restent dans le groupe `hollybike_rides`. Les identifiants existants préservent les choix de l’utilisateur. La lecture en boîte de réception retire seulement les cartes concernées. Aucun effacement global. Le bilan local est actif par défaut, sous réserve des autorisations Android. Pour une sortie du club, il respecte aussi les préférences du compte, la catégorie et les heures de silence. Les balades personnelles restent indépendantes de ces options de club. Désactiver le bilan local laisse le rappel du club indépendant.

`AppNotifications` traite les messages de données et vérifie la liaison au compte. `NoticeLedger` sérialise les écritures des moteurs Flutter dans le stockage privé et borne le suivi à sept jours, 512 identifiants et 128 bilans. Aucun tracé ni détail des métriques dans ce registre. Sans identifiant de sortie dans un rappel discret, jusqu’à 32 reçus attendent au maximum 24 h une résolution via la boîte authentifiée. Le mode discret masque le contenu et les raccourcis détaillés. Un bilan lu ou supprimé ne doit pas réapparaître à l’arrivée de la seconde source.

## Cycle de vie et coût

- `positions/background/location_background_runner.dart` alimente les consommateurs depuis un seul fournisseur. Cadence demandée de 5 s en partage seul et de 1 s pour le guidage ou le GPS personnel. Les écritures et le partage conservent une cadence d’environ 5 s. `ServiceJournal` écrit le fichier local et l’interface relit les points validés. Un arrêt attend la dernière écriture.
- `GuideBridge.kt`, `ride_service.dart` et `service_guide.dart` utilisent un contrat versionné et des identifiants de session. Le moteur actif calcule les manœuvres. Le plan complet ne circule qu’en cas de changement. Hors actualisation visible, la progression est mémorisée en RAM environ toutes les 3 s et lors d’une annonce. La voix utilise le même moteur de synthèse.
- Si l’activité disparaît, le moteur du service reprend le parcours, la liaison ou le détour, le sens et les seuils vocaux. Il n’effectue aucune nouvelle requête de météo ou de recalcul. Au retour du même compte, l’interface reprend les options de route et de météo. Les outils liés à la page d’origine, notamment le groupe en direct et le sélecteur de station, peuvent nécessiter de rouvrir cette page. Une sortie téléchargée reste hors ligne.
- La disparition du processus entier arrête aussi le service. Aucun redémarrage autonome après arrêt forcé ou redémarrage du téléphone. Les points durables restent récupérables via le journal. Un fournisseur qui se ferme deux fois sans échantillon ne déclenche pas de boucle de redémarrage. Un guidage sans nouvelles pendant 90 s libère sa place.
- `RidePolicy.kt` filtre les valeurs impossibles et périmées, puis choisit jusqu’à trois mesures. Le chronomètre Android utilise une base monotone. Les consignes changent immédiatement aux transitions utiles, avec une actualisation de présence à 30 s. La cadence visuelle ne pilote jamais l’acquisition GPS.
- `RidePreview.kt` travaille en mémoire sur un seul thread, avec une tâche en attente et des résultats invalidés par génération. Au maximum 128 lignes de coordonnées relatives, pauses séparées et largeur plafonnée à 360 px. Cadence de dessin limitée à 15 s pour un même rendu. Pas de tuiles, de requêtes réseau ni de profil inventé. Le profil nécessite des altitudes valides. Une grande police donne la priorité au texte.
- Ajouter une mesure dans `recording_progress.dart`, `RidePolicy.kt`, les ressources et les préférences Dart/Kotlin. Conserver l’unité et l’absence de valeur dans les tests. Pour un style, étendre `rideLayout` et isoler les appels dépendant du SDK. Pour une famille de push, définir le canal, les actions et leur validation dans `push_card.dart`, puis tester lecture, expiration, compte et discrétion.

## Vérification

Depuis `packages/app`, en complément des [scénarios de navigation](navigation-tests.md).

```sh
flutter analyze --no-pub
flutter test --no-pub --concurrency=1 test/ride_handoff_test.dart test/guide_tracking_test.dart test/guide_service_test.dart test/guide_announcements_transfer_test.dart test/recording_notification_test.dart test/ride_settings_test.dart test/notification_center_test.dart test/push_card_test.dart test/summary_notification_test.dart
(cd android && ./gradlew :app:testDebugUnitTest --no-daemon --max-workers=1)
```

Définir `HOLLYBIKE_VISUAL_DIR` sur un dossier de test pour exporter les aperçus fictifs Flutter. Les tests JVM vérifient les politiques et les préférences. La validation System UI, de la voix et de la consommation nécessite un appareil.

| Essai sur téléphone de test | Résultat à contrôler |
| --- | --- |
| API 24, 31, 33, 34, 35, 36 et 37, clair, sombre, grande police, TalkBack | Contenu compact et déplié, ordre des actions, indications lisibles et absence de débordement. Sur 36 et 37, comparer promotion autorisée, refusée et notification balayée. |
| GPS ou notifications refusés puis rétablis, canal bloqué | Explication et raccourci vers le réglage utile. Aucune boucle de demande, aucun démarrage tardif après annulation. |
| Club, personnel, trajet téléchargé, avec et sans guidage | Un service et une carte active. Couper le guidage puis le suivi, recommencer en ordre inverse. Vérifier les derniers points et rejouer une ancienne commande. |
| Verrouillage, déverrouillage, destruction de l’activité avec « Ne pas conserver les activités » puis retour via la notification | Aucune adresse, destination, identité ni géométrie publique. Le journal progresse, la consigne est à jour, la voix ne se répète pas au rattachement. Restaurer le réglage initial après le test. |
| Intercom Bluetooth, appel, déconnexion, tunnel, détour, reprise GPS | Contrôler le routage audio réel, la perte de priorité, l’absence d’ordre périmé et la reprise de la manœuvre. |
| Sauvegarde puis rappel et ordre inverse, doublons, mode discret, déconnexion et autre compte | Une seule carte mise à jour, aucune fuite de compte. En mode discret, rétablir le réseau pour la résolution du reçu. |
| Deux parcours simulés identiques d’au moins 30 min, écran éteint puis allumé | Comparer avec la version précédente sur le même appareil. Relever le nombre de publications, les réveils, la mémoire, les trames lentes et la batterie dans Android Studio Profiler ou Perfetto. Conserver uniquement les agrégats anonymisés. |
