import type {
	Article, GuideView,
} from "./model";

export const memberClubTopics: Article[] = [
	{
		id: "decouverte-mobile",
		section: "organiser",
		title: "Inviter quelqu’un pour une seule sortie",
		intro: "Un pass découverte permet de lire le programme depuis un navigateur. Les photos et les positions des membres restent privées.",
		platform: "android",
		audience: "organisateur",
		steps: [
			"Dans la sortie, ouvrez **Groupe**, puis **Inscrits** et **Demandes**. Vérifiez le nom de la balade et les places restantes.",
			"Dans **Invitation ponctuelle**, choisissez **Créer un lien**. Indiquez les **Règles de la sortie** et touchez **Créer le lien**. Utilisez **Partager le lien** pour inviter la personne.",
			"Quand sa demande arrive, choisissez **Accepter** ou **Refuser**. Une acceptation prend une place. La personne peut consulter la décision avec son lien privé.",
			"Pour retirer un accès donné, utilisez **Révoquer**, puis **Révoquer le pass**. Le titulaire perd son accès et la place est libérée.",
		],
		tip: "Fermer le lien empêche les nouvelles demandes. Pour retirer un accès existant, ouvrez la demande de la personne concernée.",
		keywords: "accueillir invité pass essai découverte places",
		related: ["attente", "web-invitation"],
	},
	{
		id: "selection-mobile",
		section: "club",
		title: "Trouver une balade à mon niveau et créer une alerte",
		intro: "Choisissez votre pratique et le temps dont vous disposez. Vous pouvez aussi fixer des limites d’effort et de difficulté technique.",
		platform: "android",
		audience: "membre",
		steps: [
			"Ouvrez **Filtres de sorties**, puis **Choisir mes critères** ou **Modifier les filtres**. Sélectionnez vos pratiques et vos jours disponibles. Réglez **Début** et **Fin** en heure de Paris ou laissez ces champs sur **Libre**.",
			"Si besoin, indiquez une durée ou un dénivelé maximum. Dans **Eau (km)**, limitez la distance entre deux points d’eau. Touchez **Effort** ou **Technicité** pour choisir un niveau. Touchez **Voir les sorties**. Si la liste est vide, retirez un critère ou touchez **Effacer les filtres**. Votre alerte reste active.",
			"Sous chaque titre, lisez les critères vérifiés. Si une information manque, ouvrez la sortie et vérifiez ce point auprès du club.",
			"Touchez **Créer une alerte**. Relisez les critères et choisissez **Activer l’alerte**. Vous serez prévenu une fois par sortie quand une place est disponible et que tous vos critères sont vérifiés.",
		],
		tip: "Votre sélection est privée. La nouvelle alerte remplace la précédente. Pour l’arrêter, ouvrez **Mon alerte** et touchez **Se désabonner**.",
		keywords: "filtres sortie vélo moto durée disponibilité effort horaire",
		related: ["vote", "agenda-mobile"],
	},
	{
		id: "binomes-mobile",
		section: "club",
		title: "Trouver une selle ou demander un accueil au départ",
		intro: "Une place de passager se confirme à deux. Pour une première sortie, un bénévole peut aussi vous retrouver au départ.",
		platform: "android",
		audience: "membre",
		steps: [
			"Pour une sortie moto, ouvrez **Groupe**, **Places**, puis **Bourse aux selles**. Avant de vous inscrire, utilisez **Chercher une selle**. Si vous êtes pilote inscrit, fermez d’abord les inscriptions directes sur votre selle puis touchez **Proposer une selle**.",
			"Dans **Secteur de départ**, indiquez une commune sans adresse précise. Réglez **Aller** et, si nécessaire, **Retour**. Pour un aller simple, désactivez **Retour ensemble**. Touchez **Publier mon annonce**. Pour une annonce compatible, choisissez **Échanger en privé**. Convenez du lieu dans les messages du binôme.",
			"Le pilote choisit **Donner mon accord**. Le passager touche ensuite **Confirmer le binôme**. Attendez la mention **Binôme confirmé** avant de compter sur cette place.",
			"Pour votre première sortie confirmée, ouvrez **Avant le départ** et choisissez **Demander un accueil**. Quand un bénévole répond, lisez le lieu et l’heure convenus sous **Mon référent**.",
			"Utilisez **Changer de référent** ou **Continuer seul** si nécessaire. Un bénévole indisponible peut **Proposer un relais**. Vous restez inscrit à la sortie.",
		],
		related: ["attente", "groupe"],
	},
	{
		id: "rallye-mobile",
		section: "club",
		title: "Valider les étapes du rallye découverte",
		intro: "L’équipe marque des points pour ses découvertes et son entraide. La vitesse n’intervient pas.",
		platform: "android",
		audience: "membre",
		steps: [
			"Ouvrez **Programme**, puis **Rallye**. Touchez **Choisir mon équipe** avant le premier pointage. Rejoignez une équipe de la liste ou saisissez un nom et touchez **Choisir ce nom**.",
			"Lisez l’indice de la prochaine étape. À l’arrêt, touchez **Valider le passage**. Touchez **Scanner le code QR** ou saisissez les dix caractères du poste et touchez **Valider le code**.",
			"Sans réseau, vérifiez la mention **Sur ce téléphone**. Au retour du réseau, actualisez la fiche et touchez **Envoyer le passage**.",
			"Attendez **Passage reçu** pour lire le nouvel indice. Si deux membres envoient le même code, le passage ne compte qu’une fois pour leur équipe.",
		],
		related: ["groupe", "agenda-mobile"],
	},
	{
		id: "agenda-mobile",
		section: "club",
		title: "Synchroniser mes inscriptions et vérifier mon adhésion",
		intro: "Un abonnement à l’agenda suit les reports et annulations. Pour ajouter une seule balade, choisissez **Ajouter au calendrier** sur sa fiche.",
		platform: "android",
		audience: "membre",
		steps: [
			"Dans l’agenda du club, ouvrez **Mes inscriptions**. Vérifiez le nom du calendrier et l’aperçu des prochains rendez-vous.",
			"Touchez **S’abonner** puis **Copier le lien privé**. Dans votre application d’agenda, choisissez l’abonnement à un calendrier par adresse et collez le lien. Gardez-le pour vous.",
			"Pour couper l’accès, retrouvez les **Abonnements actifs** dans **Synchroniser mon agenda** et touchez **Révoquer le lien**. Supprimez aussi le calendrier de votre application d’agenda si vous voulez effacer sa copie.",
			"Dans les réglages du profil, ouvrez **Mon adhésion**. Utilisez les flèches pour changer de saison, vérifier votre échéance et vos sections ou modifier **Recevoir les relances**.",
		],
		tip: "Votre agenda choisit quand se mettre à jour. Pour un changement urgent, vérifiez les alertes du club. Une adhésion échue laisse votre compte et votre carnet accessibles.",
		related: ["agenda", "alertes"],
	},
];

