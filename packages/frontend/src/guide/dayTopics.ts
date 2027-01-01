import type {
	Article, GuideView,
} from "./model";

export const dayTopics: Article[] = [
	{
		id: "regroupement",
		section: "club",
		title: "Pointer à la pause et donner le départ",
		intro: "Plusieurs groupes roulent à leur rythme. La fiche de votre groupe réunit le lieu, les horaires, la dernière consigne et les réponses reçues.",
		audience: "membre",
		platform: "android",
		steps: [
			"Dans la sortie, ouvrez **Groupe**, puis **Regroupements**. Dans **Mon groupe**, vérifiez la ville, le lieu et l’heure de départ. Le nombre de personnes peut dépasser celui des motos quand il y a des passagers.",
			"À l’arrêt, touchez **Je suis arrivé** et confirmez. Vous pouvez aussi indiquer **Je fais une pause** ou **Je rentre de mon côté**. Ces réponses sont possibles sans partager votre position en continu.",
			"Si **Sur ce téléphone** apparaît, votre réponse ne compte pas encore dans les présences reçues. Au retour du réseau, relisez la fiche puis touchez **Envoyer le pointage**. Si votre choix a changé, utilisez **Effacer la réponse locale**.",
			"Si vous êtes serre-file, consultez les demandes d’aide et **Voir les réponses manquantes**. Choisissez **Mon groupe est prêt** ou **Signaler un blocage**. Vérifiez à nouveau les présences après un changement de trajet ou d’effectif.",
			"L’ouvreur vérifie les réponses puis choisit **Donner le départ**. Si la sortie se prolonge, vérifiez séparément l’échéance de votre partage GPS.",
			"Pour reprendre les dernières consignes, connectez le casque et choisissez **Écouter les changements** à l’arrêt. **Arrêter la lecture** rend la main au guidage. Si le casque est débranché, reconnectez-le avant de relancer la lecture.",
		],
		tip: "À vélo, indiquez la **Montée déjà effectuée (m)** pour estimer ce qu’il reste à monter. Cette saisie reste sur votre téléphone. L’absence de réponse ne permet pas de déduire une position.",
		keywords: "sommet vélo annonce lecture casque briefing retard feu vert serre-file GPS",
		related: [
			"departs",
			"equipages",
			"appel",
			"moto-auto-groupe",
		],
	},
	{
		id: "departs",
		section: "preparer",
		title: "Choisir un départ ou une boucle et se retrouver au repas",
		intro: "Vous pouvez partager le déjeuner avec le club en suivant un autre parcours. Lisez la ville et la prochaine jonction pour distinguer deux départs de même allure.",
		audience: "membre",
		platform: "android",
		steps: [
			"Dans **Itinéraire**, ouvrez **Départs et embranchements**. Depuis **Regroupements**, vous pouvez aussi toucher **Départs**. Si vous organisez la sortie, touchez **Ajouter un départ**. Choisissez le **Type de parcours**, l’**Étape à suivre** et l’**Allure**. Complétez les horaires, la première jonction et les équipages, puis touchez **Enregistrer le départ**.",
			"Repérez la lettre de votre groupe. Comparez la distance, le dénivelé, l’effort et l’heure de jonction. Utilisez **Voir sur la carte** pour situer une autre branche.",
			"À l’arrêt, choisissez **Rejoindre ce départ**, **Choisir la boucle courte** ou **Choisir la boucle longue** selon les options proposées. Confirmez le groupe et le lieu. Si une boucle est fermée, lisez le motif et vérifiez le trajet que vous conservez.",
			"Ouvrez **Mon groupe**, puis **Voir mon départ**. Lancez **Guider sur mon départ**. En cas de retard, le responsable peut utiliser **Déclarer une arrivée** dans **Rendez-vous**.",
			"Pour le repas commun, vérifiez le lieu et l’heure. La personne désignée pour le déjeuner voit les effectifs et les plages d’arrivée par pratique, sans les positions individuelles ni les messages privés.",
		],
		related: [
			"regroupement",
			"web-departs",
			"web-rendez-vous",
		],
	},
	{
		id: "equipages",
		section: "club",
		title: "Changer de groupe, accompagner un membre ou prendre la relève",
		intro: "À la pause, les responsables peuvent modifier la répartition des participants. Une proposition de transfert ou de relève nécessite un accord.",
		audience: "membre",
		platform: "android",
		steps: [
			"Dans **Groupe**, ouvrez **Regroupements**, puis **Équipages**. Vérifiez le départ, les membres concernés, la prochaine jonction et les accords attendus.",
			"Pour changer de groupe, choisissez **Demander le transfert** si vous en avez la responsabilité. Les personnes sollicitées relisent la destination avant de toucher **Accepter le transfert** ou **Refuser**. Le pilote et le passager lié changent de groupe ensemble.",
			"Pour remplacer un ouvreur, utilisez **Proposer la relève**. Le remplaçant relit le tronçon et l’heure de fin, puis touche **Accepter la relève** ou **Refuser**. Le titulaire garde son rôle jusqu’à l’accord. Au retour, utilisez **Terminer la relève** si elle se termine plus tôt.",
			"Pour un détour temporaire, choisissez **Créer un détachement**, indiquez le motif, l’accompagnant et le point de retour. Une fois tout le monde revenu, un responsable touche **Pointer le retour**, même si l’incident est déjà résolu.",
		],
		tip: "Si le groupe a changé pendant votre réponse, actualisez la fiche et relisez la nouvelle demande avant de confirmer.",
		related: [
			"regroupement",
			"incident",
			"messages-sortie",
			"web-transfert",
		],
	},
];

export const dayViews: Record<string, GuideView[]> = {
	regroupement: [
		{
			image: "regroupement-groupe",
			title: "Pointage du groupe de Grenoble",
			pins: [
				[
					1,
					7,
					31,
					60,
					9,
					"Personnes et motos présentes",
				],
				[
					2,
					7,
					54,
					86,
					7,
					"Confirmer sa propre arrivée",
				],
				[
					4,
					7,
					88,
					86,
					7,
					"Avis du serre-file",
				],
			],
		},
		{
			image: "regroupement-sommet",
			title: "Le passage au sommet pour les cyclistes",
			pins: [
				[
					1,
					7,
					39,
					86,
					15,
					"Plage de passage et montée déjà effectuée",
				],
				[
					2,
					7,
					71,
					86,
					7,
					"Se signaler au sommet",
				],
			],
		},
	],
	departs: [
		{
			image: "regroupement-departs",
			title: "Deux boucles et une seule jonction",
			pins: [
				[
					1,
					3,
					14,
					94,
					7,
					"Ajouter un départ en tant qu’organisateur",
				],
				[
					2,
					5,
					32,
					90,
					31,
					"Résumé de la boucle courte",
				],
				[
					3,
					7,
					84,
					67,
					4,
					"Motif de fermeture de la boucle longue",
				],
			],
		},
		{
			image: "regroupement-repas",
			title: "Vue de la personne chargée du déjeuner",
			pins: [
				[
					5,
					7,
					12,
					86,
					31,
					"Lieu, effectifs et plages d’arrivée",
				],
			],
		},
	],
	equipages: [
		{
			image: "regroupement-releve",
			title: "Une demande de relève encore en attente",
			pins: [
				[
					1,
					35,
					8,
					30,
					4,
					"Demandes des équipages",
				],
				[
					3,
					7,
					41,
					86,
					13,
					"Accepter ou refuser la relève",
				],
			],
		},
	],
};
