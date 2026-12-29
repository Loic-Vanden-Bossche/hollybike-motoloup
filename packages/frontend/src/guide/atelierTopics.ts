import type {
	Article, GuideView,
} from "./model";

export const atelierTopics: Article[] = [
	{
		id: "web-collections",
		section: "carnet",
		title: "Relier des lieux et partager une sélection privée",
		intro: "Préparez une liste de cols, villages ou voies vertes. Vous choisissez les lieux visibles par les personnes qui recevront votre lien.",
		audience: "membre",
		platform: "web",
		steps: [
			"Dans votre espace personnel, ouvrez **Carte et badges** puis **Collections**. Cliquez sur **Créer une collection**, donnez-lui un nom et cliquez sur **Créer**.",
			"Choisissez **Ajouter un lieu**. Entrez son nom, son type et ses coordonnées ou cliquez sur **Choisir un lieu du club**. Vérifiez le repère puis cliquez sur **Ajouter à la collection**. Depuis la fiche d’un lieu du club, **Ajouter à une collection** préremplit ces champs.",
			"Utilisez les flèches pour régler l’ordre des lieux. Cochez entre deux et dix points puis cliquez sur **Relier ces lieux**. Le premier point coché sert de départ et de retour. Réglez la pratique et les pauses, puis cliquez sur **Chercher une boucle**. Examinez la durée et les kilomètres avant de choisir **Exporter GPX**.",
			"Pour partager des lieux, cochez uniquement ceux que vous voulez montrer et cliquez sur **Aperçu du partage**. Vérifiez la carte, les noms et les coordonnées. Cliquez sur **Retirer de l’aperçu** pour exclure un lieu privé.",
			"Cliquez sur **Créer le lien** puis **Copier le lien**. Toute personne disposant du lien peut consulter les lieux retenus. Utilisez **Retirer le lien** pour fermer l’accès.",
		],
		tip: "Une modification de la collection retire son lien actuel. Pour changer la sélection visible, vérifiez un nouvel aperçu puis cliquez sur **Remplacer le lien**.",
		keywords: "collections privées points de vue village col voie verte lien lieux favoris",
		related: [
			"web-boucle",
			"web-lieux",
			"atelier-collections",
		],
	},
	{
		id: "web-creneaux",
		section: "preparer",
		title: "Comparer les créneaux de départ de plusieurs tracés",
		intro: "Pour choisir entre deux heures de départ, regardez la pluie, le vent et les rafales prévus au moment où vous atteindrez chaque passage.",
		audience: "membre",
		platform: "web",
		steps: [
			"Sur la fiche d’une balade du club à laquelle vous participez, ouvrez **Contributions et observations** pour l’étape voulue. Sélectionnez **Créneaux météo**. Depuis les outils du parcours, vous pouvez aussi ouvrir **Météo** puis **Comparer les tracés**.",
			"Renseignez la date et l’heure de chaque départ. Pour essayer jusqu’à quatre créneaux, cliquez sur **Ajouter une heure**. Lancez **Simuler cet horaire**. Quelques points arrondis sont envoyés à Open-Meteo.",
			"Vérifiez la date de consultation. Sélectionnez une case à la rencontre du trajet et du départ souhaités. Sur un petit écran, changez d’abord l’horaire dans **Comparer à ce départ**.",
			"Sous la carte, lisez les passages dans l’ordre. Cliquez sur une ligne pour situer le vent de face, un passage exposé ou la pluie. **Non couvert** indique une prévision manquante.",
		],
		tip: "La simulation laisse les horaires publiés et les images du radar inchangés. Depuis les résultats d’une recherche de boucle, utilisez **Comparer les créneaux** pour essayer les variantes proposées.",
		keywords: "créneaux rafales pluie vent de face prévisions simulateur",
		related: [
			"web-meteo",
			"web-contributions",
			"web-boucle",
			"atelier-creneaux",
		],
	},
	{
		id: "web-contributions",
		section: "gestion",
		title: "Proposer et comparer une variante de parcours",
		intro: "Une proposition concerne une étape du programme. Elle garde le trajet publié disponible et permet de discuter des changements avec le club.",
		audience: "membre",
		platform: "web",
		steps: [
			"Dans **Mes balades**, ouvrez une sortie du club où vous êtes inscrit. Sous **Programme**, cliquez sur **Contributions et observations**. Dans le back-office, utilisez **L’atelier de parcours** dans l’itinéraire ou **Contributions** depuis le roadbook.",
			"Vérifiez **Étape du programme**. L’onglet et l’étape restent sélectionnés après actualisation. Pour revenir à la fiche, cliquez sur le nom de la sortie. L’organisateur peut choisir le **Responsable de cette étape**. Pour préciser une remarque, saisissez le kilomètre et le commentaire puis cliquez sur **Commenter**.",
			"Cliquez sur **Proposer une variante**. Choisissez un **Parcours du club** et expliquez votre proposition. Si vous modifiez les pauses, saisissez les minutes dans l’ordre des passages, y compris les zéros au départ et à l’arrivée. Cliquez sur **Envoyer la proposition**.",
			"Sélectionnez une contribution. Dans **Historique du roadbook**, alternez **Actuel** et **Proposition** pour comparer les tracés. Regardez la durée avec les pauses, la distance et les groupes touchés. Si plusieurs variantes concernent cette étape, examinez-les tour à tour.",
		],
		tip: "Si le parcours a changé, relisez la nouvelle version. Vous pourrez proposer de nouveau votre changement sur cette base. Seul un responsable autorisé peut publier.",
		keywords: "atelier contributions variantes étape relecture commentaire kilomètre concurrentes",
		related: [
			"web-historique",
			"web-observations",
			"web-creneaux",
		],
	},
	{
		id: "web-observations",
		section: "club",
		title: "Signaler des travaux ou confirmer l’état d’un chemin",
		intro: "Un constat de terrain aide le groupe à préparer son passage. Il décrit la situation à une date donnée et ne vaut jamais autorisation d’accès.",
		audience: "membre",
		platform: "web",
		steps: [
			"À l’arrêt, ouvrez **Contributions et observations** pour une étape de votre sortie, puis **Observations**. Vérifiez l’étape choisie.",
			"Sous **État des chemins**, indiquez le type de constat et la pratique concernée. Décrivez le problème, par exemple une barrière ou une fontaine tarie. Placez le repère sur la carte ou entrez les coordonnées si vous les connaissez. Cliquez sur **Ajouter une observation**.",
			"Relisez les observations du groupe. Vérifiez la source, la date et la position. **À revérifier** signifie qu’une nouvelle vérification est nécessaire. Selon la note, vous pouvez aussi choisir **Voir la photo** ou **Écouter le mémo**.",
			"Si vous avez vérifié la situation sur place et que le bouton est disponible, cliquez sur **Actualiser l’observation**. Corrigez le texte au besoin, cochez **Obstacle résolu** s’il a disparu puis cliquez sur **Confirmer le constat**.",
		],
		keywords: "travaux portage boue barrière eau chemin observation reconnaissance expiration",
		related: ["web-contributions", "web-conditions"],
	},
	{
		id: "web-repetition",
		section: "organiser",
		title: "Simuler la journée de plusieurs groupes",
		intro: "Comparez les horaires de départ, les temps de pause et l’autonomie de chaque groupe avant la sortie. Ces essais restent privés.",
		audience: "organisateur",
		platform: "web",
		steps: [
			"Dans l’itinéraire de votre sortie, choisissez **Aperçu du programme**. Cliquez sur **Simuler la journée** pour afficher les groupes et leurs passages.",
			"Ajustez le **Décalage** en minutes par rapport au départ de la sortie, l’allure, l’autonomie et la pause supplémentaire. Utilisez **Comparer un groupe** pour ajouter un autre scénario.",
			"Relancez **Simuler la journée**. Comparez les barres des groupes sur la même échelle. Cliquez sur l’étape signalée pour relire ses horaires et les réglages du groupe concerné.",
			"Essayez un autre décalage si un rendez-vous risque d’être manqué. Pour recommencer avec les groupes de la sortie, cliquez sur **Revenir au programme**.",
		],
		tip: "Ces essais laissent les invitations, les alertes et les horaires du groupe inchangés.",
		keywords: "répétition programme horaires décalage autonomie simulation ravitaillement",
		related: ["web-contributions", "web-creneaux"],
	},
	{
		id: "web-historique",
		section: "gestion",
		title: "Publier une version du roadbook et retrouver le GPX précédent",
		intro: "Avant le départ, vérifiez les changements proposés pour chaque étape. Vous pouvez conserver la version précédente pour la consulter ou la proposer de nouveau.",
		audience: "organisateur",
		platform: "web",
		steps: [
			"Ouvrez **L’atelier de parcours** et sélectionnez une étape. Sous **Contributions**, choisissez la variante à relire. Comparez la durée avec les pauses, les arrêts supprimés et les groupes concernés.",
			"Regardez les autres propositions pour cette portion. Cliquez sur **Approuver la variante** pour la retenir ou sur **Refuser** pour l’écarter. L’approbation seule garde le parcours publié en place.",
			"Cliquez sur **Publier cette version**. Relisez le récapitulatif puis confirmez. Si une autre version vient d’être publiée, comparez-la avant de reprendre votre proposition.",
			"Dans **Historique du roadbook**, cliquez sur **GPX** en vérifiant la pratique et le numéro de version. Demandez aux membres de télécharger la nouvelle copie avant de partir.",
			"Cliquez sur une ancienne version pour la comparer et obtenir son GPX. **Proposer cette version** permet de la soumettre à une nouvelle relecture.",
		],
		tip: "Si la sortie est en cours, passez par le plan B collectif pour décider à l’arrêt.",
		keywords: "publier version historique GPX approuver refuser restaurer ancienne copie",
		related: ["web-contributions", "web-prevu"],
	},
	{
		id: "web-prevu",
		section: "organiser",
		title: "Comparer le prévu et le réalisé pour la prochaine édition",
		intro: "Après la sortie, comparez les horaires, le temps de roulage, les pauses et les dépenses avant de préparer une nouvelle date.",
		audience: "organisateur",
		platform: "web",
		steps: [
			"Dans le **Bilan de la sortie** terminée, cliquez sur **Prévu et réalisé**. Vérifiez le nombre d’étapes couvertes. Choisissez l’étape à examiner.",
			"Sur la carte, votre propre trajet apparaît en pointillés s’il est disponible. Cliquez sur le nom d’une pause pour repérer son emplacement. Consultez la colonne **Écart** et le nombre de relevés. Une mesure absente reste inconnue.",
			"Sous **Préparer la prochaine édition**, renseignez **Nouveau départ**. Cochez uniquement les corrections à reprendre pour le budget, les pauses et la durée. Pour adapter la durée, il faut un temps mesuré sur chaque étape et un total positif.",
			"Cliquez sur **Créer le brouillon**. Relisez les horaires du nouveau programme avant de le publier.",
		],
		tip: "Les noms des participants, leurs positions, leurs confirmations et leurs soldes restent dans la sortie d’origine.",
		keywords: "bilan écarts mesure prévu réalisé prochaine édition budget brouillon",
		related: [
			"web-repetition",
			"web-historique",
			"web-etapes",
		],
	},
];

