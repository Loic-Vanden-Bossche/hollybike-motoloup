# Météo des sorties

## Ce que montre la carte

Le radar s’ouvre depuis la recherche, une sortie, une étape, une balade personnelle ou la vérification du parcours. Dans « Météo du parcours », l’icône radar conserve le tracé et le passage sélectionné. Le changement d’heure de départ sert uniquement à simuler les prévisions. Le radar conserve les heures des observations.

- La [carte RainViewer](https://www.rainviewer.com/api/weather-maps-api.html) rassemble jusqu’à deux heures d’observations par pas de dix minutes. L’heure de l’image correspond à son assemblage, affiché dans le fuseau du téléphone. La zone grisée signale une absence de couverture. Une zone sans écho ne garantit pas une route sèche.
- Les [limites du service](https://www.rainviewer.com/api/transition-faq.html) incluent un zoom natif maximal de 7. En zoomant davantage, on agrandit la même image. La carte ne prédit pas le déplacement des averses. Les prévisions de passage proviennent d’Open-Meteo.
- En mode Ride et en guidage, l’utilisateur peut activer le radar à l’arrêt. Seule la dernière image est affichée. La carte consulte le bulletin toutes les cinq minutes lorsqu’elle est visible et masque la couche en cas d’échec ou si la dernière image date de plus de vingt minutes. Sur la carte dédiée, une série en retard est signalée et les séries de plus de quarante-cinq minutes sont écartées.

## Alertes de sortie

Le serveur examine les départs programmés dans les trois prochaines heures, toutes les quinze minutes, par lots tournants de 24 sorties. Il vérifie la météo au départ et à l’arrivée si celle-ci est planifiée dans les douze heures. En l’absence du lieu de départ, la destination de la première étape est évaluée à l’heure du départ et identifiée comme telle. Le détail des passages intermédiaires reste disponible dans la carte de prévision.

Les seuils HollyBike couvrent les rafales à partir de 60 km/h, la température à 2 °C ou moins, la pluie à partir de 5 mm en une heure et les codes météo de forte pluie, de pluie verglaçante, de neige, d’orage et de brouillard. Ce sont des estimations. Pour la vigilance officielle en France, consulter [Météo-France](https://vigilance.meteofrance.fr/).

Une alerte au maximum est créée par inscrit confirmé, sortie et horaire de départ. Le serveur revérifie l’état de la sortie et les inscriptions avant l’envoi. Les préférences Android se trouvent dans « Notifications → Mes alertes → Météo de mes sorties ». Les heures silencieuses et le mode discret s’appliquent aux notifications push. La consultation du radar reste indépendante.

## Configuration et données

- La variable d’environnement serveur `HOLLYBIKE_WEATHER_ALERTS` accepte `true` ou `false`. Par défaut, les contrôles sont actifs en mode cloud et désactivés en auto-hébergement. L’application affiche le réglage si la boîte de réception annonce `weatherAlerts` et la prise en charge du push.
- Les contrôles serveur transmettent à Open-Meteo les coordonnées des points planifiés, arrondies à deux décimales. Dans l’application, les prévisions utilisent des points arrondis à trois décimales. Les requêtes radar portent sur les tuiles visibles, sans lien GPX signé, nom de sortie ou compte. Le bouton de localisation de la carte dédiée demande une position ponctuelle.
- La carte utilise le service public [RainViewer](https://www.rainviewer.com/api.html) avec attribution et les prévisions utilisent [Open-Meteo](https://open-meteo.com/en/terms). Vérifier les conditions et les quotas avant tout usage commercial ou à grande échelle.