const pin = (...values: GuideView["pins"][number]) => values;
export const memberClubViews: Record<string, GuideView[]> = {
	"decouverte-mobile": [
		{
			image: "club-demandes",
			title: "Deux demandes pour la dernière place",
			pins: [pin(1, 4, 8, 92, 25, "Lisez le nombre de places au-dessus de la liste."), pin(3, 7, 40, 47, 15, "Vérifiez le prénom avant de répondre.")],
		},
	],
	"selection-mobile": [
		{
			image: "club-filtres",
			title: "Une sortie gravel le dimanche, en deux heures maximum",
			pins: [pin(1, 4, 8, 92, 19, "Choisissez la pratique qui vous intéresse."), pin(2, 4, 92, 92, 6, "Appliquez ces critères pour afficher la liste.")],
		},
		{
			image: "club-selection",
			title: "Une précision reste à demander au club",
			pins: [pin(3, 6, 54, 87, 6, "Lisez la mention à côté du nombre de critères vérifiés."), pin(4, 25, 32, 50, 7, "Lisez le résumé avant d’activer l’alerte.")],
		},
	],
	"binomes-mobile": [
		{
			image: "club-selle",
			title: "Le pilote a donné son accord",
			pins: [pin(2, 4, 39, 92, 20, "Cet échange est privé."), pin(3, 7, 30, 86, 7, "Confirmez si les horaires vous conviennent.")],
		},
		{
			image: "club-accueil",
			title: "Le lieu et l’heure proposés par Sarah",
			pins: [pin(4, 4, 8, 92, 21, "Retrouvez ici le rendez-vous."), pin(5, 4, 51, 92, 13, "Choisissez une autre personne ou continuez seul.")],
		},
	],
	"rallye-mobile": [
		{
			image: "club-rallye",
			title: "Le passage au pont reste à envoyer",
			pins: [pin(1, 4, 8, 92, 19, "Vérifiez votre équipe et sa progression."), pin(3, 7, 59, 86, 7, "Envoyez le code conservé sur ce téléphone.")],
		},
	],
	"agenda-mobile": [
		{
			image: "club-agenda",
			title: "Les trois prochains rendez-vous",
			pins: [pin(1, 6, 47, 88, 22, "Vérifiez les dates proposées."), pin(2, 7, 70, 86, 7, "Créez un lien personnel à copier immédiatement.")],
		},
		{
			image: "club-adhesion",
			title: "Sections et relances pour la saison choisie",
			pins: [pin(4, 4, 45, 92, 17, "Ce réglage vous permet d’accepter ou de refuser les relances.")],
		},
	],
};
