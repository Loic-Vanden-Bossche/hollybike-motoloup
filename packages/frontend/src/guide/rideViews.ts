import type { GuideView } from "./model";

// Captures from HollyBike’s Flutter and map demos. Vehicle screens are simulations.
const pin = (...values: GuideView["pins"][number]) => values;

export const rideViews: Record<string, GuideView[]> = {
	"moto-solo": [
		{
			image: "lieux-explorer",
			title: "Dans l’onglet Explorer",
			pins: [pin(1, 4.3, 29.3, 91.4, 6.2, "Dans la rubrique « En route », touchez « Partir rouler ».")],
		},
		{
			image: "ride-libre",
			title: "Choisir son mode de balade",
			pins: [pin(2, 4.1, 47.2, 26.3, 8.4, "Choisissez « Libre » si vous voulez décider de la route en chemin."), pin(3, 4.1, 61.5, 91.8, 5.7, "Touchez « Rouler en mode Ride » pour suivre votre position sur la carte.")],
		},
		{
			image: "ride-nom",
			title: "Nommer sa balade à l’arrivée",
			pins: [pin(5, 55.7, 61.5, 30.2, 6.1, "Après avoir donné un nom à la balade, touchez « Enregistrer ».")],
		},
	],
	"moto-boucle": [
		{
			image: "ride-boucle",
			title: "Régler la longueur de la boucle",
			pins: [pin(1, 6.7, 68.1, 86.6, 4.9, "Glissez le rond pour régler la distance, puis touchez « Proposer une boucle » plus bas.")],
		},
		{
			image: "ride-variantes",
			title: "Comparer les propositions",
			pins: [pin(2, 4.1, 53.8, 91.8, 5.7, "Touchez « Autre boucle » pour obtenir une nouvelle proposition.")],
		},
		{
			image: "ride-destination",
			title: "Pour rejoindre une adresse",
			pins: [pin(3, 4.1, 60.9, 63.4, 9.7, "Choisissez le type de route et les voies à éviter."), pin(4, 4.1, 72.9, 91.8, 6.6, "Saisissez le nom de la ville ou une adresse dans « Lieu en France », puis touchez la loupe.")],
		},
	],
	"moto-depart": [
		{
			image: "ride-agenda",
			title: "Votre prochaine sortie",
			pins: [pin(1, 7.1, 44.4, 85.9, 6.5, "Touchez « Préparer mon départ » juste sous le nom de la sortie.")],
		},
		{
			image: "ride-verifications",
			title: "Avant de prendre la route",
			pins: [pin(3, 7.5, 18.1, 85.5, 7.1, "Dépliez « Points à vérifier » pour trouver le plein et le test du casque."), pin(5, 7.1, 10.1, 85.9, 6.5, "Touchez « Rejoindre le départ » pour aller au rendez-vous.")],
		},
	],
	"moto-gpx": [
		{
			image: "ride-source",
			title: "Choisir la source du tracé",
			pins: [pin(2, 6.7, 88.2, 86.7, 9.2, "Pour un fichier sur le téléphone, touchez « Importer ».")],
		},
		{
			image: "ride-verification",
			title: "Vérifier le sens du trajet",
			pins: [pin(3, 5.9, 86.8, 88.2, 6.7, "Le cercle marque le départ et le drapeau l’arrivée. Si le sens convient, touchez « Ajouter à la sortie ».")],
		},
		{
			image: "ride-reutiliser",
			title: "Pour reprendre un ancien trajet",
			pins: [pin(4, 7.1, 84.8, 85.9, 7.4, "Après « Réutiliser », ouvrez « Mes trajets enregistrés » pour choisir une balade.")],
		},
	],
	"moto-roadbook": [
		{
			image: "ride-creation",
			title: "Dessiner son itinéraire",
			pins: [pin(1, 6.7, 77, 86.7, 7.1, "Touchez « Créer un roadbook » pour placer les étapes sur la carte.")],
		},
		{
			image: "ride-arret",
			title: "Ajouter une pause sur la route",
			pins: [pin(3, 34.4, 47.2, 10.3, 10.1, "Choisissez « Pause » puis sa durée juste en dessous. Ici, l’arrêt dure 15 minutes.")],
		},
		{
			image: "ride-ordre",
			title: "Organiser les points de passage",
			pins: [pin(4, 50.3, 30.9, 23.4, 7.6, "Touchez « Boucler » pour revenir au départ, puis « Valider l’ordre » en bas.")],
		},
	],
	"moto-voyage": [
		{
			image: "ride-programme",
			title: "Retrouver le programme",
			pins: [pin(1, 6.7, 73.6, 86.7, 6.8, "Dans « Points à vérifier », touchez le voyage indiqué avec sa durée.")],
		},
		{
			image: "ride-planning",
			title: "Une journée de voyage",
			pins: [pin(2, 8.6, 14.7, 82.7, 6.9, "Touchez le nom de l’étape pour la voir sur la carte."), pin(4, 8.6, 8.4, 82.7, 6.2, "Enregistrez le programme du jour avant de perdre le réseau.")],
		},
		{
			image: "ride-chambre",
			title: "Retrouver sa chambre hors connexion",
			pins: [pin(3, 7.1, 12, 85.1, 8.2, "Le numéro de la chambre et les personnes qui la partagent figurent sous « Ma chambre ».")],
		},
	],
	"moto-journee": [
		{
			image: "ride-planning",
			title: "Modifier un jour du voyage",
			pins: [pin(1, 7.1, 60.2, 85.5, 6.4, "Ouvrez la journée puis touchez « Modifier la journée ».")],
		},
		{
			image: "trip-editor-night",
			title: "Choisir les étapes du jour",
			pins: [pin(2, 4.1, 57, 91.8, 8.4, "Cochez les étapes du jour. Ici, seul le col du Galibier est disponible.")],
		},
		{
			image: "journee-reservations",
			title: "Organiser les repas et les nuits",
			pins: [
				pin(3, 4.1, 50.4, 91.8, 5.6, "Touchez « Ajouter une réservation » pour prévoir un repas ou une nuit."),
				pin(4, 4.1, 75.4, 91.8, 5.6, "Touchez « Ajouter une chambre » pour répartir les places."),
				pin(5, 4.1, 92.6, 91.8, 5.6, "Une fois les chambres attribuées, touchez « Enregistrer la journée »."),
			],
		},
		{
			image: "ride-hebergement",
			title: "Ajouter un hébergement",
			pins: [pin(3, 7.5, 82.1, 85, 7.4, "Activez « Réservation confirmée » uniquement après avoir reçu l’accord de l’hôtel.")],
		},
		{
			image: "ride-attribution",
			title: "Attribuer les places",
			pins: [pin(4, 7.5, 73.6, 85, 14.9, "Sélectionnez chaque personne qui dormira dans cette chambre, puis touchez « Attribuer ».")],
		},
	],
	"moto-meteo": [
		{
			image: "ride-previsions",
			title: "Comparer les heures de départ",
			pins: [pin(1, 6.7, 60.7, 86.3, 14.5, "Touchez une heure pour lire les prévisions. Ici, 16 h est sélectionné."), pin(2, 7.1, 87.3, 85.9, 6.5, "Touchez « Météo sur l’itinéraire » pour voir la suite du parcours.")],
		},
		{
			image: "ride-passages",
			title: "La météo le long de la route",
			pins: [pin(3, 34.8, 42, 9.2, 8.5, "Touchez une température sur la carte pour lire les prévisions à votre heure de passage.")],
		},
	],
	"moto-radar": [
		{
			image: "lieux-explorer",
			title: "Dans l’onglet Explorer",
			pins: [pin(1, 4.3, 56.2, 91.4, 6.2, "Touchez « Radar météo » pour observer la pluie et la neige.")],
		},
		{
			image: "ride-radar",
			title: "Les commandes du radar",
			pins: [pin(3, 3.1, 6.5, 13.7, 6, "Touchez le triangle pour voir comment les averses se déplacent."), pin(4, 72.5, 1.3, 11, 4.9, "Le bouton à curseurs ouvre la légende et le réglage de transparence.")],
		},
	],
	"moto-conditions": [
		{
			image: "ride-meteo",
			title: "Depuis la météo de la sortie",
			pins: [pin(1, 4.7, 58.7, 91.4, 7.4, "Touchez « Vérifier le parcours » sous la météo de l’itinéraire.")],
		},
		{
			image: "ride-fermeture",
			title: "Repérer une route fermée",
			pins: [pin(2, 8.2, 28.3, 83.1, 8, "Touchez « Voir au km 5,6 » pour situer la fermeture sur la carte."), pin(3, 8.2, 73.1, 83.1, 5.9, "Choisissez « Chercher une variante » si cette option est proposée.")],
		},
		{
			image: "ride-variante",
			title: "Décider du détour",
			pins: [pin(3, 3.1, 32.9, 72.5, 8.4, "Comparez les kilomètres et le temps en plus avant de lancer le guidage.")],
		},
	],
	"moto-hors-ligne": [
		{
			image: "ride-depart",
			title: "Télécharger toute la sortie",
			pins: [pin(1, 7.1, 77.2, 85.5, 7.6, "Dans « Avant le départ », touchez « Télécharger la sortie ».")],
		},
		{
			image: "lieux-explorer",
			title: "Dans l’onglet Explorer",
			pins: [pin(2, 4.3, 63, 91.4, 6.2, "Ouvrez « Sorties hors connexion » pour retrouver vos copies.")],
		},
		{
			image: "sorties-hors-ligne",
			title: "Vérifier la date du téléchargement",
			pins: [pin(2, 4.1, 11, 91.8, 12.4, "Lisez la date de la copie sous « Disponible », puis touchez la sortie.")],
		},
		{
			image: "copie-hors-ligne",
			title: "Préparer le bon tronçon",
			pins: [pin(2, 8.2, 37.4, 83.6, 5.7, "Si la sortie a changé, touchez « Actualiser la copie » avant de perdre le réseau."), pin(3, 4.1, 54.8, 91.8, 7, "Ouvrez « Étape » pour afficher le trajet à suivre.")],
		},
		{
			image: "ride-hors-ligne",
			title: "Choisir une étape sans réseau",
			pins: [pin(3, 8.2, 52.5, 83.6, 5.7, "Une fois l’étape choisie, touchez « Guidage hors connexion »."), pin(4, 4.1, 68.3, 91.8, 5.7, "Pour conserver votre trace, touchez aussi « Enregistrer mon trajet ».")],
		},
	],
	"moto-essence": [
		{
			image: "lieux-explorer",
			title: "Dans l’onglet Explorer",
			pins: [pin(1, 4.3, 49.6, 91.4, 6.2, "Touchez « Stations à proximité » pour chercher autour de vous.")],
		},
		{
			image: "ride-stations",
			title: "Choisir son carburant et sa zone",
			pins: [pin(2, 37, 2.2, 26, 7.7, "Choisissez le carburant de votre moto. Ici, le SP98 est sélectionné."), pin(3, 2.4, 54.3, 37, 6.5, "Avec un itinéraire, « Sur le trajet » affiche les stations le long du parcours.")],
		},
		{
			image: "ride-prix",
			title: "Consulter le détail du détour",
			pins: [pin(4, 2.6, 71.9, 36.8, 10.8, "Touchez la ligne de la station pour vérifier son adresse et la date du prix.")],
		},
	],
	"moto-autonomie": [
		{
			image: "ride-autonomie",
			title: "Indiquer l’autonomie restante",
			pins: [pin(1, 30.8, 20.4, 38.5, 21.3, "Vérifiez le carburant, le volume du réservoir et la consommation de votre moto."), pin(2, 30.8, 57.1, 38.5, 14.2, "Ici, la moto peut parcourir 82 km. On garde 35 km de réserve.")],
		},
		{
			image: "ride-plein",
			title: "Après le plein ou à la fin du partage",
			pins: [pin(3, 50.5, 36.4, 18.9, 6.5, "Après le ravitaillement, touchez « Plein fait » pour actualiser l’estimation."), pin(5, 55.1, 81.5, 14.4, 6.8, "Pour retirer votre autonomie du calcul commun, touchez « Arrêter le partage ».")],
		},
	],
	"moto-gps": [
		{
			image: "ride-club-approche",
			title: "Rejoindre le départ avec les couleurs du club",
			pins: [pin(2, 3.4, 1.5, 93.2, 12.6, "Les 23 m indiquent la distance en ligne droite jusqu’au départ. Tenez compte des voies accessibles."), pin(4, 33.7, 92.8, 32.5, 4.8, "À l’arrêt, touchez « Recalcul » pour activer le retour au tracé. Ici, il est désactivé.")],
		},
		{
			image: "ride-guidage",
			title: "Lire la carte pendant le guidage",
			pins: [pin(2, 3.4, 1.8, 93.1, 12.9, "La prochaine consigne est en haut. Ici, le rond-point est à 70 m."), pin(3, 74.9, 23.9, 22.9, 5.9, "Après avoir déplacé la carte, touchez « Recentrer » pour revenir sur votre position.")],
		},
		{
			image: "ride-gps-paysage",
			title: "Distinguer une alerte de la prochaine consigne en paysage",
			pins: [pin(2, 9.5, 62.5, 37, 17.5, "L’alerte concerne les gravillons à 150 m. Le prochain virage reste indiqué à gauche, en haut de l’écran, à 240 m.")],
		},
		{
			image: "ride-retour",
			title: "Autoriser le retour au tracé",
			pins: [pin(4, 62.4, 59.1, 24.3, 6.9, "Touchez « Activer » pour autoriser le calcul d’un itinéraire de retour.")],
		},
		{
			image: "ride-quitter",
			title: "Couper les consignes à l’arrivée",
			pins: [pin(5, 7.8, 44.4, 84.7, 9.1, "Choisissez « Arrêter le guidage ». Vérifiez aussi l’enregistrement de la balade.")],
		},
	],
	"moto-ride": [
		{
			image: "ride-libre",
			title: "Partir sans choisir une destination",
			pins: [pin(1, 4.1, 61.5, 91.8, 5.7, "Avec « Libre » sélectionné, touchez « Rouler en mode Ride » pour ouvrir la carte.")],
		},
		{
			image: "ride-ride",
			title: "La carte en mode Ride à l’arrêt",
			pins: [pin(2, 91.1, 1, 8.3, 12.4, "Touchez la feuille « Éco » pour alléger la carte."), pin(3, 2.9, 82.9, 22.9, 11, "Touchez « Destination » pour choisir la suite du trajet.")],
		},
	],
	"moto-partage": [
		{
			image: "ride-attente-position",
			title: "Le partage est activé et le téléphone cherche sa position",
			pins: [pin(2, 4.5, 41.9, 91, 8.9, "Attendez le premier point GPS lorsque « En attente de position… » apparaît.")],
		},
		{
			image: "ride-suivi",
			title: "Vérifier qui peut voir votre position",
			pins: [pin(2, 3.9, 48.2, 92.2, 9.1, "Le suivi GPS est activé. Consultez la limite de partage dans « Groupe » puis « Fin de la sortie »."), pin(3, 50.5, 29, 21, 4.7, "Ouvrez « Groupe » pour retrouver les autres pilotes.")],
		},
		{
			image: "ride-groupe",
			title: "Vérifier la fraîcheur des positions",
			pins: [pin(3, 18, 67.9, 40.8, 4.7, "Lisez le délai près du symbole GPS. Ici, la dernière position date de 12 secondes."), pin(4, 7.5, 24.6, 85.1, 6.7, "À l’arrêt, touchez « Modifier mon statut » pour changer le message visible par le groupe.")],
		},
		{
			image: "ride-signaler",
			title: "Signaler un besoin à l’arrêt",
			pins: [pin(4, 6.7, 64.1, 87.1, 6.7, "Choisissez par exemple « Besoin d’essence » pour prévenir les autres pilotes.")],
		},
	],
	"moto-voix": [
		{
			image: "lieux-explorer",
			title: "Dans l’onglet Explorer",
			pins: [pin(1, 4.3, 42.8, 91.4, 6.2, "Touchez « Voix et intercom » après avoir connecté votre casque.")],
		},
		{
			image: "ride-casque",
			title: "Tester le son dans le casque",
			pins: [pin(1, 6.7, 62.2, 86.7, 7.5, "Touchez « Tester la voix ». Vérifiez que vous entendez le message dans le casque.")],
		},
		{
			image: "ride-voix",
			title: "Entendre les virages pendant le guidage",
			pins: [pin(3, 76.9, 27.4, 14.4, 4.9, "Laissez « Alertes uniquement » désactivé comme ici pour entendre les virages."), pin(4, 8.2, 20.7, 83.6, 5.7, "À l’arrêt, touchez « Répéter la consigne » pour vérifier le son.")],
		},
	],
	"moto-notification": [
		{
			image: "ride-presentation",
			title: "Présentation du suivi en direct",
			pins: [pin(2, 7.2, 11.6, 85.6, 6.5, "Ouvrez « Présentation » pour choisir l’apparence de la notification."), pin(4, 76.7, 20.6, 12.3, 5.7, "Touchez le cadenas pour voir ce que le guidage peut afficher sur l’écran verrouillé.")],
		},
		{
			image: "presentation-choix",
			title: "Choisir le format de la notification",
			pins: [pin(2, 6.4, 79.8, 87.2, 9.5, "Choisissez « Cockpit personnalisé » pour régler le contenu du panneau déplié.")],
		},
		{
			image: "metriques-ordre",
			title: "Mettre la durée en premier",
			pins: [pin(3, 8.2, 41.1, 83.6, 13.8, "La flèche fait monter une mesure d’une place. Ici, la durée passe avant la distance. Touchez ensuite « Revoir l’aperçu GPS ».")],
		},
		{
			image: "ride-verrouillage",
			title: "Ce qui apparaît sur l’écran verrouillé",
			pins: [pin(4, 7.2, 47.6, 85.6, 11.7, "Réglez « Indications sur écran verrouillé » sur ce téléphone."), pin(5, 7.2, 59.5, 85.6, 9.2, "Si aucune indication n’apparaît, ouvrez les réglages Android depuis cette ligne.")],
		},
	],
	"moto-detour": [
		{
			image: "ride-trajet",
			title: "Depuis le menu Trajet à l’arrêt",
			pins: [pin(1, 4.1, 14.3, 91.8, 6.6, "Touchez « Stations » en haut de la page pour chercher une pompe.")],
		},
		{
			image: "ride-prix",
			title: "Les stations à venir",
			pins: [pin(2, 21.3, 54.3, 17.8, 6.8, "Choisissez « Sur le trajet » pour afficher les détours possibles.")],
		},
		{
			image: "ride-detour",
			title: "Vérifier le retour sur la route prévue",
			pins: [pin(2, 3.7, 66.7, 34.2, 9.3, "Ici, le guidage reprendra le parcours au kilomètre 2,9."), pin(3, 3.7, 76.2, 34.2, 7.4, "Touchez « Ajouter une pause essence » pour passer par cette station.")],
		},
		{
			image: "ride-station",
			title: "La station ajoutée au guidage",
			pins: [pin(4, 22.6, 73.5, 74, 7.4, "« Station prévue » confirme l’arrêt. Ici, la pompe se trouve à 1,4 km.")],
		},
	],
	"moto-auto": [
		{
			image: "ride-auto-accueil",
			title: "Accueil Android Auto en simulation",
			pins: [pin(2, 3.4, 32, 93.3, 15.6, "Choisissez « Sortie du club » pour retrouver une étape du groupe."), pin(4, 3.4, 65.2, 93.3, 15.6, "Ouvrez « Sorties téléchargées » pour retrouver les itinéraires déjà copiés.")],
		},
		{
			image: "ride-auto-guidage",
			title: "Guidage Android Auto en simulation",
			pins: [pin(5, 2.9, 86, 11.9, 9.2, "À l’arrivée, touchez « Terminer » pour arrêter les consignes. Vérifiez le journal sur le téléphone.")],
		},
	],
	"moto-auto-hors-ligne": [
		{
			image: "ride-auto-accueil",
			title: "Choisir l’étape sur Android Auto en simulation",
			pins: [pin(1, 3.4, 65.2, 93.3, 15.6, "Ouvrez « Sorties téléchargées » pour retrouver l’étape préparée sur le téléphone.")],
		},
		{
			image: "ride-auto-guidage",
			title: "Repérer le bouton Trajet sur Android Auto en simulation",
			pins: [pin(2, 26.9, 85.6, 5.2, 10, "La carte pliée, à droite de la pompe, ouvre « Trajet ». Le menu « Hors connexion » est réservé au guidage réel, à l’arrêt.")],
		},
	],
	"moto-auto-groupe": [
		{
			image: "ride-auto-trajet",
			title: "Menu Trajet sur Android Auto en simulation",
			pins: [pin(1, 2.2, 17.2, 43.8, 18, "Touchez « Groupe » pour consulter les pilotes en direct."), pin(3, 2.2, 35.6, 43.8, 18, "« Alertes et météo » réunit les incidents et les prévisions.")],
		},
		{
			image: "ride-auto-guidage",
			title: "Accès aux stations sur Android Auto en simulation",
			pins: [pin(4, 20.4, 85.6, 6.3, 10, "La petite pompe en bas à gauche ouvre la recherche de stations.")],
		},
		{
			image: "ride-auto-essence",
			title: "Choix de la station sur Android Auto en simulation",
			pins: [pin(4, 2.5, 17.2, 42.9, 17.2, "Touchez une station pour vérifier le détour avant de l’ajouter.")],
		},
	],
	"moto-pause": [
		{
			image: "ride-journal",
			title: "Suspendre la balade à l’arrêt",
			pins: [pin(1, 3.9, 65.9, 92.2, 5.5, "Touchez « Mettre en pause » pour garder la balade ouverte.")],
		},
		{
			image: "ride-pause",
			title: "Repartir ou terminer la balade",
			pins: [pin(1, 3.9, 52.8, 92.2, 5.5, "Touchez « Reprendre le GPS » pour continuer la même balade."), pin(3, 3.1, 59.1, 93.7, 6.1, "À l’arrivée, touchez « Terminer la balade » pour passer à la sauvegarde.")],
		},
		{
			image: "ride-nom",
			title: "Enregistrer sous le nom de votre choix",
			pins: [pin(3, 14.1, 39.9, 71, 6.8, "Touchez le nom pour le modifier, puis confirmez avec « Enregistrer ».")],
		},
	],
	"moto-carnet": [
		{
			image: "ride-carnet",
			title: "Les trajets dans Mon espace moto",
			pins: [pin(2, 3.9, 15.7, 56.5, 4.8, "Choisissez « Tous », « Club » ou « Privés » pour limiter les trajets affichés."), pin(5, 66.3, 23.3, 26.7, 4.4, "Sur la carte « Mes routes », touchez « Explorer » pour l’agrandir.")],
		},
		{
			image: "carnet-filtres",
			title: "Ajuster les trajets visibles",
			pins: [pin(3, 6.8, 65.2, 86.4, 21.2, "Vérifiez le tri, le mois et la moto, puis touchez « Appliquer ».")],
		},
		{
			image: "carnet-recherche-vide",
			title: "Retrouver les trajets de l’onglet",
			pins: [pin(4, 25, 47, 50, 6.7, "Touchez « Effacer les filtres » pour retirer aussi la recherche. Ici, vous restez dans « Club ».")],
		},
		{
			image: "ride-cols",
			title: "Les cols repérés sur vos trajets",
			pins: [pin(6, 6.3, 52.3, 87.5, 8.5, "Touchez le nom du col pour retrouver les trajets où vous êtes passé à proximité.")],
		},
	],
	"moto-bilan": [
		{
			image: "ride-bilan-club",
			title: "Ouvrir les statistiques de sa balade",
			pins: [pin(1, 8.2, 55.7, 83.6, 5.7, "Sur la fiche de la balade, touchez « Bilan moto ».")],
		},
		{
			image: "ride-bilan",
			title: "Lire un bilan moto",
			pins: [pin(2, 6.3, 90.4, 87.5, 6.6, "Pour comprendre les mesures, dépliez « Comment lire le bilan ? » sous les statistiques.")],
		},
		{
			image: "ride-relecture",
			title: "Relire le parcours sur la carte",
			pins: [pin(3, 24.9, 3.4, 23.6, 9.7, "Lancez la lecture avec le triangle, puis choisissez « Immersion 3D » pour voir le relief.")],
		},
	],
	"moto-sync": [
		{
			image: "ride-local",
			title: "Reconnaître une balade qui reste sur le téléphone",
			pins: [pin(1, 7.7, 65.2, 84.6, 3.3, "La mention « sur ce téléphone uniquement » signale qu’il reste à faire la sauvegarde."), pin(2, 8.2, 68.6, 64.7, 4.7, "Touchez « Sauvegarder sur mon compte » pour garder le tracé.")],
		},
		{
			image: "ride-confirmer",
			title: "Confirmer la sauvegarde du tracé",
			pins: [pin(2, 57.7, 58.8, 33.1, 5.8, "Touchez « Synchroniser ». Les photos resteront sur le téléphone d’origine.")],
		},
		{
			image: "ride-balade",
			title: "Vérifier que la sauvegarde est terminée",
			pins: [pin(3, 4.1, 17.7, 91.8, 7.6, "Attendez la mention « Sauvegardée sur votre compte privé » avant de changer de téléphone.")],
		},
	],
	"moto-photos": [
		{
			image: "ride-balade",
			title: "Les photos de cette balade",
			pins: [pin(1, 65, 62.3, 25.6, 5.7, "En bas de la fiche, touchez « Ajouter » pour choisir une photo sur ce téléphone.")],
		},
		{
			image: "ride-photo",
			title: "Une photo dans la galerie privée du téléphone",
			pins: [pin(2, 8.2, 56.2, 40.8, 18.8, "Ouvrez la photo puis touchez « Exporter la photo » pour en garder une copie avant de supprimer la balade.")],
		},
		{
			image: "photos-conservees",
			title: "Photos encore présentes sur le téléphone",
			pins: [pin(3, 4.1, 28.9, 29.2, 13.5, "Touchez la vignette du cliché à conserver.")],
		},
		{
			image: "photo-privee",
			title: "Enregistrer une copie",
			pins: [pin(4, 60, 0.95, 12.3, 5.7, "Touchez le symbole de partage pour exporter la photo."), pin(5, 72.3, 0.95, 12.3, 5.7, "La corbeille efface la photo après confirmation. Vérifiez d’abord la copie exportée.")],
		},
	],
	"moto-export": [
		{
			image: "ride-explorer",
			title: "Les raccourcis dans Explorer",
			pins: [pin(1, 4.7, 40, 90.6, 6.1, "Touchez « Exporter un trajet en GPX » pour choisir une balade.")],
		},
		{
			image: "ride-export-club",
			title: "Autre accès depuis une balade privée",
			pins: [pin(2, 4.1, 27.3, 91.8, 6.6, "Touchez « Exporter en GPX » sous le bilan.")],
		},
		{
			image: "ride-export",
			title: "Choisir les informations du fichier",
			pins: [pin(3, 75.7, 53, 9.4, 3.9, "Laissez cette case vide si vous ne voulez pas inclure vos horaires."), pin(4, 42.7, 60.8, 43.9, 5.9, "Touchez « Enregistrer le GPX », puis choisissez où ranger le fichier.")],
		},
	],
	"moto-copie": [
		{
			image: "ride-balade",
			title: "Proposer une balade personnelle au club",
			pins: [pin(1, 4.1, 49.2, 91.8, 9.3, "Touchez « Créer une sortie du club » pour préparer une copie.")],
		},
		{
			image: "ride-copie",
			title: "Protéger son adresse avant le partage",
			pins: [pin(2, 3.9, 51.7, 91.8, 22.1, "Déplacez les deux ronds pour masquer séparément le départ et l’arrivée."), pin(3, 67.8, 92.3, 28.6, 6.3, "Après avoir vérifié le tracé au-dessus, touchez « Continuer ».")],
		},
	],
	"moto-garage": [
		{
			image: "ride-motos",
			title: "Les motos de votre garage",
			pins: [pin(1, 3.1, 22.2, 93.7, 6.4, "Touchez « Ajouter une moto » pour saisir la marque et le modèle."), pin(5, 78.8, 50.5, 13.7, 6.4, "Les trois points à droite du modèle permettent notamment d’archiver la moto.")],
		},
		{
			image: "ride-monture",
			title: "Changer de moto active",
			pins: [pin(3, 7.8, 88.4, 84.3, 5.5, "Sous la moto choisie, touchez « Utiliser cette moto ».")],
		},
		{
			image: "ride-association",
			title: "Corriger la moto d’un trajet passé",
			pins: [pin(4, 6.3, 81.1, 87.5, 16.7, "Dans « Moto utilisée », touchez la ligne du bon modèle.")],
		},
	],
	"moto-entretien": [
		{
			image: "ride-motos",
			title: "L’entretien de votre moto",
			pins: [pin(1, 8.2, 68, 83.5, 6, "Sur la fiche de la moto, ouvrez « Carnet d’entretien ».")],
		},
		{
			image: "ride-compteur",
			title: "Relever le kilométrage de la moto",
			pins: [pin(2, 7, 75.5, 86, 6.7, "Remplacez l’estimation par le chiffre affiché sur votre compteur.")],
		},
		{
			image: "ride-entretien",
			title: "Programmer la prochaine intervention",
			pins: [pin(3, 69, 42.8, 26.7, 5.8, "À droite du titre « Échéances », touchez « Planifier »."), pin(5, 68, 72.6, 25.5, 6, "Quand l’intervention est faite, touchez « Valider » sur le rappel correspondant.")],
		},
		{
			image: "ride-facture",
			title: "Garder la facture avec l’entretien",
			pins: [pin(5, 4.3, 57.1, 76.9, 5.9, "Touchez « Joindre une facture » ou l’appareil photo pour photographier le reçu."), pin(6, 3.5, 75.3, 92.9, 6.6, "Touchez « Enregistrer » pour ajouter l’intervention à l’historique.")],
		},
	],
	"moto-badges": [
		{
			image: "ride-niveau",
			title: "Votre niveau dans Badges",
			pins: [pin(1, 3.9, 15.7, 92.2, 17.1, "La barre indique votre progression et les points encore nécessaires."), pin(2, 4.3, 49.8, 62.4, 5.3, "Touchez « À gagner » pour voir les badges qui vous manquent.")],
		},
		{
			image: "ride-objectif",
			title: "Suivre un objectif du carnet",
			pins: [pin(2, 7.1, 35.2, 85.5, 15.1, "Ici, 3 balades sur 10 sont déjà comptées. Il en reste 7 pour obtenir le badge."), pin(3, 7.1, 51.4, 85.5, 6.4, "Touchez « Ouvrir le carnet » pour retrouver les balades prises en compte.")],
		},
	],
};
