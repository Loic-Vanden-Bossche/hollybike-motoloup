# Validation du guidage moto

Voir aussi la [matrice des notifications Android](notifications-android.md) pour les rendus, la reprise après destruction de l’activité et les essais sur téléphone.

## Scénarios reproductibles

Depuis `packages/app`, les commandes suivantes utilisent des positions, des groupes et des bulletins simulés. Les tests Flutter remplacent les services Android et les tests JavaScript simulent les événements de la carte.

```sh
flutter test --no-pub --concurrency=1 test/navigation_test.dart test/guide*_test.dart test/crew_watch_test.dart
flutter test --no-pub test/push_card_test.dart test/notification_center_test.dart test/recording_notification_test.dart
node --test test/guide_map.test.cjs
```

| Situation | Résultat attendu | Tests dans `packages/app/test` |
| --- | --- | --- |
| GPS désactivé, autorisation refusée, dialogue Android interrompu | Les réglages s’ouvrent sur action explicite. Une reprise ne redemande pas systématiquement l’autorisation. | `guide_lifecycle_test.dart` |
| Premier relevé tardif, position trop ancienne, bruit, horloge corrigée, tunnel | Les consignes attendent une position valide. Un saut aberrant ou deux écarts séparés par une perte de signal ne déclenchent pas de liaison. | `navigation_test.dart`, `guide_session_scenarios_test.dart` |
| Boucle, croisement, aller-retour sur la même voie | Le départ et l’arrivée restent distincts. Un demi-tour figure au point de rebroussement. Le cap et la progression départagent les passages. | `guide_route_scenarios_test.dart`, `guide_session_scenarios_test.dart` |
| Épingles, chicane, deux intersections à 12 m, giratoire sans sortie renseignée | Chaque manœuvre garde son sens. Les courbes estimées sont distinguées des indications routières. Aucun numéro de sortie n’est inventé. | `guide_route_scenarios_test.dart`, `navigation_test.dart` |
| Sens opposé, écart à 1 Hz, retour près d’un virage | Le cap est vérifié sur plusieurs relevés. Un écart confirmé est annoncé une fois. Le virage imminent prime au retour. | `guide_session_scenarios_test.dart` |
| Liaison annulée, tardive ou invalide, station avant le point de retour | Le parcours initial et les exclusions sont conservés. Une ancienne réponse ne remplace jamais le trajet retrouvé. | `navigation_test.dart`, `guide_lifecycle_test.dart`, `guide_session_scenarios_test.dart` |
| Départ en cours d’étape, météo désactivée, panne d’une source, danger sur deux passages | Le bulletin couvre la section en cours. Chaque source conserve son échéance. Un danger encore actif peut être annoncé au retour. | `guide_conditions_test.dart`, `guide_lifecycle_test.dart` |
| Groupe chargé, panne, retrait du partage, réserve et station proche | Les demandes d’aide restent prioritaires parmi les pilotes. Une position retirée disparaît. Un danger proche reste visible. | `crew_watch_test.dart`, `guide_conditions_test.dart`, `guide_dashboard_test.dart`, `guide_fuel_test.dart` |
| Rotation, encoche, texte agrandi, jour et nuit | La position, le virage et les repères occupent la partie libre de la carte. Les réglages se ferment en mouvement. | `guide_dashboard_test.dart`, `guide_map.test.cjs` |
| Tuile manquante, panne réseau, perte du rendu, reprise tardive | Le guidage local reste disponible. Les tentatives sont limitées et une ancienne carte ne peut pas recouvrir la nouvelle. | `guide_map_recovery_test.dart`, `guide_map.test.cjs` |
| Voix en échec, mise en arrière-plan, retour au guidage | Le visuel reste lisible. La voix peut relire le virage après réactivation. La reprise attend un nouveau relevé. | `navigation_test.dart`, `guide_lifecycle_test.dart` |
| Verrouillage, refus ou révocation des notifications, perte du GPS | Avec autorisation, la voix et le GPS restent actifs. En tunnel, la répétition ne lit aucune consigne périmée. Sans autorisation, le guidage reprend au premier plan. | `guide_service_test.dart` |
| Intercom occupé, voix locale absente, choix des alertes | Après un refus temporaire de priorité audio, la prochaine consigne est recalculée. La notification indique une voix absente. Les catégories vocales restent indépendantes de la carte. | `guide_service_test.dart`, `guide_audio_test.dart` |
| Alerte de groupe, confidentialité et cadence | Un danger ne masque pas la direction. La notification discrète exclut les noms et les coordonnées. Les changements de manœuvre sont immédiats, les mises à jour répétitives sont regroupées. | `guide_notification_test.dart` |
| Arrêt du guidage, fin de l’enregistrement, nouvelle balade | Les commandes concernent uniquement la session courante. Une seule source de positions alimente le suivi partagé et le guidage. La fréquence des envois au groupe reste plafonnée. | `guide_tracking_test.dart`, `guide_service_test.dart` |
| Trajet local, position périmée ou reprise du mouvement | La distance vient du journal. Un changement de compte, de trajet ou de vitesse pendant la confirmation empêche l’arrêt. | `recording_notification_test.dart` |
| Départ, place libérée, bilan et mode discret | Les raccourcis ouvrent le bon onglet. Une échéance passée disparaît et la lecture d’un message conserve la notification GPS. | `push_card_test.dart`, `notification_center_test.dart` |
| Étape très courte, dernière intersection, route parallèle, dépassement de l’arrivée | L’arrivée requiert la proximité physique de la destination et la fin du tracé. Elle est annoncée une seule fois et arrête le recalcul. | `guide_session_scenarios_test.dart` |

