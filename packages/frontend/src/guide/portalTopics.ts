import type {
	Article, GuideView,
} from "./model";

export const portalTopics: Article[] = [
	{
		id: "web-rejoindre",
		section: "debut",
		title: "Utiliser une invitation dans mon navigateur",
		intro: "Sur iPhone, Android ou ordinateur, vous pouvez créer un compte et réserver votre place depuis le site du club.",
		platform: "web",
		audience: "tous",
		steps: [
			"Ouvrez le lien du club ou scannez son code QR. Vérifiez le nom du club et le rôle proposé sous **Adhésion au club**. Si vous voyez **Pass découverte**, suivez la fiche consacrée aux invités.",
			"Pour un nouveau compte, choisissez **Rejoindre le club**. Renseignez votre nom d’utilisateur, votre adresse e-mail et votre mot de passe. Lisez et acceptez les conditions avant de valider.",
			"Si vous êtes déjà membre, choisissez **J’ai déjà un compte**. Si un autre compte est ouvert, choisissez **Changer de compte** pour vous identifier avec le bon profil.",
			"Si l’invitation désigne une sortie, vérifiez sa date et inscrivez-vous sur sa fiche. Sinon, ouvrez **Mes balades** dans le menu du site.",
		],
		tip: "Le lien a expiré ? Choisissez **Copier la demande** et collez le texte dans un message à la personne qui vous a invité.",
		keywords: "iPhone invitation navigateur sans application compte rôle QR code",
		related: [
			"pass-decouverte",
			"web-inscription",
			"web-mot-de-passe",
		],
	},
	{
		id: "pass-decouverte",
		section: "debut",
		title: "Demander un pass découverte pour une sortie",
		intro: "Le pass vous permet de participer à une seule sortie sans installer HollyBike ni créer de compte. Le responsable doit d’abord accepter votre demande.",
		platform: "web",
		audience: "tous",
		steps: [
			"Ouvrez le lien reçu. Vérifiez le nom du club, les horaires, l’activité et les **Règles de la sortie**.",
			"Indiquez votre nom et votre adresse e-mail. Cliquez sur **Demander une place** pour les transmettre au responsable.",
			"Choisissez **Copier mon lien privé** et conservez-le dans une note personnelle. Toute personne disposant de ce lien peut consulter votre pass.",
			"Rouvrez ce lien et choisissez **Actualiser**. Attendez la mention **Place confirmée** avant de compter sur votre inscription. Le programme reste accessible jusqu’à la fin de la sortie.",
		],
		tip: "En cas d’empêchement, choisissez **Retirer ma demande**. Si le pass est refusé, révoqué ou expiré, contactez le club pour obtenir une nouvelle invitation.",
		keywords: "pass invité ponctuel iPhone essayer avant adhésion",
		related: ["web-retour", "web-rejoindre"],
	},
	{
		id: "web-retour",
		section: "club",
		title: "Donner mon avis après un essai et demander à adhérer",
		intro: "Conservez le lien privé de votre pass. La rubrique Mon retour reste accessible pendant les 30 jours suivant la sortie.",
		audience: "tous",
		platform: "web",
		steps: [
			"Après la sortie, rouvrez votre pass et lisez **Mon retour**. Rédigez votre avis. Cochez **Le club peut me recontacter** uniquement si vous le souhaitez.",
			"Choisissez **Envoyer mon retour privé**. Pour une autre balade d’essai, ouvrez **Voir une autre date** et choisissez une sortie ouverte aux invités.",
			"Pour rejoindre le club, choisissez **Demander à adhérer** puis confirmez. Si l’option manque, demandez au responsable de pointer votre présence.",
			"Après accord du bureau, revenez sur le pass. Connectez-vous avec la même adresse e-mail et choisissez **Rattacher à** suivi de votre nom et du club. Si vous n’avez pas de compte, choisissez **Créer mon profil**.",
		],
		tip: "Après le rattachement, ouvrez votre espace membre. Votre participation est conservée et le lien du pass cesse de fonctionner.",
		related: ["pass-decouverte", "web-adhesion"],
	},
	{
		id: "web-demandes",
		section: "organiser",
		title: "Ouvrir les demandes de pass et valider un invité",
		intro: "Le responsable contrôle les demandes une par une. Chaque pass accepté occupe une place. Les invités ne voient ni l’annuaire, ni l’album, ni les positions du groupe.",
		platform: "web",
		audience: "organisateur",
		steps: [
			"Dans la sortie, ouvrez **Participants** puis **Demandes · Pass découverte et clubs invités**. Vérifiez le nombre de places restantes.",
			"Ouvrez **Inviter à découvrir la sortie**. Écrivez les règles et cliquez sur **Créer le lien découverte**. Utilisez **Copier le lien** ou **Afficher le code QR**.",
			"Sur chaque demande, choisissez **Approuver** ou **Refuser**. Après approbation, **Révoquer** retire l’accès et libère la place. **Fermer les demandes** arrête seulement les nouvelles demandes.",
			"Le jour de la balade, cliquez sur **Pointer la présence** à l’arrivée de l’invité. Après la sortie, le bureau peut lire le retour et choisir **Accepter l’adhésion** ou **Refuser l’adhésion**.",
		],
		tip: "Sous **Parcours des invités**, comparez les ouvertures de lien, les premières présences et les deuxièmes sorties. Une même personne peut ouvrir le lien plusieurs fois.",
		related: [
			"pass-decouverte",
			"web-interclubs",
			"decouverte-mobile",
		],
	},
	{
		id: "web-filtres",
		section: "club",
		title: "Trouver des sorties adaptées et créer une alerte",
		intro: "Votre recherche est privée. Vous pouvez voir des sorties dont certains détails manquent et choisir si vous souhaitez recevoir des alertes.",
		platform: "web",
		audience: "membre",
		steps: [
			"Dans **Mes balades**, ouvrez **Filtres de sorties**. Cochez les pratiques et jours souhaités. Les heures de départ sont celles de Paris.",
			"Précisez la durée maximale en minutes. Dans **Difficulté et ravitaillement**, vous pouvez aussi limiter l’effort, la difficulté, la montée et la distance entre points d’eau.",
			"Cliquez sur **Voir les sorties**. Vérifiez le nombre de critères confirmés et les informations inconnues. Si la liste est vide, retirez un seul critère avec le bouton proposé.",
			"Pour recevoir une notification par sortie disposant de places et remplissant tous vos critères, choisissez **Créer une alerte**, relisez la recherche, puis choisissez **Activer**.",
		],
		tip: "Votre nouvelle alerte remplace la précédente. Pour l’arrêter, ouvrez **Recharger ma recherche** puis **Me désabonner**.",
		related: [
			"web-inscription",
			"web-vote",
			"selection-mobile",
		],
	},
	{
		id: "web-selles",
		section: "club",
		title: "Trouver une selle ou proposer un trajet à deux",
		intro: "Sur une sortie moto, la bourse met en relation un pilote déjà inscrit et un passager qui cherche une place.",
		platform: "web",
		audience: "membre",
		steps: [
			"Dans **Mes balades**, ouvrez la sortie puis **Groupe · Places**. Si vous êtes pilote, fermez d’abord votre selle aux inscriptions directes.",
			"Indiquez la commune de départ et les heures de l’aller et du retour. Laissez le retour vide pour un aller simple. Validez avec **Proposer une selle** ou **Chercher une selle**.",
			"Comparez les annonces du même secteur, à une heure près. Choisissez **Proposer un échange privé** pour convenir du rendez-vous avec l’autre personne.",
			"Le pilote choisit **Donner mon accord**. Le passager choisit ensuite **Confirmer le binôme**, puis **Confirmer**. Vérifiez que **Binôme confirmé** apparaît.",
		],
		tip: "Avant le dernier accord, vous pouvez choisir **Annuler l’échange**. Une place peut encore être prise entre les deux accords. Après confirmation, utilisez **Quitter la sortie** pour vous désinscrire.",
		related: [
			"web-inscription",
			"web-accueil",
			"binomes-mobile",
		],
	},
	{
		id: "web-agenda-prive",
		section: "club",
		title: "Synchroniser mes inscriptions avec mon agenda",
		intro: "L’abonnement actualise vos rendez-vous en cas de report ou d’annulation. Le bouton Ajouter au calendrier sur une sortie garde une copie ponctuelle.",
		platform: "web",
		audience: "membre",
		steps: [
			"Dans **Mes balades**, choisissez **Mes inscriptions**, puis **Synchroniser mon agenda**.",
			"Vérifiez le nom du calendrier et l’aperçu des trois prochains rendez-vous. Choisissez **S’abonner**.",
			"Choisissez immédiatement **Copier le lien privé**. Dans votre application d’agenda, ajoutez un calendrier par URL et collez ce lien. Ne le partagez avec personne.",
			"Pour arrêter la synchronisation, ouvrez **Mon compte** puis **Synchroniser mon agenda**. Sous **Abonnements actifs**, repérez la date de création du lien et choisissez **Révoquer**.",
		],
		tip: "Selon votre agenda, les horaires peuvent mettre plusieurs heures à se mettre à jour. Pour un changement urgent, vérifiez les notifications HollyBike.",
		related: [
			"web-inscription",
			"web-alertes",
			"agenda-mobile",
		],
	},
	{
		id: "web-accueil",
		section: "club",
		title: "Rencontrer un référent pour ma première sortie",
		intro: "Un bénévole peut vous accueillir au départ. Votre inscription reste confirmée même si personne n’est disponible.",
		platform: "web",
		audience: "membre",
		steps: [
			"Ouvrez votre première sortie confirmée depuis **Mes balades**. Dans **Avant le départ**, cliquez sur **Demander un accueil**.",
			"Choisissez **Actualiser** pour consulter la réponse. Une fois la demande acceptée, vérifiez le nom du référent, le lieu et l’heure du rendez-vous.",
			"Pour convenir des détails, utilisez **Envoyer en privé**. Vous pouvez aussi choisir **Changer de référent** ou **Poursuivre seul**.",
			"Pour accueillir quelqu’un à votre tour, choisissez **Me proposer comme référent**. Précisez le lieu et l’heure, validez avec **Proposer mon accueil**, puis choisissez la personne à accueillir.",
		],
		tip: "Si vous ne pouvez plus assurer l’accueil, utilisez **Proposer un relais**. La demande redevient disponible pour un autre bénévole.",
		related: ["web-inscription", "web-selles"],
	},
	{
		id: "web-adhesion",
		section: "administration",
		title: "Vérifier mon adhésion et mes sections",
		intro: "Votre échéance et les sections enregistrées par le bureau apparaissent dans votre profil. Une adhésion échue ne supprime ni votre compte ni votre carnet.",
		platform: "web",
		audience: "membre",
		steps: [
			"Ouvrez **Mon compte** et descendez jusqu’à **Mon adhésion**.",
			"Choisissez la **Saison**. Vérifiez l’échéance et les sections indiquées. Pour corriger une erreur ou renouveler votre adhésion, contactez le bureau.",
			"Cochez ou décochez **Recevoir les relances de renouvellement**. Ce choix vaut pour les différentes saisons.",
		],
		related: ["web-profil", "web-saison"],
	},
	{
		id: "web-saison",
		section: "outils",
		title: "Renouveler les adhésions et préparer les relances",
		intro: "Le bureau peut suivre les renouvellements par saison. Les adhésions absentes, échues ou arrivant à échéance dans les 30 jours figurent parmi les renouvellements.",
		platform: "web",
		audience: "admin",
		steps: [
			"Dans **Mes utilisateurs**, choisissez **Membres · Saison**. Vérifiez la **Saison** avant toute modification. Changer d’année efface votre sélection.",
			"Pour mettre une fiche à jour, choisissez **Renouveler** ou **Modifier**. Saisissez l’échéance, cochez les sections et cliquez sur **Enregistrer**.",
			"Cochez des noms ou cliquez sur **Sélectionner les renouvellements**, puis sur **Préparer les relances**. Relisez les destinataires, les exclusions et le message.",
			"Choisissez **Vérifier et envoyer**. Relisez la liste finale et confirmez avec **Envoyer**. Une personne peut recevoir une seule relance par saison et par jour.",
			"Pour une copie destinée au bureau, cliquez sur **Exporter en CSV**. Le fichier contient les informations personnelles des membres. Gardez-le dans un espace réservé au bureau.",
		],
		related: ["web-adhesion", "web-membres"],
	},
	{
		id: "web-interclubs",
		section: "organiser",
		title: "Répartir les places d’une rencontre interclubs",
		intro: "Une association invitée peut inscrire ses membres sur les parcours proposés. Chaque club conserve son propre annuaire.",
		platform: "web",
		audience: "organisateur",
		steps: [
			"Dans **Participants**, ouvrez **Demandes · Pass découverte et clubs invités**. Sous **Clubs invités**, choisissez **Inviter un club**.",
			"Sélectionnez une **Association** du même serveur et le **Parcours** ou **Toute la sortie**.",
			"Renseignez le **Référent** et les **Places attribuées**. Cliquez sur **Enregistrer** et contrôlez les nombres de places confirmées et restantes.",
			"Pour ajuster les places, choisissez **Modifier**. Gardez au minimum le nombre déjà confirmé. Vous pouvez retirer une invitation sans inscription.",
			"Si votre club est invité, ouvrez **Mes balades** puis **Interclubs**. Vérifiez le programme et le référent, puis choisissez **M’inscrire** sur le parcours souhaité.",
		],
		related: ["web-demandes", "web-capacite"],
	},
	{
		id: "web-rallye",
		section: "club",
		title: "Participer à un rallye et valider un passage",
		intro: "Chaque équipe avance à son rythme. Les points récompensent les découvertes et les gestes d’entraide.",
		platform: "web",
		audience: "membre",
		steps: [
			"Sur la fiche de la sortie, ouvrez **Programme · Rallye**. Dans **Créer ou rejoindre une équipe**, indiquez le nom convenu et choisissez **Rejoindre l’équipe**.",
			"Lisez l’indice de la prochaine étape. Au poste, une fois à l’arrêt, choisissez **Valider le passage**.",
			"Choisissez **Scanner le code QR** ou recopiez le **Code du poste**. Si la caméra est indisponible, utilisez la saisie manuelle.",
			"Choisissez **Envoyer le passage**. Vérifiez la mention **Validé** avant de passer à l’indice suivant. Un second envoi du même passage ne donne aucun point supplémentaire.",
		],
		tip: "Si le réseau se coupe, **Sur cet appareil · validation non reçue** indique que le code attend encore. À la reconnexion, choisissez **Renvoyer le passage** depuis le même navigateur et la même équipe.",
		related: ["web-poste", "rallye-mobile"],
	},
	{
		id: "web-poste",
		section: "organiser",
		title: "Préparer un rallye et tenir un poste bénévole",
		intro: "L’organisateur crée les énigmes dans l’ordre du parcours. Un bénévole désigné peut présenter le code de son poste durant sa permanence.",
		platform: "web",
		audience: "organisateur",
		steps: [
			"Sur la sortie, ouvrez **Programme · Rallye** puis **Créer une étape**. Saisissez le nom et l’énigme ou l’indice.",
			"Choisissez un **Bénévole** et indiquez ses horaires ou laissez **Poste autonome**. Choisissez **Ajouter l’étape** et répétez pour les autres postes.",
			"Pendant la permanence, ouvrez **Poste bénévole** suivi du nom de l’étape. Présentez le code QR ou lisez le **Code manuel** à l’équipe.",
			"Choisissez **Actualiser** pour vérifier les équipes attendues et les passages reçus. Pour distinguer un geste d’entraide, choisissez **Remercier pour une aide** sur la ligne de l’équipe concernée.",
		],
		related: ["web-rallye", "web-participants"],
	},
];

