# HollyBike au guidon avec Android Auto

HollyBike utilise Android Auto projeté depuis le téléphone sur un écran compatible, par câble ou sans fil selon le matériel. L’écran reçoit une interface de navigation native. Les photos, l’administration du club et la saisie de formulaires restent sur le téléphone. Android Automotive OS installé dans un véhicule est une autre plateforme.

## Avant de partir

1. À l’arrêt, connectez-vous au bon compte sur le téléphone. Autorisez la localisation précise et les notifications. Vérifiez que le canal de guidage est actif.
2. Dans les réglages du guidage, laissez **Guidage écran éteint** activé. **Carte sur Android Auto** permet de masquer le tracé, la position, les rues et les compagnons pendant le guidage projeté. Le réglage de confidentialité de la notification du téléphone reste indépendant.
3. Pour une zone sans réseau, téléchargez la sortie et vérifiez la couverture du fond de carte. Testez le son dans le casque. La sortie audio dépend du téléphone, de l’écran et de l’intercom.
4. Ouvrez HollyBike depuis le lanceur Android Auto. Un guidage déjà actif dans le service du téléphone est repris automatiquement.

## Choisir un parcours

| Accès | Comportement |
| --- | --- |
| Destination | Validez un lieu, puis choisissez **Rapide** ou **Sinueux**. Ce dernier demande au calculateur d’éviter autoroutes et péages. La limite du planificateur est de 150 km à vol d’oiseau. |
| Sortie du club | Sélectionnez une sortie en cours à laquelle vous êtes inscrit. Seule une étape active avec tracé permet le départ. Le téléphone vérifie à nouveau le compte et l’inscription avant de charger le tracé. |
| Boucle moto | Demandez environ 40, 80 ou 120 km. Vérifiez la distance calculée avant de démarrer. **Autre boucle** change la direction de recherche. |
| Sorties téléchargées | Choisissez parmi les six premières étapes ou sections des téléchargements récents, selon la capacité de l’écran. Le guidage suit le tracé depuis son départ, sans calcul de liaison en ligne. Seules les rues téléchargées sont disponibles. |
| Balade libre | Affichez la carte en ligne centrée sur la moto. Ce mode utilise le GPS pendant l’affichage et ne démarre aucun enregistrement. |

La recherche d’adresse utilise le géocodeur Android. Une adresse validée et une demande de navigation reçue de l’assistant peuvent faire appel à un service distant. Les coordonnées seules sont interprétées localement. Un calcul en ligne transmet le départ et les points nécessaires au serveur HollyBike. Le fond de carte en ligne demande des tuiles à OpenFreeMap. Un lancement depuis le guidon ne démarre ni journal ni partage au club. Démarrez ces fonctions sur le téléphone si vous en avez besoin.

## Pendant le trajet

- L’écran principal indique la prochaine manœuvre et sa distance. Il présente aussi la suivante lorsqu’elles sont rapprochées, et l’arrivée estimée quand elle est calculable. En guidage connecté, les quatre commandes principales sont **Terminer**, la voix, **Essence** et **Trajet**. Le menu Trajet permet de répéter une consigne et de voir le parcours entier. La voix est initialement coupée pour un départ depuis le guidon.
- La carte suit le cap et adapte le cadrage à la vitesse. Les commandes de carte permettent de déplacer la vue, de zoomer et de revenir à la moto. La vue libre revient au suivi après 12 secondes d’inactivité. Les commandes dépendent du contrôleur et des capacités de l’hôte.
- Une position trop ancienne suspend les indications. En cas d’écart, la carte conserve le tracé. Le recalcul du retour dépend des options et services de guidage du téléphone. Près d’une manœuvre en mouvement, la carte reprend la priorité sur les menus. Elle revient également après dix secondes dans un menu en roulant.
- **Terminer** arrête le guidage et la voix. Un journal déjà en cours continue sur le téléphone. Si une autre application prend le guidage, HollyBike cède la navigation. Une déconnexion physique laisse le service du téléphone poursuivre un trajet réel tant qu’Android le permet.

## Rouler en groupe

Avant de partir, ouvrez la sortie sur le téléphone et confirmez **Partager ma position** si vous souhaitez que les autres vous voient. Ce choix active aussi l’enregistrement du trajet. **Trajet → Groupe** indique si ce partage est activé pour la sortie en cours. Un partage activé ne confirme pas la réception d’un point par le groupe, qui dépend du GPS et du réseau.

