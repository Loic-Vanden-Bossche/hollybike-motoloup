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
};
