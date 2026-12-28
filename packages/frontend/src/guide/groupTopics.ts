import type {
	Article, GuideView,
} from "./model";

export const groupTopics: Article[] = [
	{
		id: "messages-sortie",
		section: "club",
		title: "Échanger des messages et confirmer une consigne",
		intro: "Les inscrits peuvent discuter et voter dans une sortie prévue ou en cours. L’organisateur peut envoyer une annonce à une seule allure.",
		audience: "membre",
		platform: "android",
		steps: [
			"À l’arrêt, ouvrez **Groupe** dans la sortie puis **Messages de la sortie**. Réglez **Alertes des messages** pour cette sortie uniquement.",
			"Touchez **Écrire un message**. Pour faire voter le groupe, activez **Ajouter un sondage** et saisissez deux à cinq choix. Terminez par **Envoyer**.",
			"Si vous organisez la sortie, choisissez **Changement de rendez-vous** pour indiquer l’ancien et le nouveau lieu. Vérifiez les **Destinataires**, activez **Demander une confirmation de lecture** et envoyez l’annonce.",
			"Après lecture, touchez **J’ai lu la version 2** si la consigne est à sa deuxième version. Chaque modification du texte demande une nouvelle confirmation.",
			"L’organisateur peut voir qui manque et toucher **Relancer les personnes en attente**. Attendez quinze minutes entre deux rappels.",
		],
		tip: "Une annonce ne change pas automatiquement l’horaire de la fiche. Pour modérer la discussion, ouvrez les options du message à retirer.",
		related: ["groupe", "web-messages"],
	},
	{
		id: "web-messages",
		section: "gestion",
		title: "Envoyer une annonce depuis le site",
		intro: "Les administrateurs inscrits peuvent participer aux échanges. Certaines commandes demandent le rôle d’organisateur de la sortie.",
		audience: "admin",
		platform: "web",
		steps: [
			"Ouvrez **Participants**, puis **Groupe** et **Messages**.",
			"Cliquez sur **Écrire un message**. Pour une consigne, choisissez **Annonce** et les **Destinataires**. Cochez **Demander une confirmation de lecture**, puis **Publier**.",
			"Ouvrez **Lectures confirmées** pour vérifier les réponses. Utilisez **Relancer les personnes en attente** si nécessaire.",
			"Pour retirer un message, cliquez sur **Supprimer** et confirmez. Les organisateurs peuvent aussi épingler une annonce.",
		],
		related: ["web-groupe", "messages-sortie"],
	},
	{
		id: "appel",
		section: "club",
		title: "Faire l’appel à chaque regroupement",
		intro: "Un nouvel appel permet de recompter les personnes et les motos à une pause, sans activer le partage de position.",
		audience: "membre",
		platform: "android",
		steps: [
			"Dans une sortie en cours, ouvrez **Groupe** puis **Appel au regroupement** à l’arrêt. L’organisateur touche **Ouvrir un appel**, indique le nom de la pause et, si nécessaire, son étape. Touchez **Continuer** et confirmez.",
			"Touchez votre nom puis **Présent**, **Attendu**, **Parti de son côté** ou **Au prochain arrêt**. L’ouvreur et le serre-file peuvent pointer leur allure, l’organisateur tout le groupe.",
			"Le choix reste sur le téléphone. Avec du réseau, touchez **Envoyer le pointage**. Si une réponse a changé entre-temps, vérifiez-la avant de recommencer.",
			"Vérifiez les **Présences reçues**. Les deux derniers choix retirent la personne du décompte attendu pour cette pause. L’organisateur peut ensuite clôturer l’appel.",
		],
		tip: "Un passager compte pour une personne. Seul le pilote compte pour la moto. L’absence de réponse ne permet pas de déduire une position.",
		related: ["groupe", "web-appel"],
	},
	{
		id: "web-appel",
		section: "gestion",
		title: "Compter les motos et les personnes à la pause",
		intro: "Chaque regroupement a sa propre liste de présences.",
		audience: "admin",
		platform: "web",
		steps: [
			"Dans **Participants**, ouvrez **Groupe** puis **Regroupements**. Une fois à l’arrêt, cochez **Je suis à l’arrêt**.",
			"Si vous organisez la sortie, indiquez le **Nom de la pause**, choisissez éventuellement une **Étape** puis cliquez sur **Ouvrir l’appel**.",
			"Filtrez par **Rythme**. Utilisez **Sur place**, **Attendu**, **Parti de son côté** ou **Prochain arrêt** pour les membres dont vous avez la charge.",
			"Vérifiez les nombres de personnes et de motos, puis cliquez sur **Clôturer l’appel** et confirmez avant d’ouvrir l’appel suivant.",
		],
		related: ["web-groupe", "appel"],
	},
];