| Repère | Signification |
| --- | --- |
| Point bleu ou chiffre | Un pilote ou plusieurs pilotes proches |
| Double chevron vers le haut ou le bas | Ouvreur ou serre-file |
| Point d’exclamation rond rouge | Besoin d’essence ou problème mécanique signalé par un participant |
| Triangle orange | Incident de circulation |
| Éclair violet | Risque météo sur le parcours |
| Pompe ou symbole de pause | Station ou arrêt du parcours |

- Avec **Sortie du club** ou un guidage de groupe repris du téléphone, la carte affiche les participants qui partagent leur position dans votre groupe d’allure. Le nombre en direct correspond aux positions visibles, pas au nombre d’inscrits. La carte regroupe les points proches et privilégie jusqu’à 16 repères, en commençant par les demandes d’aide, l’ouvreur et le serre-file. Le combiné secondaire affiche uniquement la navigation.
- Le direct nécessite une connexion et les droits sur la sortie. Les repères obsolètes disparaissent. **Trajet → Groupe** donne l’état du direct. À l’arrêt, choisissez un signal puis confirmez pour prévenir le groupe. **Autres signaux** réunit la pause, la prochaine jonction, **Tout va bien** et **Effacer mon signal**. Le service vérifie l’arrêt sur plusieurs positions GPS. Ce signal s’adresse aux participants de la sortie.
- **Trajet → Alertes et météo** indique les incidents sur le parcours et distingue un service indisponible d’une absence d’incident connu. Les prévisions nécessitent le consentement à l’envoi de points du trajet à Open-Meteo. Les alertes prioritaires utilisent l’affichage natif des hôtes compatibles et la voix selon les préférences du guidage. La météo, le trafic et le groupe restent gérés par le service lorsque l’interface du téléphone est fermée et qu’Android Auto reste connecté.
- Le mode carte masquée retire aussi ces outils de l’écran du guidon. Le mode simulation ne lance aucun service de groupe.

## Vérifier un changement de parcours

À l’arrêt, ouvrez **Trajet → Groupe → Regroupement et plan B**. Cette commande s’utilise pendant le guidage en ligne d’une étape moto du club. Vérifiez la différence de temps et de distance ainsi que le lieu de regroupement. **Actualiser** recharge les informations du groupe.

1. Vérifiez le numéro proposé avant de choisir **Confirmer la version 4**, par exemple. Une copie téléchargée reste distincte de cet accord.
2. Choisissez **Guider sur le plan B** pour changer de trajet. Le téléphone vérifie la version après le téléchargement. Si elle a changé, le trajet actif reste en place. Vérifiez à nouveau les différences avant de confirmer.
3. En quittant Android Auto, reprenez sur le téléphone le guidage réellement lancé. Une simple confirmation ne modifie aucun tracé.
4. Si un résumé est disponible, un casque connecté permet d’**Écouter les changements** à l’arrêt. **Arrêter la lecture** coupe le résumé. La perte du casque interrompt la lecture et les instructions de guidage restent prioritaires. Si Android ne reconnaît pas de sortie audio privée, consultez le texte à l’arrêt.

## Prévoir une pause essence

**Essence** consulte les stations correspondant au carburant et aux filtres du téléphone. La recherche connectée utilise des points de la route ou la zone de la position courante. Le panneau présente jusqu’à cinq stations et le prix au litre quand le catalogue couvre la zone. La distance vers une station n’est pas le coût du détour. L’autonomie affichée est une estimation qui nécessite un relevé compatible.

- Sur un itinéraire, la recherche privilégie les stations proches des 80 prochains kilomètres. À l’arrêt, vérifiez la station et choisissez **Ajouter la pause** pour calculer le détour et rejoindre le tracé. Si la position ou la sélection n’est plus valide, le trajet reste inchangé. Vous pouvez retirer la pause à l’arrêt.
- En balade libre, la recherche couvre les 10 km autour de la moto. Une station peut devenir une nouvelle destination.
- Sur une étape téléchargée, consultez les stations enregistrées avec le parcours. Pour calculer un détour sans réseau, passez par **Trajet** puis **Hors connexion**. Vérifiez la date des données.

## Rejoindre le parcours sans réseau

