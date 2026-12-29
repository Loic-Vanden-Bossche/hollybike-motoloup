import type {
	Article, GuideView,
} from "./model";

export const cycleTopics: Article[] = [
	{
		id: "velo-gpx",
		section: "preparer",
		title: "Choisir mon vélo et suivre un GPX privé",
		intro: "Roulez sur route, en VTC, sur voie verte, en gravel ou à VTT. Le vélo peut être électrique ou emprunté. Vos kilomètres restent séparés de ceux de la moto.",
		audience: "membre",
		platform: "android",
		steps: [
			"Dans **Explorer**, ouvrez **Partir rouler**, puis **Vélo**. Sélectionnez une fiche, **Ajouter un vélo** ou **Vélo de location ou de prêt**. Choisissez la pratique et réglez votre allure.",
			"Pour un vélo électrique, activez **Assistance électrique** et renseignez la batterie, sa charge et le niveau d’assistance. Gardez une fiche seulement si vous comptez la réutiliser.",
			"Touchez **Importer un GPX**, puis **Choisir le fichier**. Dans **Choisir le départ**, sélectionnez un tronçon. Les coupures du fichier ne sont pas reliées entre elles. Le fichier reste sur le téléphone.",
			"Repérez le départ et le relief sur la carte. Vérifiez les accès avant de partir. Si vous avez une assistance électrique, utilisez **Vérifier mon autonomie** pour actualiser l’estimation.",
			"Ouvrez **Ravitaillement vélo** pour repérer les points d’eau, ateliers et recharges signalés. Vérifiez la date de chaque information. Revenez au parcours et touchez **Suivre le tracé**.",
			"À l’arrêt, utilisez **Configurer le compteur** pendant le guidage pour modifier l’affichage ou les vibrations. Au bilan, utilisez **Corriger une portion** pour distinguer temps pédalé, vélo poussé et portage.",
		],
		tip: "Le guidage d’un GPX est possible sans calculateur vélo. Si le club n’a pas activé BRouter, gardez la trace et vérifiez vous-même le chemin pour la rejoindre.",
		keywords: "vélo VAE électrique location GPX portage autonomie compteur",
		related: [
			"moto-solo",
			"moto-carnet",
			"velo-calcul",
		],
	},
	{
		id: "velo-calcul",
		section: "gestion",
		title: "Comparer des itinéraires à vélo sur la carte",
		intro: "L’éditeur du club propose des parcours adaptés à la pratique choisie. Le club doit avoir activé le calcul vélo sur son serveur.",
		audience: "admin",
		platform: "web",
		steps: [
			"Dans l’éditeur de parcours, cliquez sur **Changer de pratique**, puis **Vélo**. Sélectionnez la discipline et indiquez l’**Allure estimée (km/h)**.",
			"En gravel ou à VTT, ajustez la **Part de pistes souhaitée (%)** et la **Difficulté technique souhaitée**. Cliquez sur **Appliquer**.",
			"Placez les points, puis cliquez sur **Calculer à vélo**. Les points choisis sont transmis à BRouter par le serveur du club. Si un tronçon échoue, déplacez un point ou conservez votre brouillon.",
			"Dans **Comparer les parcours**, regardez la durée, la montée et les portions documentées. Utilisez **Examiner les passages** pour situer une difficulté. Choisissez **Retenir ce parcours**.",
			"Dans **Ravitaillement**, choisissez **Voir les alternatives** pour trouver une fontaine ou un atelier. **Détour à vélo** permet d’estimer le détour.",
		],
		tip: "Un chemin sans indication de revêtement ou d’accès reste à vérifier. Une variante absente ne compte pas dans la comparaison.",
		related: [
			"web-roadbook",
			"web-boucle",
			"velo-pratique",
		],
	},
	{
		id: "velo-pratique",
		section: "gestion",
		title: "Indiquer la pratique et la difficulté d’une étape",
		intro: "Aidez les membres à choisir une sortie avant de s’inscrire. Un trajet court peut comporter un passage très technique.",
		audience: "admin",
		platform: "web",
		steps: [
			"Ouvrez l’étape, puis **Pratique et difficulté**. Sélectionnez **Moto** ou **Vélo**. À vélo, indiquez la discipline.",
			"Distinguez l’effort physique de la difficulté technique. Laissez inconnues les valeurs que vous ne pouvez pas estimer.",
			"Précisez la plus longue montée, l’écart entre les points d’eau et le temps de roulage. Décrivez les passages délicats, puis enregistrez.",
			"Relisez **Comprendre la difficulté**. Sur Android, les membres peuvent consulter ces indications sur la fiche de la sortie avant de s’inscrire.",
			"Après publication, dans **Partager la difficulté sans compte**, choisissez **Créer un lien**, puis **Copier le lien**. Utilisez **Révoquer le lien** pour fermer cet accès.",
		],
		related: [
			"web-creer-sortie",
			"velo-calcul",
			"velo-sections",
		],
	},
	{
		id: "velo-sections",
		section: "gestion",
		title: "Créer une section et choisir ses annonces",
		intro: "Une association peut réunir plusieurs pratiques. Les responsables, les consignes et le matériel conseillé se règlent pour chaque section.",
		audience: "admin",
		platform: "web",
		steps: [
			"Dans **Mon association**, ouvrez **Sections du club** et cliquez sur **Créer une section**.",
			"Saisissez le **Nom de la section**, puis cochez les **Pratiques de la section**.",
			"Complétez **Matériel conseillé** et **Vocabulaire**. Sélectionnez les **Responsables** et cliquez sur **Enregistrer la section**.",
			"Associez la sortie à la bonne section dans sa fiche. Quand plusieurs sections existent, utilisez **Section du club** dans **Mes événements** pour filtrer les sorties.",
			"Dans **Mon compte**, ouvrez **Mes alertes par section**. Sur Android, retrouvez les préférences dans **Mes alertes** et filtrez le calendrier dans **Sorties** puis **Club**.",
		],
		tip: "Changer le filtre du calendrier ne change pas les annonces reçues.",
		related: ["web-creer-sortie", "velo-pratique"],
	},
];