## Essais complémentaires sur Android

Utiliser des comptes de test et préparer les changements de réglages à l’arrêt. Pour les essais en mouvement, confier les observations à un passager ou rejouer un trajet sur banc.

1. Ouvrir successivement le guidage depuis Mode Ride, une balade solo, une variante, un point de regroupement et une étape téléchargée en mode avion. Vérifier la destination, les pauses et le retour à l’écran d’origine.
2. Connecter un intercom, simuler un appel puis une perte de la liaison audio avant deux virages rapprochés. Vérifier la reprise de la voix locale, le volume, le silence après fermeture et la lisibilité des consignes.
3. Passer du Wi-Fi au réseau mobile puis couper les données. Vérifier le tracé local, la reprise des rues, le maintien de la position GPS et l’expiration des avis. Couper ensuite le GPS seul et vérifier la disparition des repères de position.
4. Avec deux téléphones, retirer le partage d’un pilote, changer de groupe, signaler puis résoudre une panne. Vérifier le résultat en direct et après reconnexion.
5. En mode profil, rejouer un même trajet dense avec et sans relief, de jour et de nuit. Relever les temps d’image Flutter et WebView, les ralentissements pendant une rotation, la mémoire et la consommation sur la durée. Consigner le modèle de téléphone, Android et la version de WebView.
6. Sur Android 16 ou plus récent, autoriser puis désactiver les notifications en direct. Comparer à une version antérieure. Vérifier la lisibilité en mode sombre, les actions, le contenu masqué sur l’écran verrouillé et le retour à la bonne carte.
7. Pendant un enregistrement personnel puis partagé, verrouiller le téléphone, répéter une consigne, couper la voix et terminer le guidage. Vérifier qu’une seule notification reste visible et que le journal continue. Refaire le trajet en terminant d’abord le suivi partagé.
8. Rejouer le même trajet de 30 minutes à niveau de charge, réseau et température comparables, écran allumé puis verrouillé. Comparer les relevés de batterie, l’activité de la WebView, les réveils CPU et la fréquence GPS. Vérifier la libération du service après le dernier arrêt.
9. Avec Firebase de test, recevoir une offre puis un rappel au premier plan, en arrière-plan et après fermeture de l’app. Vérifier une seule carte par message, l’échéance en heure locale et les raccourcis vers la fiche, la carte, le groupe et les souvenirs. Essayer aussi une installation antérieure à la mise à jour.
10. Activer le mode discret puis couper une catégorie et tester les heures silencieuses. Changer de compte pendant la livraison, lire les messages puis refuser les notifications Android. Vérifier la confidentialité des alertes, la disponibilité du centre et la continuité du journal.
11. Couper le GPS en enregistrement local. Vérifier la disparition de la vitesse et de la commande après vingt secondes. Rétablir le GPS à l’arrêt, annuler une demande de fin puis la confirmer sur le même trajet.
