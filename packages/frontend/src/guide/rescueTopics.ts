import type {
	Article, GuidePin, GuideView,
} from "./model";

export const rescueTopics: Article[] = [
	{
		id: "cols-couverture",
		section: "preparer",
		title: "Vérifier où le téléphone pourra calculer un détour",
		intro: "Dans un col sans réseau, la carte peut s’afficher alors qu’il manque une route pour rejoindre le groupe. Téléchargez les routes utiles et faites un essai avant le départ.",
		audience: "membre",
		platform: "android",
		steps: [
			"Dans **Explorer**, ouvrez **Sorties hors connexion**, puis la sortie ou la journée téléchargée. Dépliez **Couverture hors connexion**.",
			"Lisez les trois lignes et leurs dates. **Tracé** indique le parcours enregistré, **Fond de carte** les environs visibles et **Recalcul** les routes utilisables pour chercher une liaison sur ce téléphone.",
			"Dans **Zone de secours**, choisissez **500 m**, **1,5 km** ou **3 km** de chaque côté du tracé et des variantes publiées. Comparez **Volume estimé** et **Espace libre**, puis touchez **Télécharger la zone**. Pour une zone existante, utilisez **Actualiser la zone** ou choisissez plus large puis **Étendre la zone**.",
			"Touchez **Tester la couverture**. Le téléphone contrôle les parcours enregistrés et simule quelques écarts. Si vous lisez « 0/3 écarts vérifiés », aucun des trois essais n’a confirmé de retour possible.",
			"Ouvrez **Voir les zones** et touchez une ligne pour centrer l’aperçu sur le problème. Touchez **Voir tout le parcours** pour retrouver la vue d’ensemble. Pour les routes manquantes, essayez **Compléter le téléchargement**. Pour le fond de carte, revenez à la sortie et utilisez **Actualiser la copie**. Refaites le test avant de partir.",
		],
		tip: "Le serveur reçoit les carrés de carte demandés. Pour libérer de l’espace, choisissez une largeur inférieure puis **Réduire la zone**, ou touchez **Retirer les routes de calcul**. Vérifiez la conséquence avant de confirmer. **Annuler** garde les routes actuelles. La carte, le tracé et le journal GPS restent disponibles dans les deux cas.",
		keywords: "zone blanche secours carte partielle hors ligne col couverture routes recalcul OpenStreetMap plan B",
		related: [
			"moto-hors-ligne",
			"cols-detour",
			"plan-b",
		],
	},
	{
		id: "cols-detour",
		section: "guidage",
		title: "Rejoindre le tracé ou ajouter une pause sans réseau",
		intro: "Vous avez raté une bifurcation ou la route est barrée. Arrêtez-vous et attendez une position GPS précise. Le téléphone peut chercher un autre passage dans la zone téléchargée pour votre pratique.",
		audience: "membre",
		platform: "android",
		steps: [
			"Pendant le guidage, ouvrez **Trajet**, puis repérez **Guidage hors connexion**. Activez **Recalcul local automatique** pour les prochains écarts. Après un écart confirmé, vous pouvez aussi toucher **Comparer les retours**, vérifier les étapes sautées et choisir **Suivre cette liaison**. **Reprendre le tracé initial** annule la liaison.",
			"Sur le parcours, dépliez **Pauses**. Sous **Type de pause**, choisissez le lieu recherché. À moto, **Station** permet de choisir le **Carburant**. Pour trouver de l’eau, choisissez **Fontaine**. À vélo, vous pouvez aussi chercher une **Pompe** ou une **Recharge**. Touchez **Chercher sur ce téléphone**.",
			"Comparez la date des données, la liaison en pointillés et le temps ajouté au trajet. Touchez **Ajouter la pause** pour suivre le détour. **Liaison indisponible** signifie que le téléphone n’a pas trouvé de passage avec les routes disponibles.",
			"Devant une fermeture, touchez **Conditions · Passage bloqué**. Dépliez le tronçon concerné et vérifiez le passage indiqué entre les deux intersections avant de toucher **Éviter ce tronçon**. L’exclusion reste sur ce téléphone jusqu’à la fin du guidage. Vous pouvez l’annuler avec **Retirer les exclusions**.",
			"À vélo, si vous avez enregistré le chemin parcouru, ouvrez **Retour sur la trace** puis **Examiner le retour**. Si les données du trajet et les sens de circulation le permettent, choisissez **Guider jusqu’à l’embranchement**.",
		],
		tip: "Avec **Position à confirmer** ou **Hors zone de calcul**, gardez le tracé initial comme repère. Les accès et les fermetures peuvent avoir changé depuis le téléchargement. Respectez la signalisation sur place.",
		keywords: "détour hors ligne secours déviation route barrée passage bloqué blocage recalcul local retour sur ses pas demi-tour embranchement carburant atelier hébergement eau vélo moto",
		related: [
			"cols-couverture",
			"moto-gps",
			"moto-auto-hors-ligne",
			"moto-conditions",
		],
	},
];

const pin = (...values: GuidePin) => values;

export const rescueViews: Record<string, GuideView[]> = {
	"cols-couverture": [
		{
			image: "cols-couverture",
			title: "Le tracé est enregistré et le fond de carte est partiel",
			pins: [
				pin(1, 8, 9.5, 84, 6, "Version et taille de la zone de secours"),
				pin(2, 7.7, 37, 84.6, 18.5, "Vérifier chaque date séparément"),
				pin(3, 7.7, 64.5, 84.6, 11.5, "Choisir la largeur selon l’espace disponible"),
				pin(4, 7.7, 90.9, 84.6, 5.7, "Essayer des retours avant de partir"),
			],
		},
		{
			image: "cols-largeur",
			title: "Une zone sans route et trois essais de retour infructueux",
			pins: [pin(4, 7.7, 35, 84.6, 8, "Nombre de retours vérifiés"), pin(5, 7.7, 43.4, 84.6, 6.5, "Situer les zones à vérifier")],
		},
	],
	"cols-detour": [
		{
			image: "cols-pauses",
			title: "Recherche d’une station proposant du SP98",
			pins: [
				pin(1, 7.7, 20.5, 84.6, 10, "Chercher automatiquement un retour après un écart"),
				pin(2, 7.7, 39, 84.6, 28.5, "Choisir la pause et le carburant"),
				pin(4, 7.7, 76, 84.6, 5.7, "Chercher un autre passage"),
			],
		},
		{
			image: "cols-detour",
			title: "Une minute de plus pour la première station, aucune liaison pour la seconde",
			pins: [pin(2, 7.7, 25.1, 84.6, 5.7, "Rechercher dans les lieux enregistrés"), pin(3, 11.8, 73.3, 76.4, 5.7, "Suivre la liaison en pointillés")],
		},
	],
};
