import type {
	Article, GuidePin, GuideView,
} from "./model";

export const journalTopics: Article[] = [
	{
		id: "journal-gps",
		section: "guidage",
		title: "Reprendre un enregistrement après une coupure GPS",
		intro: "Au retour du signal, HollyBike conserve le trajet déjà enregistré. Même sur une longue journée, une seule fiche réunit les kilomètres et la durée des portions enregistrées.",
		audience: "membre",
		platform: "android",
		steps: [
			"À l’arrêt, rouvrez HollyBike avec le même compte. Pour une sortie du club, ouvrez **Explorer** puis **Sorties hors connexion**. Repérez le nom de la sortie et la mention **Enregistrement interrompu**.",
			"Regardez la carte et les heures de coupure. Le tracé s’arrête au dernier point connu et reprend au suivant. La distance et la durée excluent la portion manquante. Vérifiez aussi l’heure du **Dernier point**.",
			"Pour continuer la même sortie, touchez **Reprendre le GPS sans partage**. Vérifiez que le nombre de points augmente. Le groupe ne reçoit pas votre position en direct.",
			"Si vous êtes arrivé, choisissez **Terminer le trajet** puis **Terminer**. Vous pouvez aussi garder une copie du tracé avec **Exporter GPX** avant de terminer.",
		],
		tip: "Pour une balade privée, rouvrez sa fiche puis touchez **Reprendre le GPS**. Si seul le signal a disparu et que le GPS est toujours en cours, laissez l’enregistrement actif.",
		keywords: "journal continu redémarrer fermeture batterie tunnel interruption trace coupée GPS vélo moto",
		related: [
			"journal-reprise",
			"moto-hors-ligne",
			"moto-pause",
		],
	},
	{
		id: "journal-reprise",
		section: "carnet",
		title: "Reprendre l’envoi d’une longue balade",
		intro: "Votre téléphone conserve le trajet terminé pendant la coupure de réseau. Au retour de la connexion, HollyBike vérifie les parties déjà reçues et envoie celles qui manquent.",
		audience: "membre",
		platform: "android",
		steps: [
			"Pour une sortie du club, ouvrez **Explorer** puis **Sorties hors connexion**. Retrouvez votre trajet sous **En attente d’envoi**. Vous pouvez retirer la carte téléchargée sans perdre ce journal.",
			"Lisez le nombre de parties reçues. Même si la barre est pleine, gardez la copie sur le téléphone jusqu’à la confirmation du serveur.",
			"Vérifiez votre connexion puis touchez **Reprendre l’envoi**. Attendez la confirmation et cherchez le trajet dans **Carnet de route**. Les anciens points GPS restent séparés du suivi en direct.",
			"Si le club a modifié le parcours, touchez **Comparer les étapes**. Comparez les numéros du parcours et de l’étape avec le programme du club. Touchez **Retour au journal** puis **Exporter GPX** pour garder votre trace. HollyBike ne la rattache pas à une autre étape.",
		],
		tip: "Pour une balade privée, ouvrez sa fiche. Si **Reprendre l’envoi** apparaît, touchez ce bouton puis attendez **Sauvegardée sur votre compte privé**. Les photos restent sur ce téléphone.",
		keywords: "synchronisation transfert interruption réseau reprise parties copie locale conflit étape doublon confirmation",
		related: [
			"journal-gps",
			"moto-sync",
			"moto-carnet",
			"moto-export",
		],
	},
];

const pin = (...v: GuidePin) => v;
export const journalViews: Record<string, GuideView[]> = {
	"journal-gps": [
		{
			image: "journal-gps",
			title: "Reprise du journal après une interruption",
			pins: [
				pin(1, 7, 9.5, 65, 7.5, "Repérer l’enregistrement interrompu"),
				pin(2, 8, 42, 84, 6, "Lire les horaires de coupure"),
				pin(3, 8, 52.4, 84, 5.9, "Continuer la même sortie sans partager sa position"),
				pin(4, 7, 58.9, 86, 6.6, "Clore le trajet à l’arrivée"),
			],
		},
	],
	"journal-reprise": [
		{
			image: "journal-reprise",
			title: "Envoi interrompu après deux parties sur cinq",
			pins: [
				pin(1, 7, 9.5, 65, 7.5, "Retrouver le trajet en attente"),
				pin(2, 8, 48, 84, 5, "Contrôler le nombre de parties reçues"),
				pin(3, 8, 53.6, 84, 5.8, "Relancer le transfert de cette sortie"),
				pin(4, 8, 60.6, 37, 5.7, "Conserver une copie du journal"),
			],
		},
	],
};