const pin = (...values: GuideView["pins"][number]) => values;
export const portalViews: Record<string, GuideView[]> = {
	"web-rejoindre": [
		{
			image: "portail-invitation",
			title: "Le nom du club et les deux accès depuis le navigateur",
			pins: [
				pin(1, 10, 36, 79, 11, "Vérifiez le nom du club et le rôle avant de continuer."),
				pin(2, 10, 55, 80, 5.3, "Utilisez ce bouton pour créer votre compte."),
				pin(3, 10, 61.5, 80, 5.3, "Identifiez-vous ici si vous avez déjà un compte."),
			],
		},
	],
	"pass-decouverte": [
		{
			image: "portail-pass",
			title: "Une invitation pour la balade sur voie verte",
			pins: [pin(1, 10, 38.5, 80, 13, "Lisez les règles de la sortie."), pin(2, 10, 86.7, 80, 5.3, "Envoyez votre nom et votre adresse au responsable.")],
		},
		{
			image: "portail-retour",
			title: "Le lien personnel, disponible aussi après l’essai",
			pins: [pin(3, 14.5, 31.7, 71, 5.1, "Conservez ce lien pour rouvrir votre pass.")],
		},
	],
	"web-retour": [
		{
			image: "portail-retour",
			title: "Le retour privé et la demande d’adhésion",
			pins: [
				pin(1, 10, 47, 80, 11.3, "Écrivez ici votre avis."),
				pin(2, 10, 64.3, 80, 5, "Envoyez votre retour au club."),
				pin(3, 10, 71, 80, 5, "Demandez à rejoindre le club si vous le souhaitez."),
			],
		},
	],
	"web-demandes": [
		{
			image: "portail-demandes",
			title: "Deux demandes à des stades différents",
			pins: [
				pin(1, 11, 20, 77, 6, "Dépliez les demandes sous Participants."),
				pin(2, 11, 36, 77, 4, "Créez ou partagez le lien depuis cette rubrique."),
				pin(3, 15, 54, 28, 5, "Vérifiez les places restantes avant de valider la demande de Nina."),
			],
		},
	],
	"web-filtres": [
		{
			image: "portail-filtres",
			title: "Une recherche pour le week-end, sur trois heures au maximum",
			pins: [
				pin(1, 48, 11.5, 14.5, 5, "Ouvrez les filtres privés."),
				pin(2, 27.5, 56.8, 33, 5.5, "Saisissez la durée en minutes."),
				pin(3, 27.5, 68.2, 14, 5.1, "Appliquez ces critères pour consulter les résultats."),
				pin(4, 27.5, 85.4, 17, 5.1, "Relisez les critères avant d’activer l’alerte."),
			],
		},
	],
	"web-selles": [
		{
			image: "portail-selles",
			title: "Une offre compatible avec un départ de Grenoble",
			pins: [
				pin(1, 11.8, 39.8, 75.4, 4, "Ouvrez la bourse de cette sortie moto."),
				pin(2, 16, 55, 67, 10, "Comparez ici le secteur et les horaires."),
				pin(3, 16, 83.5, 67, 5.1, "Démarrez un échange privé avec Lou."),
			],
		},
	],
	"web-agenda-prive": [
		{
			image: "portail-agenda-prive",
			title: "L’aperçu et les abonnements déjà actifs",
			pins: [
				pin(1, 26.3, 15.4, 37, 4.7, "Affichez vos inscriptions et ouvrez la synchronisation."),
				pin(2, 7.4, 77.3, 84.1, 5, "Créez votre lien privé."),
				pin(4, 64, 88.4, 27.4, 5, "Révoquez un lien si vous ne l’utilisez plus."),
			],
		},
	],
	"web-accueil": [
		{
			image: "portail-accueil",
			title: "La proposition d’accueil d’un nouveau membre",
			pins: [pin(1, 11.8, 54.4, 75.4, 5.1, "Demandez un accueil pour cette première sortie."), pin(2, 69, 36.3, 22, 4.5, "Vérifiez si un bénévole a répondu.")],
		},
	],
	"web-adhesion": [
		{
			image: "web-bas-compte",
			title: "Ma saison et mon choix de recevoir les relances",
			pins: [
				pin(1, 27.4, 15.5, 12, 3, "Repérez la rubrique Mon adhésion."),
				pin(2, 86.4, 15.8, 8.5, 5, "Changez de saison ici."),
				pin(3, 29, 35, 30, 5.2, "Cette case active ou arrête les rappels de renouvellement."),
			],
		},
	],
	"web-saison": [
		{
			image: "portail-saison",
			title: "Deux adhésions à renouveler et une seule relance autorisée",
			pins: [
				pin(1, 87.6, 16, 7.6, 4.8, "Vérifiez la saison choisie."),
				pin(2, 83, 84.6, 11, 4.8, "Mettez à jour le dossier de Camille."),
				pin(3, 39, 33, 19, 4.8, "Préparez les relances des membres cochés."),
				pin(4, 26.6, 62.2, 15, 4.8, "Relisez la liste finale avant de confirmer l’envoi."),
				pin(5, 79.4, 22.6, 16, 4.8, "Téléchargez le fichier de la saison."),
			],
		},
	],
	"web-interclubs": [
		{
			image: "portail-clubs",
			title: "Les réservations d’une association sur un parcours",
			pins: [
				pin(1, 48.5, 30.9, 39.4, 4.8, "Créez une invitation pour une association."),
				pin(2, 15.2, 41.5, 68.6, 13, "Choisissez le club et le parcours."),
				pin(3, 15.2, 73, 28.5, 4.7, "Enregistrez le nom du référent et le quota."),
				pin(4, 15.2, 92, 24.7, 5, "Modifiez les places de cette association."),
			],
		},
	],
	"web-rallye": [
		{
			image: "portail-rallye",
			title: "Une étape validée et le prochain indice",
			pins: [
				pin(2, 19.7, 38.5, 63.1, 9.2, "Lisez l’indice de la passerelle."),
				pin(3, 19.7, 54.2, 63.1, 5.1, "Utilisez la caméra ou saisissez le code sous le bouton."),
				pin(4, 19.7, 70.2, 63.1, 5.1, "Après la saisie, envoyez le passage pour le faire valider."),
			],
		},
	],
	"web-poste": [
		{
			image: "portail-poste",
			title: "Le poste de la passerelle pendant la permanence",
			pins: [pin(3, 19.7, 55.3, 63.1, 2.5, "Lisez ce code aux personnes sans caméra."), pin(4, 19.7, 66, 53, 4.8, "Remerciez l’équipe qui a aidé au poste.")],
		},
	],
};