export const groupViews: Record<string, GuideView[]> = {
	"messages-sortie": [
		{
			image: "messages-confirmation",
			title: "Lire la dernière consigne",
			pins: [
				[
					1,
					3,
					8.5,
					94,
					8,
					"Réglez les alertes pour cette seule sortie.",
				],
				[
					4,
					6,
					36.5,
					88,
					7.5,
					"Vérifiez le nouveau lieu avant de confirmer.",
				],
				[
					2,
					3,
					92,
					94,
					6.5,
					"Écrivez au groupe ou préparez un sondage.",
				],
			],
		},
		{
			image: "messages-annonce",
			title: "Prévenir d’un changement de rendez-vous",
			pins: [
				[
					3,
					5,
					16,
					90,
					22,
					"Remplissez les deux rendez-vous, puis choisissez les destinataires.",
				],
			],
		},
		{
			image: "messages-sortie",
			title: "Vérifier les réponses",
			pins: [
				[
					5,
					7,
					38.5,
					86,
					13,
					"Seules les personnes qui doivent encore confirmer recevront la relance.",
				],
			],
		},
	],
	"web-messages": [
		{
			image: "web-messages",
			title: "Consigne épinglée et réponses du groupe",
			pins: [
				[
					1,
					28,
					13,
					11,
					5,
					"Ouvrez la discussion depuis le groupe.",
				],
				[
					2,
					18,
					24.5,
					19,
					5.5,
					"Préparez le texte et les destinataires.",
				],
				[
					3,
					19,
					46.5,
					62,
					15,
					"Consultez les noms avant de relancer.",
				],
				[
					4,
					46,
					61.5,
					9,
					5,
					"Retirez un message du fil de la sortie.",
				],
			],
		},
	],
	appel: [
		{
			image: "appel-ouvrir",
			title: "Identifier la pause",
			pins: [
				[
					1,
					5,
					74,
					90,
					18,
					"Donnez un nom au regroupement et choisissez son étape.",
				],
			],
		},
		{
			image: "appel-choix",
			title: "Pointer une personne",
			pins: [
				[
					2,
					5,
					72,
					90,
					26,
					"Indiquez ce que fera cette personne à cette pause.",
				],
			],
		},
		{
			image: "appel-local",
			title: "Distinguer le brouillon des réponses reçues",
			pins: [
				[
					3,
					6,
					30,
					88,
					10,
					"Envoyez les choix enregistrés sur le téléphone.",
				],
				[
					4,
					6,
					17,
					88,
					8,
					"Vérifiez les deux compteurs après l’envoi.",
				],
			],
		},
	],
	"web-appel": [
		{
			image: "web-appel",
			title: "Vérifier qui repart avec le groupe",
			pins: [
				[
					1,
					18,
					19.5,
					26,
					4,
					"Confirmez que vous êtes à l’arrêt.",
				],
				[
					3,
					19,
					45,
					63,
					4,
					"Choisissez la situation de la personne.",
				],
				[
					4,
					18,
					33.5,
					28,
					4,
					"Les deux compteurs séparent personnes et motos.",
				],
			],
		},
	],
};
