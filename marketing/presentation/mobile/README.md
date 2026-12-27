# HollyBike · Prises de l’application

Les pilotes exercent les widgets Flutter du dépôt avec les gestes de WidgetTester. Ils rendent chaque point de contrôle avec RepaintBoundary dans le moteur Flutter de test sur Linux. Ils utilisent les thèmes, les icônes et les polices de l’application. Les images du téléphone mesurent 936 pixels de large, à la hauteur du widget choisi. Il s’agit du contenu de l’application, sans barre système ni capture d’un appareil physique.

Les comptes, les services, les localisations GPS et les réponses métier sont simulés localement. Chaque test dispose de son propre état. L’adresse de Camille en .example et le texte du champ de démonstration sont fictifs. L’album du Galibier utilisé pour présenter le lecteur et le film long tiré des données du studio sont deux exemples distincts. Aucune saisie n’est envoyée à un service de production.

## Préparer les prises

Lancer depuis la racine du dépôt avec le SDK Flutter épinglé, le cache Pub installé et les dépendances de packages/app déjà résolues. Les prises contenant des photos utilisent les fichiers locaux de la campagne marketing/output/club/20261227-022140-cartes/media/galibier-20261227-022140 et les données de packages/app/tool/studio/data. L’absence de ces ressources doit être corrigée avant de lancer les prises.

```bash
export FLUTTER_ROOT="$HOME/.local/opt/flutter-3.50.4/flutter"
export PUB_CACHE="$HOME/.local/opt/flutter-3.50.4/pub"
export PATH="$FLUTTER_ROOT/bin:$PATH"
mkdir -p marketing/.cache
python3 marketing/presentation/mobile/record.py theme auth/session_recovery film_import
python3 marketing/presentation/mobile/record.py agenda event/details_spacing
```

Sans argument, record.py sélectionne toutes les suites du dictionnaire suites. Les groupes peuvent aussi être lancés séparément pour limiter le pic de mémoire. Les copies instrumentées des pilotes de packages/app/test sont temporaires. Une ancre absente interrompt la préparation de la suite. Les cas qui correspondent à un repère de shots.txt ajoutent des plans au manifeste dans marketing/output/presentation-client/raw/mobile/index.json. Un nouveau rendu du même fichier remplace ce plan. Le répertoire de sortie doit rester local.

Les autres pilotes enregistrent les formulaires, la sortie personnelle et son raccourci de boucle. Éviter les sessions concurrentes avec le même verrou que record.py.

```bash
flock marketing/.cache/app.lock python3 marketing/presentation/mobile/extra.py theme offline solo departure_access
flock marketing/.cache/app.lock python3 marketing/presentation/mobile/loop.py
(
  cd packages/app
  flock ../../marketing/.cache/app.lock flutter test --no-pub --concurrency=1 -r expanded tool/presentation/guide.dart
)
```

Le pilote du guidage calcule 96 positions sur le Galibier à partir du mètre 48 292. Il fournit au moteur cartographique les états de GuideSession toutes les 500 ms et les couches transparentes de GuidePanel avec leurs commandes. Les positions et l’interface se trouvent dans raw/maps/guidance.json et raw/maps/hud. Les contrôles du radar et les alertes du groupe sont aussi enregistrés isolément dans leurs suites de widgets. Le rendu de la carte est enregistré séparément.

Les prises complémentaires de pickups.py reprennent les mêmes écrans aux étapes suivantes. Chaque nouveau repère de pickups.txt a son propre nom de fichier. Elles vérifient notamment l’état du garage après restauration, la modification de l’étape actuelle et les réglages après interaction.

```bash
python3 marketing/presentation/mobile/pickups.py theme edit_profile_screen profile_modal ride_settings rider ride_group
python3 marketing/presentation/mobile/pickups.py maintenance notification_center trip expense_sharing guide_exit event/details_spacing
python3 marketing/presentation/mobile/pickups.py agenda ride_poll loop waitlist profile_journeys solo
```

Le compte local peut recevoir une confirmation de réinitialisation sans envoi de courriel. Le pilote de copie vérifie le montant envoyé à un presse-papiers de test. L’enregistrement de la photo privée utilise la méthode de stockage de SoloRide et une photographie du studio. Le téléphone, les notifications Android, les transferts de fichiers système et la restitution sonore restent hors du moteur Flutter de test.

## Contrôle

Le catalogue audit.json associe les parcours à leur code source et à leurs conditions. Les exceptions techniques figurent dans limits.json. Le pilote de FilmScreen lance puis annule réellement la demande d’export avant l’appel à l’encodeur du téléphone. Pour la connexion, la réponse AuthConnected provient du contrôleur local et la réception du signal de succès est vérifiée dans le test. La restauration d’une session exerce séparément la nouvelle tentative et la confirmation de reconnexion.


Après les prises, exécuter `python3 marketing/presentation/mobile/check.py` depuis la racine. Le contrôle vérifie les blocs PNG et leurs sommes de contrôle, le format vertical, les identifiants des plans, les repères nommés et la présence de justifications pour les objectifs sans prise. La vue des détails photo sert aussi d’entrée au chapitre suivant. Cette reprise volontaire concerne les plans 17-d02 et 18-a00. Les plans 15-b06, 15-b07 et 15-b09 montrent le même réglage activé avant et après le passage à l’état désactivé dans 15-b08.

Le bilan avant montage indique les objectifs illustrés et les preuves partielles. Le fichier review.json décrit les actions ou les résultats dont la portée n’est pas démontrée entièrement, y compris les actions réellement effectuées dans le test mais sans image du résultat. Les outils de montage restent responsables de la couverture finale en fonction des plans retenus.

Le pilote principal de l’agenda est rangé dans `packages/app/test/presentation/agenda.dart` pour accéder aux utilitaires de test Flutter. Lancer également `python3 packages/app/tool/presentation/followup.py` depuis la racine pour les plans supplémentaires. Les index des prises auxiliaires portent le nom extras.json. Pour les contrôles du guidage, employer les options du pilote indiquées dans son code et les tests de l’application avec le même verrou. Ces prises n’appellent ni une synthèse vocale externe ni un téléphone.