Avant le départ, téléchargez la sortie et vérifiez sa zone de secours dans **Couverture hors connexion** sur le téléphone. Lancez le guidage d’une étape moto depuis **Sorties téléchargées**. À l’arrêt, avec la carte visible et une position GPS fiable, ouvrez **Trajet** puis **Hors connexion**. Le téléphone calcule les liaisons dans la zone enregistrée.

1. Dans **Comparer les retours**, comparez **Retour au tracé** avec le raccourci vers le regroupement ou l’arrivée, si le téléphone en trouve un. Vérifiez la durée, la distance et les arrêts sautés après **Sans**. Ouvrez la proposition puis touchez **Guider**.
2. Pour rejoindre une station, ouvrez plutôt **Pause essence**. Vérifiez la durée supplémentaire et la date des données. Sélectionnez une station accessible puis **Ajouter la pause**.
3. Pour interrompre le détour à l’arrêt, revenez dans **Trajet**, **Hors connexion**, **Comparer les retours** puis **Reprendre le tracé initial**.

Un choix expire au bout d’une minute. Touchez **Actualiser** pour relancer le calcul. Si aucune liaison n’est disponible, le guidage reste inchangé. Le menu se ferme si la moto repart pendant le choix. Le mode simulation ne permet pas de lancer ces détours.

## Recette avant diffusion

Les tests JVM couvrent le cycle de vie simulé de la bibliothèque AndroidX. Les points suivants nécessitent aussi une vérification sur téléphone avec le [Desktop Head Unit](https://developer.android.com/training/cars/testing/dhu) puis sur un écran moto, à l’arrêt.

1. Tester une première connexion, le refus puis l’autorisation du GPS et des notifications, un compte fermé et un changement de compte pendant la préparation. Un calcul abandonné ne doit jamais démarrer le guidage.
2. Démarrer depuis le téléphone puis depuis le guidon, y compris par commande vocale. Vérifier le choix du lieu et le refus de remplacer un guidage en cours.
3. Activer le mode de simulation de l’hôte une fois HollyBike ouvert, puis démarrer une étape téléchargée.

```sh
adb shell dumpsys activity service com.hollybike.hollybike.auto.HollyBikeCarService AUTO_DRIVE
```

La simulation est limitée à la session Android Auto. Elle doit être refusée si un enregistrement est en cours. Les points simulés ne doivent apparaître ni dans le carnet ni dans le groupe. Déconnecter la session avant tout trajet réel.

4. Vérifier les enchaînements de virages, les alertes, le mode jour et nuit, le déplacement au tactile et à la molette, le retour au suivi et le cadrage en écran partagé. Sur un combiné secondaire compatible, vérifier la carte seule et l’absence de données météo ou de commandes.
5. Tester une perte du GPS, un passage hors réseau, la reprise et la fin. Vérifier le son avec intercom, écran verrouillé et téléphone débranché. Comparer le journal avant et après **Terminer**. Vérifier le silence de HollyBike lorsqu’un autre GPS prend la main.
6. Avec deux comptes de test inscrits dans la même allure, vérifier l’apparition du second pilote puis l’arrêt de son partage. Refaire le test après fermeture de l’interface du téléphone. Vérifier la disparition des positions lors d’une coupure du réseau et leur retour après reconnexion.
7. Vérifier le refus de modifier le trajet en mouvement avec des positions simulées en test. Sur un trajet réel à l’arrêt, confirmer puis retirer une pause, contrôler la reprise sur téléphone, les alertes et l’absence de partage implicite. Vérifier le comportement sans réseau et sans autorisation météo.
8. À l’arrêt sur une étape téléchargée, couper les données mobiles et le Wi-Fi. Vérifier les retours, une station et l’annulation du détour. Laisser expirer un choix, puis tester **Actualiser**. Vérifier que le journal initial est conservé et que le menu des détours est absent en simulation.
9. Contrôler le rendu et le fonctionnement avec la version signée du canal de test. Vérifier l’activation du format Android Auto dans Play Console et fournir un accès de test au contrôle Google via le formulaire prévu.

Voir les [règles de navigation Android Auto](https://developer.android.com/training/cars/apps/navigation), les [critères de qualité](https://developer.android.com/docs/quality-guidelines/car-app-quality) et les [étapes de distribution Google Play](https://developer.android.com/training/cars/distribute).