const pin = (...values: GuideView["pins"][number]) => values;
export const atelierViews: Record<string, GuideView[]> = {
	"web-collections": [
		{
			image: "web-atelier-collections",
			title: "Une collection de quatre lieux autour d’Annecy",
			pins: [pin(1, 19.7, 26.4, 17.4, 5.2, "Dépliez « Créer une collection » pour commencer une nouvelle liste."), pin(2, 60.2, 64.1, 36.3, 16.4, "Choisissez un lieu du club ou saisissez son nom sous la carte.")],
		},
		{
			image: "web-atelier-share",
			title: "Seuls trois des quatre lieux sont proposés au partage",
			pins: [
				pin(3, 19.5, 85.3, 11.2, 5.4, "Pour calculer une boucle privée, cliquez sur « Relier ces lieux »."),
				pin(4, 83.8, 60.2, 13, 6, "Vous pouvez encore retirer ce point avant de créer le lien."),
				pin(5, 60.2, 78.9, 9.5, 5.5, "Créez le lien une fois la liste de droite vérifiée."),
			],
		},
	],
	"web-creneaux": [
		{
			image: "web-atelier-timetable",
			title: "Deux départs possibles pour trois parcours",
			pins: [
				pin(1, 29.8, 24.7, 10.1, 5.6, "Dans l’atelier, choisissez « Créneaux météo »."),
				pin(2, 44.6, 50.1, 12.8, 5.2, "Relancez la simulation après avoir modifié les heures."),
				pin(3, 60.4, 63.6, 35.5, 10.1, "Cliquez sur cette case pour examiner le tour du lac au second départ."),
			],
		},
	],
	"web-contributions": [
		{
			image: "web-atelier-review",
			title: "Deux variantes pour la même étape",
			pins: [
				pin(2, 78.7, 18.5, 19.6, 5.3, "Vérifiez que la portion sélectionnée correspond à votre proposition."),
				pin(3, 19.7, 74.4, 22.2, 5.5, "Ouvrez le formulaire pour choisir un tracé de la bibliothèque."),
				pin(4, 46.5, 41.5, 14.4, 5.3, "Passez de l’original à la proposition en conservant le même cadrage."),
			],
		},
	],
	"web-observations": [
		{
			image: "web-atelier-notes",
			title: "Les travaux signalés près de la voie verte",
			pins: [
				pin(1, 27.1, 24.5, 9.9, 5.2, "Choisissez « Observations » pour retrouver l’état des chemins."),
				pin(2, 19.8, 45.4, 21.9, 16.1, "Précisez le type de constat et la pratique concernée."),
				pin(3, 47.4, 72.6, 47.7, 8.5, "Contrôlez la source du signalement et la date de vérification."),
				pin(4, 47.3, 84.9, 48, 5.7, "Ouvrez le constat pour le confirmer, le corriger ou signaler sa résolution."),
			],
		},
	],
	"web-repetition": [
		{
			image: "web-atelier-rehearsal",
			title: "Un ravitaillement à prévoir dans le groupe Loisir",
			pins: [
				pin(1, 19.7, 43.8, 12.5, 5.2, "Calculez les heures de passage de chaque groupe."),
				pin(2, 21, 32.2, 17.8, 8.6, "Essayez un autre décalage pour le groupe Sport."),
				pin(3, 20.2, 65.2, 75.6, 10.6, "Ouvrez le passage signalé en jaune pour revoir l’autonomie du groupe."),
			],
		},
	],
	"web-historique": [
		{
			image: "web-atelier-history",
			title: "La variante approuvée et la version de repli",
			pins: [
				pin(1, 46.4, 48.5, 28.1, 10.9, "Vérifiez le temps ajouté, les kilomètres et les groupes touchés."),
				pin(2, 46.3, 60.8, 49.8, 8.5, "Consultez la proposition concurrente avant de décider."),
				pin(3, 46.5, 70.7, 13.3, 5.3, "Ouvrez la confirmation de publication."),
				pin(4, 46.5, 76.9, 13.3, 5.2, "Le bouton GPX indique ici la pratique Gravel et la version 2."),
				pin(5, 46.3, 86.9, 49.7, 8.8, "Sélectionnez la version 1 pour la comparer au parcours actuel."),
			],
		},
	],
	"web-prevu": [
		{
			image: "web-atelier-report",
			title: "Le trajet prévu et votre enregistrement",
			pins: [pin(1, 19.4, 36.3, 25.8, 6.5, "Choisissez l’étape à examiner.")],
		},
		{
			image: "web-atelier-next",
			title: "Les écarts mesurés et les choix du prochain brouillon",
			pins: [
				pin(2, 80.4, 27.4, 15.4, 28.9, "Comparez ici les minutes, les kilomètres et les dépenses."),
				pin(3, 19.8, 70.6, 48, 19.7, "Fixez un nouveau départ et cochez les corrections à conserver."),
				pin(4, 19.6, 90.2, 13.7, 5.3, "Ce bouton devient disponible après la saisie d’une date future."),
			],
		},
	],
};
