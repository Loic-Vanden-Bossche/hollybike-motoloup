import type {
	GuidePin, GuideView,
} from "./model";

// Flutter demo captures from projection-mobile and presentation-client.
// Keep the chapter and take IDs so future updates can locate the source.
const pin = (...values: GuidePin) => values;

export const memberViews: Record<string, GuideView[]> = {
	rejoindre: [
		{
			image: "club-02-01-clair",
			title: "Vous avez reçu une invitation",
			pins: [pin(2, 11.5, 68.9, 76.9, 6.2, "Touchez « J’ai une invitation », sous « Se connecter ».")],
		},
		{
			image: "club-02-04-qr",
			title: "Avec un code ou un lien",
			pins: [pin(2, 13.8, 39.8, 72.3, 6.2, "Pour un code imprimé, touchez « Scanner un QR code ». Si le club a envoyé un lien, collez-le dans la case du dessous.")],
		},
		{
			image: "club-03-a02",
			title: "Les sorties du club",
			pins: [pin(5, 34.2, 6.6, 31.5, 6, "Une fois connecté, touchez « Club » en haut de l’agenda.")],
		},
	],
	acces: [
		{
			image: "club-02-01-clair",
			title: "Retrouver votre compte",
			pins: [pin(1, 11.2, 32.1, 77.3, 6.9, "Entrez la même adresse e-mail que lors de votre inscription.")],
		},
		{
			image: "acces-refus",
			title: "Vérifier ses identifiants",
			pins: [pin(2, 12, 28.5, 76, 6, "Le message reste au-dessus de l’adresse. Corrigez la saisie ou touchez « Mot de passe oublié ? ».")],
		},
		{
			image: "club-02-07-recuperer",
			title: "Recevoir un nouveau lien",
			pins: [pin(3, 66, 62.5, 25.6, 7, "Vérifiez votre adresse, puis touchez « Envoyer ». Ouvrez ensuite votre boîte mail.")],
		},
		{
			image: "acces-envoi",
			title: "Après la demande de réinitialisation",
			pins: [pin(4, 12, 26, 76, 10.8, "Vérifiez votre boîte mail et ouvrez le dernier lien reçu.")],
		},
		{
			image: "acces-indisponible",
			title: "Quand le club ne peut pas envoyer de lien",
			pins: [pin(5, 9.5, 37.2, 81, 8.6, "Si la réinitialisation est indisponible sur ce serveur, contactez un administrateur du club.")],
		},
	],
	reperes: [
		{
			image: "club-03-a02",
			title: "Dans la barre du bas",
			pins: [pin(1, 4.2, 92, 29.6, 6.9, "« Sorties » ouvre votre agenda."), pin(2, 35.4, 92, 29.2, 6.9, "« Explorer » permet de chercher une personne, une sortie ou un outil.")],
		},
		{
			image: "explorer-reprise",
			title: "Relancer la recherche des profils",
			pins: [pin(3, 4.1, 21.9, 91.8, 8.4, "Touchez « Réessayer ». L’accès à « Garage et entretien » reste disponible.")],
		},
		{
			image: "club-03-a03",
			title: "Votre espace et vos messages",
			pins: [pin(4, 66.2, 92, 29.2, 6.9, "Touchez « Profil » en bas à droite pour retrouver votre carnet."), pin(5, 83.8, 0.4, 11.9, 5.3, "La cloche en haut à droite ouvre les notifications.")],
		},
	],
	"outils-android": [
		{
			image: "explorer-outils-voyage",
			title: "Les deux accès directs dans Explorer",
			pins: [pin(1, 4, 51.2, 92, 13.6, "Ouvrez le calendrier de la saison ou le découpage de la trace.")],
		},
		{
			image: "audit-reprise-sombre",
			title: "Réessayer après une coupure",
			pins: [pin(3, 28, 41.5, 44, 9.2, "Relancez le chargement de la saison.")],
		},
		{
			image: "audit-saisie",
			title: "Revenir à la dépense sans perdre le montant",
			pins: [pin(4, 6, 86.3, 88, 5.7, "Le montant et les choix du formulaire sont conservés.")],
		},
	],
	profil: [
		{
			image: "club-02-i00",
			title: "Votre profil",
			pins: [pin(1, 27.4, 33.1, 45.1, 5.7, "Touchez « Modifier le profil » sous le nom de votre club.")],
		},
		{
			image: "club-02-h01",
			title: "Remplacer le casque par votre portrait",
			pins: [pin(2, 30.5, 19.1, 41, 4.5, "Touchez « Changer la photo » à côté du casque."), pin(3, 4, 66.6, 92, 6.6, "Dans « Compte et sécurité », touchez « Changer le mot de passe ».")],
		},
		{
			image: "club-02-i01",
			title: "Régler l’apparence et les alertes",
			pins: [pin(4, 6.4, 43.8, 87.2, 6.6, "Après avoir touché la roue dentée de votre profil, choisissez « Clair », « Sombre » ou « Système » dans cette barre.")],
		},
		{
			image: "profil-tri",
			title: "Changer l’ordre des trajets",
			pins: [pin(5, 6.5, 75.4, 87, 7, "Touchez « Distance décroissante » pour commencer par les plus longs trajets.")],
		},
	],
	comptes: [
		{
			image: "club-02-i00",
			title: "Ouvrir les réglages",
			pins: [pin(2, 83.6, 8.6, 12.3, 5.7, "Dans « Profil », touchez la roue dentée en haut à droite.")],
		},
		{
			image: "profil-indisponible",
			title: "Accéder aux comptes si le profil ne se charge pas",
			pins: [pin(2, 4.1, 61.5, 91.8, 5.7, "Touchez « Réglages et comptes » pour accéder à vos comptes enregistrés.")],
		},
		{
			image: "club-02-i05",
			title: "Changer de compte",
			pins: [pin(2, 6.4, 16.1, 87.2, 10.3, "La carte du haut indique le compte en cours. Ici, c’est celui de Camille."), pin(3, 6.4, 75.4, 87.2, 8.2, "Pour utiliser un autre compte enregistré, touchez son nom. Ici, celui de Noémie.")],
		},
		{
			image: "club-02-i01",
			title: "Ajouter ou quitter un compte",
			pins: [pin(3, 6.4, 83.6, 87.2, 5.9, "Si le compte voulu ne figure pas dans la liste, touchez « Ajouter un compte »."), pin(4, 28.1, 90.3, 43.8, 5.7, "Pour quitter le compte actif, touchez « Se déconnecter ».")],
		},
	],
	alertes: [
		{
			image: "club-03-a02",
			title: "Depuis l’agenda",
			pins: [pin(1, 83.8, 0.4, 11.9, 5.3, "Touchez la cloche en haut de l’écran.")],
		},
		{
			image: "club-15-a05",
			title: "Dans vos notifications",
			pins: [pin(1, 42.7, 7.3, 40.8, 6.6, "« À lire » affiche seulement les nouveautés. Touchez « Toutes » pour revoir un message."), pin(3, 85.8, 0.7, 12.3, 5, "Les deux curseurs en haut à droite ouvrent « Mes alertes ».")],
		},
		{
			image: "notifications-suite",
			title: "Reprendre la lecture de la liste",
			pins: [pin(2, 4.1, 85.8, 91.8, 10.4, "Touchez « Réessayer » pour charger les messages précédents sans quitter « À lire ».")],
		},
		{
			image: "club-15-a02",
			title: "Choisir les alertes du club",
			pins: [pin(4, 75.9, 39.1, 16.4, 41.2, "Les interrupteurs de « Mes sorties » permettent de choisir chaque type d’alerte.")],
		},
		{
			image: "alertes-silence",
			title: "Couper les alertes pendant la nuit",
			pins: [pin(5, 8.2, 63.3, 83.6, 5.7, "Réglez les heures de début et de fin, ici de 22 h à 8 h le lendemain. Touchez « Enregistrer » en bas de l’écran.")],
		},
	],
	agenda: [
		{
			image: "club-03-a02",
			title: "Choisir une date",
			pins: [pin(1, 34.2, 6.6, 31.5, 6, "Touchez « Club », puis le nom de la sortie dans la liste.")],
		},
		{
			image: "agenda-actualiser",
			title: "Actualiser les sorties déjà affichées",
			pins: [pin(2, 4.1, 14.3, 91.8, 8, "Vérifiez à nouveau les dates en touchant « Réessayer ».")],
		},
		{
			image: "agenda-suite",
			title: "Afficher les sorties suivantes",
			pins: [pin(3, 4.1, 80.6, 91.8, 8, "Touchez « Réessayer » en bas de la liste pour obtenir les dates suivantes.")],
		},
		{
			image: "club-03-xfiche",
			title: "Vérifier le rendez-vous",
			pins: [pin(4, 4.6, 52.6, 90.4, 10.1, "Cherchez la date et le lieu dans « Avant le départ ». Ici, le lieu reste à préciser.")],
		},
		{
			image: "club-07-a02",
			title: "Choisir votre place",
			pins: [pin(5, 5.8, 82, 88.5, 7.9, "Sélectionnez « Avec ma moto » pour conduire. Pour être passager, touchez le nom d’un pilote.")],
		},
		{
			image: "club-03-a01",
			title: "Dans « Mes sorties »",
			pins: [pin(6, 50.4, 33, 20.4, 3.9, "La mention « Inscrit » apparaît près de l’heure de départ.")],
		},
	],
	passager: [
		{
			image: "club-07-c005",
			title: "Vous avez une place libre",
			pins: [pin(1, 76.9, 30, 15.8, 5.4, "Après l’inscription, touchez l’interrupteur « Proposer ma selle » pour accueillir un passager.")],
		},
		{
			image: "club-07-a02",
			title: "Vous cherchez une selle",
			pins: [pin(2, 5.8, 90.1, 88.5, 8, "Touchez la ligne portant le nom du pilote. Dans cet exemple, c’est « Avec Anouk ».")],
		},
		{
			image: "club-07-a03",
			title: "Vérifier votre choix",
			pins: [pin(3, 6.2, 34.9, 87.7, 7.2, "Vérifiez le nom du pilote juste au-dessus, puis touchez « Rejoindre comme passager ».")],
		},
		{
			image: "club-14-a01",
			title: "L’équipage dans le groupe",
			pins: [pin(4, 4.2, 71.2, 91.2, 16.9, "Le nom de l’autre personne apparaît sous le vôtre. Ici, Alexis et Léna roulent ensemble.")],
		},
	],
	attente: [
		{
			image: "club-07-a01",
			title: "Quand la sortie est complète",
			pins: [pin(1, 6.2, 38.4, 87.7, 7, "Après avoir vérifié votre choix, touchez « Rejoindre la liste d’attente ».")],
		},
		{
			image: "club-07-b01",
			title: "Tant que vous attendez",
			pins: [pin(2, 6.5, 10.5, 84.6, 4.9, "Votre rang apparaît en haut. Touchez la flèche ronde pour l’actualiser.")],
		},
		{
			image: "club-07-b02",
			title: "Lorsqu’une place se libère",
			pins: [pin(3, 6.5, 31.1, 86.9, 10.5, "Vérifiez la date limite. Si la place vous convient, touchez « Confirmer ma place ».")],
		},
	],
	vote: [
		{
			image: "club-05-b02",
			title: "Ouvrir votre bulletin",
			pins: [pin(1, 2.7, 19.9, 94.6, 7.2, "Touchez « Donner mes disponibilités » pour afficher les choix possibles.")],
		},
		{
			image: "club-05-b03",
			title: "Vos dates et votre budget",
			pins: [pin(2, 4.1, 64.1, 91.8, 12.9, "Cochez chaque date possible sous le nom du lieu. Faites de même pour les autres destinations."), pin(3, 8.2, 26.5, 83.6, 6.5, "Indiquez ici votre budget maximal par personne ou laissez cette case vide.")],
		},
		{
			image: "club-vote",
			title: "Confirmer vos choix",
			pins: [pin(4, 4.1, 72.7, 91.8, 25.5, "Choisissez si vous souhaitez une alerte, vérifiez le compteur puis touchez « Enregistrer mon vote ».")],
		},
		{
			image: "sondage-reessayer",
			title: "Rouvrir un sondage après une coupure",
			pins: [pin(6, 8.2, 51.9, 83.6, 5.6, "Si le sondage ne s’ouvre pas, touchez « Réessayer » sous son titre.")],
		},
	],
	groupe: [
		{
			image: "club-14-a01",
			title: "Lire la liste du groupe",
			pins: [pin(1, 4.2, 62.3, 91.2, 9.1, "Repérez la ligne « Moi » pour connaître votre rôle. Ici, Camille ouvre la route.")],
		},
		{
			image: "club-14-a04",
			title: "À l’heure ou en retard",
			pins: [pin(2, 5.8, 63.9, 88.5, 6.9, "Sur place, touchez ce bouton. En cas de retard, choisissez plutôt la durée en dessous, puis confirmez l’heure d’arrivée.")],
		},
		{
			image: "club-14-b01",
			title: "Suivre le groupe pendant une pause",
			pins: [pin(3, 81.2, 31.8, 13.1, 5.7, "Pour corriger votre présence, ouvrez le petit crayon près de « Présence confirmée »."), pin(4, 62.3, 40, 34.6, 4.8, "Touchez « Mon rythme » pour afficher uniquement les personnes qui roulent à votre allure.")],
		},
	],
	photos: [
		{
			image: "club-17-a05",
			title: "Vos photos de cette sortie",
			pins: [pin(1, 49.2, 37.9, 46.9, 5.3, "Dans « Souvenirs », ouvrez « Les miennes » pour retrouver vos photos."), pin(2, 4.5, 69.5, 91, 14.5, "Ici, tout le club peut voir l’album. Touchez « Inscrits uniquement » pour le réserver aux participants.")],
		},
		{
			image: "club-17-a04",
			title: "Avant l’envoi",
			pins: [pin(2, 4.6, 62.3, 90.8, 8.5, "Choisissez « Inscrits uniquement » pour limiter l’accès à votre album. Ici, la case du lieu et de la date est aussi décochée."), pin(3, 3.8, 89.2, 92.3, 7.8, "Vérifiez la sélection et touchez le bouton en bas de l’écran pour envoyer la photo.")],
		},
		{
			image: "club-17-b02",
			title: "Vérifier qui peut voir l’album",
			pins: [pin(4, 81.2, 1, 14.2, 6.7, "Touchez les deux curseurs pour vérifier ou modifier la visibilité de toutes vos photos de cette sortie.")],
		},
	],
	souvenirs: [
		{
			image: "club-03-a03",
			title: "Revenir à une ancienne sortie",
			pins: [pin(1, 63.8, 6.7, 31.2, 6.2, "Ouvrez « Archives », puis choisissez la sortie à revoir.")],
		},
		{
			image: "club-17-d02",
			title: "Revivre un passage",
			pins: [pin(2, 3.5, 66.6, 93.1, 7.3, "Dans les détails d’une photo située sur la carte, ce bouton ouvre le parcours à cet endroit.")],
		},
		{
			image: "club-20-g01",
			title: "Après la sortie",
			pins: [pin(3, 50, 64.6, 46.2, 8.3, "Dans « Groupe », touchez « Film souvenir » pour ouvrir le lecteur.")],
		},
		{
			image: "club-19-a03",
			title: "Lire le film",
			pins: [pin(3, 6.9, 84.2, 65.8, 5.2, "Touchez le triangle pour démarrer. Déplacez le point de la barre pour retrouver un moment.")],
		},
	],
	frais: [
		{
			image: "club-20-g01",
			title: "Votre bilan dans « Groupe »",
			pins: [pin(1, 3.8, 73.6, 92.3, 7, "Touchez « Mes remboursements » pour voir les montants qui vous concernent.")],
		},
		{
			image: "club-21-a04",
			title: "Qui doit vous rembourser ?",
			pins: [pin(2, 8, 31.7, 42, 6.4, "Ici, vous avez avancé 10,01 € et votre part est de 3,34 €."), pin(3, 7.3, 46, 85, 11.6, "Dans cet exemple, Thomas vous doit 3,34 €. « Copier le montant » ne déclenche aucun virement.")],
		},
	],
	signaler: [
		{
			image: "club-17-d01",
			title: "Ouvrir les détails d’une photo",
			pins: [pin(1, 87.7, 3.6, 11.2, 5.3, "Touchez le « i » entouré en haut à droite de la photo.")],
		},
		{
			image: "club-17-d02",
			title: "Trouver le signalement",
			pins: [pin(2, 72.7, 41, 11.9, 5.5, "Touchez le petit drapeau à côté de « Détails de la photo » pour accéder au signalement.")],
		},
	],
	creer: [
		{
			image: "club-03-a02",
			title: "Partir de l’agenda",
			pins: [pin(1, 58.5, 0.2, 23.8, 5.7, "Touchez « + Créer ». Si vous êtes dans « Archives », revenez d’abord à « Club ».")],
		},
		{
			image: "club-06-a02",
			title: "Préparer la fiche",
			pins: [pin(2, 6.5, 71.8, 86.9, 7.6, "Touchez la date puis l’heure pour les ajuster."), pin(3, 5.8, 80.3, 88.5, 7.3, "Enregistrez le brouillon pour pouvoir compléter la sortie avant de la publier.")],
		},
		{
			image: "club-06-c01",
			title: "Dernière vérification",
			pins: [pin(4, 4.6, 92, 90.8, 7.5, "Relisez le rendez-vous, les places, le parcours et le budget. Touchez « Publier » quand tout est prêt.")],
		},
	],
	sondage: [
		{
			image: "club-06-a01",
			title: "Si la date reste à décider",
			pins: [pin(1, 6.5, 87.9, 86.9, 10.1, "Touchez « Sonder le club » sous le bouton d’enregistrement du brouillon.")],
		},
		{
			image: "club-05-a04",
			title: "Préparer les possibilités",
			pins: [pin(2, 4.2, 53.8, 91.2, 7.3, "Ajoutez une date, puis une destination dans la rubrique juste en dessous."), pin(3, 2.7, 91.6, 94.6, 7.5, "Relisez les dates, les lieux et les prix avant de lancer le sondage.")],
		},
		{
			image: "club-05-c01",
			title: "Comparer les réponses",
			pins: [pin(4, 6.9, 51.7, 86.2, 7.2, "Pour choisir la proposition recommandée, touchez « Créer la sortie ». Vous pourrez encore relire votre choix.")],
		},
	],
	etapes: [
		{
			image: "club-08-a01",
			title: "Depuis le récapitulatif",
			pins: [pin(1, 6.2, 84.7, 87.7, 7.5, "Dans « Parcours », touchez « Ajouter une étape ».")],
		},
		{
			image: "club-08-a02",
			title: "Choisir un fichier",
			pins: [pin(2, 6.2, 87.9, 87.7, 9.9, "Pour utiliser un fichier GPX reçu sur votre téléphone, touchez « Importer » tout en bas.")],
		},
		{
			image: "club-08-b01",
			title: "Vérifier le sens du trajet",
			pins: [pin(3, 5.4, 51.5, 89.2, 23.6, "Le cercle indique le départ, le drapeau l’arrivée. Si le tracé convient, touchez « Ajouter à la sortie ».")],
		},
		{
			image: "club-08-g02",
			title: "Changer l’étape à suivre",
			pins: [pin(4, 26.5, 65.5, 71, 5.9, "Dans le menu des trois points de l’étape, touchez « Définir comme actuelle ».")],
		},
		{
			image: "etapes-nom",
			title: "Renommer le tronçon",
			pins: [pin(5, 7, 83.5, 86, 7, "Indiquez le nouveau nom, puis touchez « Valider ».")],
		},
		{
			image: "etapes-retrait",
			title: "Vérifier le nom avant le retrait",
			pins: [pin(6, 9.5, 45.5, 81, 8, "Relisez le nom de l’étape. En cas de doute, touchez « Annuler ».")],
		},
	],
	capacite: [
		{
			image: "club-07-c005",
			title: "Ouvrir les inscriptions",
			pins: [pin(1, 3.5, 43.1, 93.1, 6.6, "Touchez « Gérer les inscriptions ». Le nombre indique combien de demandes sont en attente.")],
		},
		{
			image: "club-07-c02",
			title: "Fixer les limites",
			pins: [pin(2, 6.9, 35.6, 86.2, 8.2, "Saisissez les deux limites séparément. Ici, il y a de la place pour 16 personnes et 12 motos.")],
		},
		{
			image: "club-07-c04",
			title: "Gérer les demandes",
			pins: [pin(3, 7.7, 91.3, 45.4, 5.1, "Utilisez « Donner la priorité » sur la ligne de la bonne personne."), pin(4, 7.7, 67.4, 31.9, 5.1, "Pour une place déjà réservée, « Prolonger » accorde plus de temps pour répondre.")],
		},
	],
	coorganisateur: [
		{
			image: "club-07-d01",
			title: "Retrouver une personne dans les inscrits",
			pins: [pin(1, 3.8, 88, 92.4, 6.4, "Pour inscrire quelqu’un du club, touchez « Ajouter des membres »."), pin(2, 76.2, 36.3, 10.8, 5.3, "Vérifiez le nom puis touchez les trois points de sa ligne pour modifier ses droits.")],
		},
		{
			image: "club-04-b01",
			title: "Partager l’organisation",
			pins: [pin(2, 26.5, 35.3, 71.2, 6.9, "Touchez « Nommer organisateur de la sortie », puis vérifiez le nom avant de confirmer."), pin(4, 26.5, 42.3, 71.2, 5.9, "« Retirer de la sortie » désinscrit la personne. Pour lui laisser sa place, ne choisissez pas cette option.")],
		},
	],
	encadrement: [
		{
			image: "club-14-a01",
			title: "Choisir un membre",
			pins: [pin(1, 3.8, 88.3, 92.3, 8.5, "Touchez le nom de la personne à modifier. Ici, Marine est serre-file.")],
		},
		{
			image: "club-14-a02",
			title: "Choisir le rôle de chacun",
			pins: [pin(2, 24.6, 34.6, 25.4, 6, "Pour une personne qui monte avec un pilote, choisissez « Passager »."), pin(3, 5.4, 70.5, 76.2, 6.2, "Pour un pilote, choisissez son rythme puis son rôle. Touchez « Enregistrer » pour valider.")],
		},
		{
			image: "club-14-a015",
			title: "Repérer les retards",
			pins: [pin(4, 5, 59.3, 90.8, 13.8, "L’heure prévue d’une personne en retard apparaît sous son nom.")],
		},
	],
	depenses: [
		{
			image: "club-21-a03",
			title: "Saisir une dépense",
			pins: [pin(1, 4.2, 18.1, 91.5, 8.5, "Indiquez le prix total payé pour le groupe."), pin(2, 3.8, 49.8, 35.8, 5.7, "Pour diviser le montant entre les personnes choisies, touchez « Parts égales ».")],
		},
		{
			image: "club-21-b03",
			title: "Si les parts sont différentes",
			pins: [pin(3, 3.8, 38, 92.3, 42, "En mode « Sur mesure », saisissez la part de chaque personne sous son nom."), pin(4, 2.7, 92, 94.6, 7.5, "Quand le montant est entièrement réparti, touchez « Enregistrer ».")],
		},
		{
			image: "club-21-a06",
			title: "Conserver le reçu",
			pins: [pin(5, 15.8, 85.5, 81.2, 6.8, "Dans le menu des trois points de la dépense, choisissez « Ajouter un justificatif ».")],
		},
	],
	fin: [
		{
			image: "club-06-d02",
			title: "Corriger la fiche ou finir votre trajet",
			pins: [pin(1, 30.4, 10.8, 67.3, 5.7, "Dans le menu des trois points, « Modifier la sortie » permet de corriger les informations."), pin(3, 6.2, 39.3, 87.7, 6.6, "Pour arrêter seulement votre enregistrement, touchez « Terminer mon trajet ».")],
		},
		{
			image: "club-06-d03",
			title: "Avant de clôturer pour tous",
			pins: [pin(4, 10.8, 45.5, 78.5, 7.1, "Ici, un trajet est encore en cours. Touchez « Annuler » et vérifiez avec le groupe avant de clôturer.")],
		},
	],
};
