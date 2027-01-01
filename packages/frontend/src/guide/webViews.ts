import type { GuideView } from "./model";

// The numbered images follow the Galibier demo take IDs (web and complement).
// The entry screens use the current client with a fictional club account.
const pin = (...values: GuideView["pins"][number]) => values;

export const webViews: Record<string, GuideView[]> = {
	"web-debut": [
		{
			image: "web-connexion",
			title: "La page de connexion",
			pins: [pin(2, 35, 55.6, 30, 5, "Après avoir saisi votre e-mail et votre mot de passe, cliquez sur « Se connecter ».")],
		},
		{
			image: "web-compte",
			title: "Les menus du site pour un administrateur",
			pins: [pin(3, 3, 44.8, 14.2, 4.7, "À gauche, cliquez sur la rubrique qui vous intéresse. La liste dépend de vos droits."), pin(4, 82.6, 13, 15.5, 4.3, "En haut à droite, cliquez sur votre nom puis sur « Se déconnecter ».")],
		},
	],
	"web-mot-de-passe": [
		{
			image: "web-connexion",
			title: "Le lien sous le bouton de connexion",
			pins: [pin(1, 44.2, 62.3, 11.6, 2.8, "Cliquez sur « Mot de passe oublié ? » pour demander le lien par e-mail.")],
		},
		{
			image: "web-0203b",
			title: "Le formulaire ouvert depuis le message reçu",
			pins: [pin(2, 38, 39.4, 24.2, 24.9, "Écrivez le nouveau mot de passe dans les deux cases, puis validez avec le bouton orange.")],
		},
	],
	"web-profil": [
		{
			image: "web-compte",
			title: "Le menu à votre nom et la fiche de profil",
			pins: [pin(1, 82.6, 8.6, 15.5, 4.3, "Cliquez sur « Mon compte » dans le menu en haut à droite."), pin(2, 30.9, 69.3, 14.8, 4.9, "Après avoir changé votre nom ou votre fonction, enregistrez votre profil.")],
		},
		{
			image: "web-0206",
			title: "Le casque par défaut aux couleurs du club",
			pins: [pin(3, 32.4, 38.3, 51.8, 15, "Choisissez votre fichier sous « Photo de profil », puis cliquez sur « Changer la photo ».")],
		},
	],
	"web-suppression": [
		{
			image: "web-bas-compte",
			title: "Le bas de votre page Mon compte",
			pins: [pin(2, 75.2, 89.2, 19.5, 5.2, "Faites défiler la page et ouvrez « Supprimer mon compte » pour lire les avertissements.")],
		},
		{
			image: "web-0209",
			title: "La vérification avant toute suppression",
			pins: [pin(3, 17, 40.8, 45.9, 13.9, "Vérifiez le compte concerné avant de cocher la case et de saisir le mot demandé."), pin(4, 42.5, 55.7, 7.1, 6.3, "En cas de doute, cliquez sur « Annuler » pour garder votre compte.")],
		},
	],
	"web-premiers-pas": [
		{
			image: "web-0291",
			title: "La dernière étape de la préparation du club",
			pins: [pin(3, 85.1, 24.2, 12.1, 7, "Cliquez ici pour préparer une première invitation."), pin(4, 90.1, 11.6, 7.3, 7.3, "En haut du bandeau, cliquez sur « Terminer » pour retrouver le tableau de bord.")],
		},
	],
	"web-identite": [
		{
			image: "web-0401",
			title: "La fiche de votre association",
			pins: [pin(1, 2.1, 14.9, 11.8, 6.6, "Dans le menu de gauche, ouvrez « Mon association »."), pin(2, 87.1, 14.3, 9.7, 7, "Cliquez sur « Personnaliser » dans le bandeau illustré.")],
		},
		{
			image: "web-0402",
			title: "Les trois formats de logo et les photos du club",
			pins: [pin(3, 52.3, 39.1, 44.6, 11.3, "Ajoutez ici un symbole qui reste lisible en petit dans l’agenda et sur les profils.")],
		},
		{
			image: "web-0403",
			title: "La palette Grenat en mode clair",
			pins: [pin(4, 63.8, 22.1, 11, 9, "Sélectionnez « Grenat » pour essayer ces couleurs."), pin(5, 93, 1.1, 4.9, 6.2, "Cliquez sur la lune pour passer à l’aperçu sombre.")],
		},
		{
			image: "web-effet",
			title: "L’effet Chrome à 65 % sur la palette Grenat",
			pins: [
				pin(6, 52.4, 52.8, 45.3, 6.1, "Dans « Effet des boutons », sélectionnez « Chrome · Reflet mobile »."),
				pin(7, 52.4, 60, 45.3, 8.5, "Déplacez le curseur « Intensité » pour ajuster le reflet."),
				pin(8, 54, 76.2, 42.2, 6.5, "Appuyez sur « Voir la sortie » pour essayer l’effet sans quitter l’aperçu."),
			],
		},
		{
			image: "web-0404",
			title: "Les titres des rubriques et le rendez-vous du club",
			pins: [pin(9, 52.3, 44.2, 44.6, 36.7, "Dans « Présentation », faites défiler la page pour compléter ces trois champs facultatifs."), pin(10, 73.7, 92.6, 23.2, 6.4, "Cliquez sur « Enregistrer » pour appliquer les changements au club.")],
		},
	],
	"web-invitation": [
		{
			image: "web-0411",
			title: "La liste des invitations",
			pins: [pin(1, 85.2, 13, 12, 6.2, "En haut à droite, cliquez sur « Créer une invitation ».")],
		},
		{
			image: "web-nouveau-lien",
			title: "Le formulaire pour inviter un membre",
			pins: [pin(2, 59.8, 35, 30, 21.8, "Gardez le rôle « Utilisateur » et choisissez la durée et le nombre d’utilisations."), pin(3, 82.5, 57.9, 7.2, 6.4, "Cliquez sur « Créer » pour retrouver le lien dans la liste.")],
		},
		{
			image: "web-2317",
			title: "Le partage depuis la ligne de l’invitation",
			pins: [pin(3, 17.8, 28.4, 3.8, 15.7, "Dans la première colonne, les trois icônes permettent d’afficher le QR code, de copier le lien ou de l’envoyer par e-mail.")],
		},
		{
			image: "web-2318",
			title: "L’envoi à une personne",
			pins: [pin(4, 41.7, 47.1, 16.7, 12.7, "Vérifiez l’adresse du destinataire avant de cliquer sur « Envoyer le mail ».")],
		},
	],
	"web-liens": [
		{
			image: "web-0411",
			title: "Les limites indiquées sur la ligne de l’invitation",
			pins: [pin(1, 59, 21.3, 34.8, 18.4, "Comparez le nombre d’utilisations au maximum autorisé et vérifiez la date d’expiration."), pin(3, 23.8, 33.5, 3, 5.6, "Pour arrêter le partage, utilisez la chaîne barrée sur la ligne du lien concerné.")],
		},
		{
			image: "web-invitation",
			title: "La page que peut voir votre invité",
			pins: [pin(2, 34.3, 55.9, 31.3, 7.3, "Si cette page apparaît, installez HollyBike puis rouvrez le lien reçu sur le téléphone.")],
		},
	],
	"web-membres": [
		{
			image: "web-0421",
			title: "La recherche dans les utilisateurs du club",
			pins: [pin(1, 38.2, 27, 7.7, 5.6, "Après la recherche, cliquez sur le nom souligné pour ouvrir la fiche.")],
		},
		{
			image: "web-0422",
			title: "Les droits et l’accès au club",
			pins: [pin(2, 36.2, 39.1, 19.2, 6.2, "Le menu « Rôle » détermine les droits accordés au membre."), pin(3, 36.2, 45.9, 19.2, 5.9, "Le menu « Statut » permet de suspendre l’accès sans supprimer le compte.")],
		},
	],
	"web-signalements": [
		{
			image: "web-2346",
			title: "Un signalement à vérifier",
			pins: [pin(2, 17, 23.4, 11.5, 4.1, "Ouvrez le lien souligné pour voir la photo avant de décider."), pin(3, 17.2, 27.6, 7, 6.5, "Cliquez sur « Clôturer » pour terminer l’examen en conservant la photo.")],
		},
	],
	"web-rapport": [
		{
			image: "web-0401",
			title: "Les deux rapports disponibles sur la fiche du club",
			pins: [pin(2, 29.7, 73.3, 13.2, 7, "À gauche, téléchargez les données entre les dates choisies."), pin(3, 72, 72, 12.3, 7.6, "À droite, téléchargez les données de l’année indiquée.")],
		},
	],
	"web-associations": [
		{
			image: "web-0430",
			title: "La liste des clubs de la plateforme",
			pins: [pin(1, 84, 12.4, 13.3, 7.1, "Pour ajouter un club, cliquez sur « Créer une association ».")],
		},
		{
			image: "web-0432",
			title: "La fiche d’un autre club",
			pins: [pin(2, 36.2, 35.9, 19.3, 6.5, "Vérifiez le statut du club avant de sauvegarder."), pin(3, 1.8, 53, 12.2, 27.6, "Utilisez les liens sous le nom du club sélectionné pour gérer ses membres et ses sorties.")],
		},
	],
	"web-configuration": [
		{
			image: "web-2302",
			title: "La page réservée au responsable du serveur",
			pins: [pin(2, 16, 11.9, 81.3, 7.1, "Les deux premiers blocs concernent la base de données et la sécurité. Laissez le responsable du serveur les régler."), pin(3, 16.5, 51.6, 8, 5.9, "Le bloc « SMTP » concerne l’envoi des e-mails du club.")],
		},
	],
	"web-creer-sortie": [
		{
			image: "web-0305",
			title: "La liste des événements du club",
			pins: [pin(1, 83.3, 12.7, 14, 6.8, "Dans « Mes événements », cliquez sur « Créer un événement » en haut à droite.")],
		},
		{
			image: "web-0601",
			title: "Les informations du brouillon",
			pins: [pin(2, 34.2, 25.2, 45.8, 24.6, "Donnez un nom à la sortie et indiquez le rendez-vous dans « Description »."), pin(3, 34.2, 50.7, 45.8, 9.2, "Choisissez le départ à gauche et la fin à droite.")],
		},
		{
			image: "web-0602",
			title: "La fiche avant publication",
			pins: [pin(4, 25.3, 34.1, 6.7, 4.7, "La mention « Brouillon » indique que la sortie reste à publier.")],
		},
	],
	"web-sondage": [
		{
			image: "web-0501",
			title: "La page Sondages du club",
			pins: [pin(1, 85.8, 9.8, 13, 6.8, "Cliquez sur « Nouveau sondage » en haut à droite.")],
		},
		{
			image: "web-0502",
			title: "Les dates et les itinéraires proposés",
			pins: [pin(2, 17, 60.7, 10.7, 6.8, "Cliquez sur « Ajouter une date » pour proposer un autre créneau."), pin(3, 17, 90.7, 12.2, 6.8, "Cliquez sur « Ajouter un parcours » pour proposer une autre destination.")],
		},
	],
	"web-vote": [
		{
			image: "web-0503",
			title: "Une case pour chaque proposition",
			pins: [pin(1, 11.3, 35.6, 35, 3.3, "Cochez chaque possibilité qui vous convient, même si plusieurs vous intéressent.")],
		},
		{
			image: "web-0504",
			title: "Le bas du bulletin de vote",
			pins: [pin(2, 7.4, 66.5, 61.5, 11.9, "Indiquez ici si vous venez avec un passager et votre budget maximum."), pin(3, 7.4, 80.4, 73, 3.9, "Cochez le rappel avant de cliquer sur « Enregistrer mon vote ».")],
		},
		{
			image: "web-0510",
			title: "Le choix de l’organisateur",
			pins: [pin(4, 78.9, 39.6, 14.6, 5, "Sur la ligne retenue, cliquez sur « Créer le brouillon » pour préparer la sortie.")],
		},
	],
	"web-bibliotheque": [
		{
			image: "web-0801",
			title: "La bibliothèque du club",
			pins: [pin(1, 84.5, 12.4, 12.8, 7.1, "Cliquez sur « Importer un trajet » en haut à droite.")],
		},
		{
			image: "web-0802",
			title: "Le fichier ajouté au nouveau trajet",
			pins: [pin(2, 57, 29.3, 23.2, 7.4, "Le nom du fichier apparaît sous le nom du trajet. Vérifiez-le avant de cliquer sur « Créer ».")],
		},
		{
			image: "web-0807",
			title: "Les commandes sur chaque ligne du tableau",
			pins: [pin(3, 86.8, 28.1, 3.5, 6.2, "Cliquez sur l’œil pour afficher le tracé du trajet."), pin(4, 69.7, 28.1, 3.7, 6.2, "La flèche vers le haut permet de fournir le fichier manquant.")],
		},
	],
	"web-etapes": [
		{
			image: "web-0603",
			title: "Le bloc Itinéraire de la sortie",
			pins: [pin(1, 58.8, 37.3, 38.3, 8.6, "Dans « Bibliothèque », choisissez le parcours que vous voulez ajouter."), pin(2, 58.8, 51, 38.3, 6.2, "Après avoir donné un nom à l’étape, cliquez sur « Ajouter une étape ».")],
		},
		{
			image: "web-0618",
			title: "Les commandes sous la carte d’une étape",
			pins: [pin(3, 65.5, 69, 7.7, 6.5, "Utilisez « Renommer » pour mieux distinguer les étapes."), pin(4, 58.7, 69, 6.5, 6.5, "Cliquez sur « Activer » sous le tracé à suivre.")],
		},
		{
			image: "web-0607",
			title: "L’itinéraire prêt à emporter",
			pins: [pin(5, 58.8, 64, 15.5, 7.1, "Téléchargez toutes les étapes en un seul fichier GPX.")],
		},
	],
	"web-publier": [
		{
			image: "web-0604",
			title: "Le programme avant publication",
			pins: [pin(2, 46.7, 36.1, 7.8, 42.1, "Vérifiez la durée de chaque pause dans les cases en minutes."), pin(3, 25, 82.7, 12.8, 6.8, "Cliquez sur « Enregistrer et publier » pour voir le dernier aperçu.")],
		},
		{
			image: "web-0606",
			title: "La dernière vérification",
			pins: [pin(4, 50.7, 79.1, 14.3, 7.1, "Cliquez sur « Confirmer la publication » si tout est correct. Sinon, revenez en arrière avec « Retour ».")],
		},
	],
	"web-inscription": [
		{
			image: "portail-agenda",
			title: "La prochaine balade et les autres sorties",
			pins: [pin(1, 7.4, 51.1, 34.6, 5.5, "Ouvrez la prochaine sortie pour lire les informations de départ.")],
		},
		{
			image: "web-0701",
			title: "Une sortie avec une place passager disponible",
			pins: [pin(2, 52.6, 53.7, 28.1, 5.1, "Cliquez sur « M’inscrire » après avoir vérifié votre choix.")],
		},
		{
			image: "web-0707",
			title: "Une place proposée après l’attente",
			pins: [pin(3, 11.8, 61.6, 45, 5.3, "Cliquez sur « Confirmer ma place » avant la date limite indiquée au-dessus.")],
		},
		{
			image: "web-0713",
			title: "Une fois inscrit comme pilote",
			pins: [pin(4, 11.8, 54.1, 75.4, 6.7, "Pour accueillir un passager directement, ouvrez votre selle aux inscriptions.")],
		},
	],
	"web-capacite": [
		{
			image: "web-0713",
			title: "La rubrique Participants de la sortie",
			pins: [pin(1, 17, 32.9, 38.3, 8, "Cliquez sur « Capacité et liste d’attente » pour voir les réglages.")],
		},
		{
			image: "web-0710",
			title: "Les limites de la sortie",
			pins: [pin(2, 17.8, 25.2, 24.2, 8.9, "Indiquez séparément le nombre de personnes et le nombre de motos."), pin(3, 18, 40.9, 13, 7.1, "Une fois le délai de réponse choisi, cliquez sur « Enregistrer les limites ».")],
		},
		{
			image: "web-0711",
			title: "L’ordre de la liste d’attente",
			pins: [pin(4, 37.3, 50.4, 11.2, 6.5, "Cliquez sur « Donner la priorité » en face de la bonne personne.")],
		},
	],
	"web-participants": [
		{
			image: "web-0713",
			title: "Le bloc Participants",
			pins: [pin(1, 17, 58.1, 38.3, 6.8, "Cliquez sur « Ajouter des participants » pour rechercher des membres du club.")],
		},
		{
			image: "web-0721",
			title: "La sélection des membres",
			pins: [pin(2, 35.2, 40.9, 29.7, 7.1, "Vérifiez les cases cochées et le nombre entre parenthèses avant de cliquer sur « Ajouter ».")],
		},
		{
			image: "web-0722",
			title: "Le rôle d’un inscrit",
			pins: [pin(3, 47.7, 51.6, 7, 5, "Sur la ligne « Rôle », cliquez sur « Membre » avec la flèche vers le haut.")],
		},
		{
			image: "web-0723",
			title: "Le rôle après nomination",
			pins: [pin(4, 45.8, 51.6, 8.8, 5, "La flèche vers le bas après « Organisateur » permet de rendre à cette personne le rôle de membre.")],
		},
	],
	"web-groupe": [
		{
			image: "web-0714",
			title: "La liste du groupe avant le départ",
			pins: [pin(1, 46.2, 18.4, 8.2, 6.8, "Cliquez sur « Actualiser » pour voir les dernières présences."), pin(2, 47.2, 59, 7.2, 6.8, "Cliquez sur « Répartir » à côté du nom du membre à affecter.")],
		},
		{
			image: "web-0716",
			title: "Le groupe d’un membre",
			pins: [pin(3, 35.2, 55.7, 29.7, 15.7, "Choisissez son rôle dans le dernier menu puis cliquez sur « Enregistrer le groupe ».")],
		},
		{
			image: "web-0717",
			title: "Le pointage au rendez-vous",
			pins: [pin(4, 19, 26.7, 11, 7.1, "Cliquez sur « Je suis sur place » pour signaler votre arrivée.")],
		},
	],
	"web-voyage": [
		{
			image: "web-0901",
			title: "Les journées du voyage",
			pins: [pin(1, 81.5, 12, 15, 6.5, "Cliquez sur « Ajouter une journée » à droite du titre « Voyage »."), pin(6, 60.5, 12, 12, 6.5, "Choisissez « Ouvrir mon voyage » pour préparer les prestations du séjour.")],
		},
		{
			image: "web-0902",
			title: "Le programme d’une journée",
			pins: [pin(2, 37, 20.7, 40.3, 10.4, "Choisissez les deux horaires sur la même journée."), pin(3, 17, 30.8, 72.7, 8.9, "Cochez les étapes à parcourir ce jour-là.")],
		},
		{
			image: "web-0903",
			title: "Les réservations et les chambres",
			pins: [pin(4, 17, 52.1, 26, 7.4, "Ajoutez une réservation ou une chambre, puis cochez les personnes concernées.")],
		},
		{
			image: "web-voyage-retrait",
			title: "Les effets du retrait définitif d’une journée",
			pins: [pin(7, 33, 43, 34, 20, "Vérifiez les éléments supprimés. Choisissez « Retour » pour conserver la journée et ses documents.")],
		},
	],
	"web-depenses": [
		{
			image: "web-2100a",
			title: "Les frais de la sortie",
			pins: [pin(1, 48.5, 33.8, 6.8, 6.8, "Dans « Dépenses », cliquez sur « Ajouter » à droite du titre.")],
		},
		{
			image: "web-2100b",
			title: "La répartition d’une dépense",
			pins: [pin(2, 35.8, 51.3, 28.3, 15.7, "Choisissez « Association » si le club prend en charge la dépense.")],
		},
		{
			image: "web-2104c",
			title: "Un exemple de partage à parts égales",
			pins: [pin(3, 34, 41, 32, 38, "Choisissez la personne qui a payé puis cochez les membres qui partagent les frais.")],
		},
		{
			image: "web-2101",
			title: "Les comptes du groupe",
			pins: [pin(4, 31.5, 25.8, 9.3, 7.1, "Après vérification des virements proposés, cliquez sur « Exporter CSV » pour garder le tableau.")],
		},
	],
	"web-cycle": [
		{
			image: "web-0620",
			title: "Une sortie prévue",
			pins: [pin(2, 24.8, 49.8, 11, 7.1, "Le bouton « Annuler la sortie » se trouve entre « Enregistrer » et « Supprimer ».")],
		},
		{
			image: "web-0622",
			title: "Une sortie déjà annulée",
			pins: [pin(3, 16.8, 80.3, 38.5, 9.2, "Pour la proposer à nouveau, commencez par choisir une nouvelle date de départ.")],
		},
		{
			image: "web-0624",
			title: "La fin d’une sortie en cours",
			pins: [pin(4, 35, 47.4, 28.2, 5.6, "Vérifiez le nombre d’enregistrements encore ouverts avant de clôturer pour tous.")],
		},
	],
	"web-bilan": [
		{
			image: "web-2001",
			title: "Le bilan d’une sortie terminée",
			pins: [pin(1, 17, 43.3, 80.2, 19.9, "Les quatre cases résument les inscriptions, les étapes, les photos et les frais."), pin(3, 89.3, 72.9, 8.2, 6.2, "Dans « Mes trajets », cliquez sur « Voir le débrief » pour ouvrir vos statistiques.")],
		},
		{
			image: "web-2002",
			title: "Les chiffres de votre étape",
			pins: [pin(3, 84.3, 12.4, 13, 10.1, "Utilisez « Comparer avec » pour choisir les chiffres à afficher à côté des vôtres.")],
		},
		{
			image: "web-0610",
			title: "Le parcours repris pour un autre jour",
			pins: [pin(4, 53.5, 53.9, 11.3, 7.1, "Vérifiez ce qui sera repris, puis cliquez sur « Créer le brouillon » pour préparer votre sortie.")],
		},
	],
	"web-roadbook": [
		{
			image: "web-0603",
			title: "Le départ depuis la fiche d’une sortie",
			pins: [pin(1, 58.5, 30.5, 10.3, 7.1, "Dans « Itinéraire », cliquez sur « Tracer une étape ».")],
		},
		{
			image: "web-book-start",
			title: "La recherche du point de départ",
			pins: [pin(2, 23.7, 62.8, 46.8, 9.4, "Tapez le nom du lieu de départ puis cliquez sur le bon résultat.")],
		},
		{
			image: "web-0810",
			title: "Le parcours et la liste des arrêts",
			pins: [pin(3, 90.7, 27, 7, 7.1, "Cliquez sur « Ajouter » au-dessus de la liste des points pour insérer un arrêt."), pin(4, 78.3, 90.4, 19.3, 7.1, "Dans la bibliothèque, cliquez sur « Enregistrer » une fois le trajet vérifié.")],
		},
	],
	"web-boucle": [
		{
			image: "web-0810",
			title: "La commande au-dessus de la carte",
			pins: [pin(1, 79.3, 10.1, 10.2, 6.2, "Cliquez sur « Générer une boucle » à gauche de « Recommencer ».")],
		},
		{
			image: "web-atelier-loop",
			title: "Une heure limite le jour même ou le lendemain",
			pins: [pin(2, 19.8, 62, 22.1, 21.5, "Vérifiez la date du retour et réservez le temps nécessaire aux pauses et à la marge.")],
		},
		{
			image: "web-atelier-choices",
			title: "Les différences de temps, de relief et de pistes",
			pins: [
				pin(3, 19.7, 71.4, 22, 5.2, "Dépliez les préférences adaptées à la pratique choisie."),
				pin(4, 72.1, 32.6, 24.7, 25.8, "Regardez ce que vous gagnez ou perdez en passant de A à B."),
				pin(5, 46.5, 89.2, 12.5, 5, "Une fois la variante choisie, ouvrez-la dans le roadbook."),
			],
		},
		{
			image: "web-loop-ready",
			title: "La boucle une fois ouverte dans le roadbook",
			pins: [pin(5, 67.5, 20.4, 31.7, 34.1, "Vérifiez l’ordre des arrêts et le retour au point de départ avant d’enregistrer.")],
		},
		{
			image: "web-loop-form",
			title: "L’autre recherche depuis le générateur sur la carte",
			pins: [pin(6, 30.5, 86.8, 39, 8.9, "Après avoir choisi la durée et les pauses, cliquez sur « Trouver mes boucles ».")],
		},
	],
	"web-lieux": [
		{
			image: "web-2320",
			title: "La carte des lieux connus du club",
			pins: [pin(1, 43.5, 86.2, 12.8, 7.4, "Ouvrez « Liste » pour vérifier si l’adresse existe déjà."), pin(2, 56.8, 86.2, 15.2, 7.4, "Cliquez sur « Ajouter » en bas de la carte pour proposer un lieu.")],
		},
		{
			image: "web-2322",
			title: "La fiche d’une nouvelle adresse",
			pins: [pin(3, 41.7, 63.4, 31.2, 13.9, "Ajoutez un conseil pour aider les autres à trouver le lieu."), pin(4, 41.5, 86.8, 31.3, 6.8, "Cliquez sur « Partager au club » pour rendre cette adresse visible aux membres.")],
		},
	],
	"web-meteo": [
		{
			image: "web-0604",
			title: "Les outils sous le tracé de l’étape",
			pins: [pin(1, 73.3, 36.7, 5, 6.5, "Cliquez sur « Météo » entre « Roadbook » et « Conditions ».")],
		},
		{
			image: "web-weather-start",
			title: "Les prévisions le long du trajet",
			pins: [pin(2, 63.5, 51.6, 11.3, 13.1, "Cliquez sur l’heure d’un passage pour le retrouver sur la carte.")],
		},
		{
			image: "web-weather-compare",
			title: "La comparaison des heures de départ",
			pins: [pin(3, 27.7, 23.4, 44.5, 8.8, "Cliquez sur une autre heure pour comparer le risque de pluie avec le départ prévu.")],
		},
	],
	"web-conditions": [
		{
			image: "web-0604",
			title: "La carte de l’étape dans la sortie",
			pins: [pin(1, 78.5, 36.7, 6.8, 6.5, "Cliquez sur « Conditions » sous la carte du parcours.")],
		},
		{
			image: "web-0811",
			title: "Un exemple de travaux signalés",
			pins: [pin(2, 17.7, 32, 32.2, 11.3, "Lisez le lieu et la période des travaux pour savoir si vous êtes concerné."), pin(3, 17.8, 43.3, 13.7, 5.9, "Cliquez sur « Chercher une variante » pour comparer les itinéraires.")],
		},
		{
			image: "web-0812",
			title: "La comparaison du trajet initial et du détour",
			pins: [pin(3, 57.3, 51.3, 39, 39.7, "Le trajet proposé est à droite. Votre sortie reste inchangée.")],
		},
	],
	"web-carburant": [
		{
			image: "web-0604",
			title: "Les outils de la sortie",
			pins: [pin(1, 85.2, 36.7, 6.5, 6.5, "Cliquez sur « Carburant » à droite sous la carte de l’étape.")],
		},
		{
			image: "web-1101",
			title: "La liste des stations sur la carte",
			pins: [pin(2, 28.5, 32.9, 11.8, 6.5, "Choisissez « Sur le trajet » pour voir les stations le long du parcours."), pin(3, 33.2, 39.4, 7.3, 5.3, "Ouvrez « Ma moto » pour adapter la recherche à votre autonomie.")],
		},
		{
			image: "web-1102",
			title: "L’autonomie et la réserve à garder",
			pins: [pin(3, 44.5, 63.7, 24.7, 12.4, "Indiquez les kilomètres restants et la marge que vous voulez garder.")],
		},
	],
	"web-direct": [
		{
			image: "web-1403",
			title: "Le suivi pendant la sortie",
			pins: [pin(1, 86.7, 37, 10.5, 6.8, "Cliquez sur « Suivre le groupe » pour afficher la carte.")],
		},
		{
			image: "web-1404",
			title: "La carte des positions partagées",
			pins: [pin(2, 89.3, 20.4, 8, 6.8, "Cliquez sur « Recentrer » pour ramener le groupe à l’écran."), pin(3, 80.7, 20.4, 8.8, 6.8, "Si le suivi s’interrompt, cliquez sur « Reconnecter ».")],
		},
	],
	"web-galerie": [
		{
			image: "web-1701",
			title: "La galerie de la sortie",
			pins: [pin(1, 64.8, 20.4, 8.3, 6.2, "Sélectionnez « Mes photos » pour afficher uniquement vos images."), pin(2, 85.5, 20.1, 11.8, 6.8, "Si vous voyez « Limiter aux inscrits », vos photos sont actuellement visibles par tout le club.")],
		},
		{
			image: "web-1705",
			title: "Les photos réservées aux inscrits",
			pins: [pin(3, 82, 20.1, 15.5, 6.8, "Cliquez sur « Partager avec l’association » uniquement si vous voulez élargir l’accès à tous les membres.")],
		},
		{
			image: "web-2311",
			title: "Le fichier prêt à envoyer",
			pins: [pin(4, 90.7, 12.4, 6.7, 7.4, "Après avoir vérifié le nom du fichier, cliquez sur « Valider ».")],
		},
	],
	"web-film": [
		{
			image: "web-1901",
			title: "La rubrique Film souvenir sous Mes trajets",
			pins: [pin(2, 86.8, 84.4, 10.5, 7.1, "Dans le bilan, cliquez sur « Ouvrir le studio ».")],
		},
		{
			image: "web-1904",
			title: "La lecture du film dans le studio",
			pins: [pin(3, 50.8, 77, 5.3, 6.8, "Cliquez sur « Lire » sous le film pour vérifier le montage."), pin(4, 59.7, 76.7, 12.2, 6.8, "Cliquez sur « Exporter en WebM » pour télécharger la vidéo.")],
		},
	],
	"web-garage": [
		{
			image: "web-2201",
			title: "Les motos de votre garage",
			pins: [pin(1, 86.6, 22.7, 11.8, 5.3, "Dans « Garage », cliquez sur « Ajouter une moto » en haut à droite."), pin(3, 67.5, 51.4, 6.2, 5.7, "Cliquez sur « Activer » sous la moto que vous utilisez actuellement.")],
		},
		{
			image: "web-2212",
			title: "Le carnet de route",
			pins: [pin(4, 50, 70.7, 16.4, 8.5, "Sur la ligne de la balade, ouvrez « Moto du trajet » et choisissez la moto utilisée.")],
		},
	],
	"web-entretien": [
		{
			image: "web-2201",
			title: "Le bouton sous chaque moto",
			pins: [pin(1, 17.3, 52, 8.5, 5.6, "Après avoir repéré la bonne moto, cliquez sur « Entretien ».")],
		},
		{
			image: "web-2207",
			title: "Le carnet d’entretien de la moto",
			pins: [pin(2, 29.3, 50.7, 13.7, 7.1, "Pour un travail déjà réalisé, cliquez sur « Ajouter une intervention »."), pin(4, 17, 50.7, 12.5, 7.1, "Pour recevoir un rappel, cliquez sur « Planifier un entretien ».")],
		},
	],
	"web-badges": [
		{
			image: "web-2201",
			title: "L’onglet de la carte dans Mon espace moto",
			pins: [pin(1, 30.1, 22.5, 9.1, 5.7, "En haut de votre espace, choisissez « Carte et badges ».")],
		},
		{
			image: "web-2214",
			title: "Les découvertes sous la carte",
			pins: [pin(2, 17, 81.5, 80, 9.5, "Cliquez sur « Pays », « Départements » ou « Cols » pour ouvrir le détail."), pin(3, 83.2, 91.9, 13.7, 5.6, "À droite de « Mes badges », choisissez « Obtenus » ou « À débloquer ».")],
		},
	],
	"web-alertes": [
		{
			image: "web-1501",
			title: "La boîte de notifications",
			pins: [pin(1, 15.5, 10.4, 13.3, 6.8, "Cliquez sur « Non lues » pour retrouver les messages que vous n’avez pas encore ouverts."), pin(2, 88.3, 10.1, 10.5, 7.1, "Cliquez sur « Préférences » pour choisir les alertes à recevoir.")],
		},
		{
			image: "web-1502",
			title: "Les options des alertes Android",
			pins: [pin(3, 70.7, 28.1, 14.2, 5.6, "Pour éviter les alertes pendant la nuit, cochez « Heures silencieuses » puis réglez les horaires."), pin(4, 17, 55.1, 8.5, 6.8, "Cliquez sur « Enregistrer » pour appliquer vos choix.")],
		},
	],
};