export const cycleViews: Record<string, GuideView[]> = {
	"velo-gpx": [
		{
			image: "velo-profil",
			title: "Une fiche VTC avec assistance électrique",
			pins: [
				[
					1,
					3,
					8,
					94,
					35,
					"Pratique, nom, vitesse et bagages",
				],
				[
					2,
					3,
					45,
					94,
					32,
					"Assistance, capacité et charge de la batterie",
				],
			],
		},
		{
			image: "velo-gpx",
			title: "Repérer le départ, les montées et la marge de retour",
			pins: [
				[
					3,
					6,
					8,
					88,
					26,
					"Tronçon sélectionné et point de départ",
				],
				[
					4,
					6,
					43,
					88,
					17,
					"Touchez le profil pour repérer la montée",
				],
			],
		},
	],
	"velo-sections": [
		{
			image: "velo-sections",
			title: "Les sections de l’association",
			pins: [
				[
					1,
					80,
					6,
					19,
					13,
					"Créer une section",
				],
			],
		},
		{
			image: "velo-creation",
			title: "Activités et responsables d’une section",
			pins: [
				[
					2,
					1,
					22,
					32,
					61,
					"Nom et pratiques de la section",
				],
				[
					3,
					34,
					22,
					64,
					64,
					"Conseils, vocabulaire et responsables",
				],
			],
		},
	],
	"velo-pratique": [
		{
			image: "velo-pratique",
			title: "Une étape gravel et ses difficultés",
			pins: [
				[
					1,
					4,
					9,
					91,
					16,
					"Pratique et discipline",
				],
				[
					2,
					4,
					26,
					91,
					18,
					"Effort et technique",
				],
				[
					3,
					4,
					45,
					91,
					42,
					"Montée, eau, temps et passages délicats",
				],
			],
		},
	],
	"velo-calcul": [
		{
			image: "velo-calcul",
			title: "Choix du terrain dans l’éditeur",
			pins: [
				[
					1,
					29,
					37,
					42,
					22,
					"Discipline et allure",
				],
				[
					2,
					29,
					60,
					42,
					20,
					"Pistes et niveau technique",
				],
				[
					3,
					73,
					30,
					25,
					6,
					"Calculer après avoir fermé les réglages",
				],
			],
		},
	],
};
