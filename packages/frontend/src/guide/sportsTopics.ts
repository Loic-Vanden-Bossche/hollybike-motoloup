import type {
	Article, GuideView,
} from "./model";

export const sportsTopics: Article[] = [
	{
		id: "web-saison-calendrier",
		title: "Planifier ma semaine à vélo",
		section: "carnet",
		platform: "web",
		audience: "membre",
		intro: "Préparez vos séances autour des rendez-vous du club. Votre calendrier sportif reste privé.",
		steps: [
			"Ouvrez **Ma saison** puis **Calendrier**. Cliquez sur **Fixer mon objectif**, donnez-lui un nom et une date. Sélectionnez les jours où vous pouvez rouler et cliquez sur **Enregistrer mon objectif**.",
			"Choisissez une semaine avec les flèches puis **Planifier ma semaine**. HollyBike propose les matins encore libres jusqu’à votre objectif. Réglez la pratique et la durée, décochez les créneaux à écarter et cliquez sur **Ajouter les séances**.",
			"Pour composer une séance, cliquez sur **Ajouter une séance**. Choisissez le départ et le travail prévu. Découpez l’effort en blocs avec **Échauffement**, **Effort** et **Récupération**. Réglez le temps ou la distance et les répétitions. Les flèches déplacent chaque bloc.",
			"Si une balade correspond déjà à votre programme, choisissez-la dans **Sortie du club associée** puis cliquez sur **Enregistrer la séance**. Le départ suit alors celui du club.",
			"Cliquez sur un jour pour isoler ses rendez-vous, ou sur **Liste** pour parcourir les séances dans l’ordre. Utilisez **Modifier ou déplacer** pour reprendre un entraînement manqué.",
		],
		tip: "Sur une sortie du club sans entraînement, cliquez directement sur **Associer une séance**. Vous évitez ainsi deux rendez-vous au même horaire.",
		keywords: "calendrier entraînement programmer séances planifier ma semaine objectif blocs répétitions",
		related: [
			"web-saison-club",
			"training-depart",
			"web-saison-bilan",
		],
	},
	{
		id: "web-saison-bilan",
		title: "Relire une séance et noter mon ressenti",
		section: "carnet",
		platform: "web",
		audience: "membre",
		intro: "Le bilan distingue l’effort prévu, le temps réellement effectué et les mesures manquantes.",
		steps: [
			"Dans **Ma saison**, ouvrez le **Calendrier** et cliquez sur **Bilan** près de la séance terminée ou interrompue.",
			"Vérifiez le nombre de blocs terminés, puis les colonnes **Prévu**, **Réalisé** et **Écart** pour chaque répétition.",
			"Décrivez vos sensations dans **Mon ressenti · privé** puis cliquez sur **Enregistrer mon ressenti**. Cette note reste facultative.",
			"Sous **Mesure à comparer**, choisissez une donnée disponible. Les interruptions restent visibles et les valeurs absentes sont exclues des moyennes.",
			"Utilisez **Retour au calendrier** pour retrouver la suite du programme. Sur une séance à venir, **Modifier ou déplacer** laisse le bilan précédent intact.",
		],
		tip: "Une distance saisie en intérieur porte la mention **Déclaré**. Le carnet sépare ce temps d’entraînement des kilomètres mesurés dehors.",
		keywords: "bilan ressenti privé blocs interrompue intérieur capteurs répétitions",
		related: [
			"training-bilan",
			"web-saison-calendrier",
			"web-saison-fit",
		],
	},
	{
		id: "web-saison-fit",
		title: "Importer un fichier FIT sans compter deux fois la sortie",
		section: "carnet",
		platform: "web",
		audience: "membre",
		intro: "Si le téléphone et le compteur ont enregistré le même trajet, vous choisissez l’enregistrement qui comptera pour votre saison et votre matériel.",
		steps: [
			"Dans **Ma saison**, ouvrez **Mes activités** puis **Choisir un fichier FIT**. Sélectionnez le fichier de votre montre ou de votre compteur, jusqu’à 4 Mio. Vérifiez la date, la durée, la pratique et l’appareil.",
			"Sous **Comparer les enregistrements**, choisissez le trajet correspondant dans **Activités proches**. Si les deux sorties sont réellement différentes, sélectionnez **Il s’agit d’une autre activité**.",
			"Comparez les courbes et le tableau. Pour conserver la sortie déjà enregistrée, cliquez sur **Garder l’enregistrement actuel**. Le fichier d’origine reste sur votre appareil.",
			"Pour retenir le compteur, cochez la confirmation et cliquez sur **Conserver le fichier FIT**. Les deux sources restent distinctes. Si la sortie est nouvelle, choisissez **Ajouter cette activité**.",
			"Depuis le carnet, ouvrez **Mesures et export FIT** sur le trajet ou retrouvez-le dans **Mes activités**. Cliquez sur **Exporter l’activité FIT**. Pour suivre un itinéraire sur un compteur compatible, utilisez **Exporter le parcours FIT** depuis la fiche du parcours puis ouvrez le fichier avec l’application du compteur.",
		],
		tip: "Dans le filtre **Source**, **Sources écartées** retrouve les enregistrements exclus des totaux. Si le fichier est incomplet, recommencez avec un export complet de la montre.",
		keywords: "importer activité FIT montre compteur doublon téléphone exporter parcours",
		related: [
			"web-saison-bilan",
			"web-saison-ascensions",
			"web-saison-composants",
		],
	},
	{
		id: "web-saison-ascensions",
		title: "Comparer deux passages sur une montée",
		section: "carnet",
		platform: "web",
		audience: "membre",
		intro: "Comparez deux de vos propres tracés à vélo, même si les départs des sorties diffèrent.",
		steps: [
			"Ouvrez **Ma saison**, **Entraînement**, puis **Mes ascensions**. Choisissez les deux passages enregistrés en extérieur.",
			"Sur le premier trajet, indiquez les kilomètres du pied et du sommet de la montée. Cliquez sur **Comparer deux passages**.",
			"Vérifiez la distance commune puis choisissez un **Indicateur par portion**. Les courbes partent du pied de la montée. Leur légende précise la date, la pratique, l’assistance et la charge.",
			"Retrouvez chaque portion dans le tableau. La colonne **Écart (2 − 1)** soustrait la première valeur de la seconde. Une partie manquante ou non mesurée ne produit aucun écart.",
		],
		tip: "Utilisez des passages dans le même sens. Sur un tracé partiel, regardez la distance commune avant d’interpréter un changement de rythme.",
		keywords: "ascensions col comparer deux passages montée puissance pauses vitesse dénivelé",
		related: ["web-saison-fit", "web-saison-bilan"],
	},
	{
		id: "web-saison-composants",
		title: "Suivre une pièce et la transférer sur une autre monture",
		section: "carnet",
		platform: "web",
		audience: "membre",
		intro: "Une paire de roues peut passer d’un vélo à l’autre sans perdre ses kilomètres ni son historique d’entretien.",
		steps: [
			"Dans **Ma saison**, ouvrez **Matériel** puis **Composants**. Depuis le garage, **Vélos et composants** mène au même écran. Choisissez la monture ou cliquez sur **Ajouter un vélo**. Les motos proviennent du garage.",
			"Cliquez sur **Ajouter une pièce**. Indiquez son type, sa référence, sa date de pose et les échéances souhaitées en kilomètres ou en heures. Cliquez sur **Enregistrer la pièce**.",
			"Sur sa fiche, cliquez sur **Ajouter une intervention**. Renseignez la date et les travaux. Vous pouvez ajouter le coût et une référence de facture privée. Cliquez sur **Enregistrer l’intervention**.",
			"Choisissez **Transférer cette pièce**. Sélectionnez l’heure du changement et la **Destination**. Relisez le trajet de la pièce et le détail du cumul avant de cliquer sur **Confirmer le transfert**.",
			"Pour une pièce définitivement retirée, cliquez sur **Archiver**. Vérifiez la date avant de cliquer sur **Confirmer l’archivage**. Son historique restera consultable.",
		],
		tip: "Si le changement a lieu entre deux balades, donnez l’heure exacte. Les sorties de l’ancienne monture avant le transfert et celles de la nouvelle à partir de ce moment comptent pour la pièce.",
		keywords: "composants transférer pièce chaîne roues pneus plaquettes batterie entretien facture",
		related: ["web-saison-consommation", "web-saison-fit"],
	},
	{
		id: "web-saison-consommation",
		title: "Suivre mes pleins ou mes recharges et ajuster l’autonomie",
		section: "carnet",
		platform: "web",
		audience: "membre",
		intro: "Le suivi rapproche vos dépenses, le compteur kilométrique et la prévision du départ.",
		steps: [
			"Dans **Ma saison**, ouvrez **Matériel** puis **Consommation**. Choisissez la moto ou le vélo à assistance électrique. **Ajouter un vélo** prépare ici un vélo électrique. Pour un vélo sans assistance, ouvrez **Composants**.",
			"Cliquez sur **Ajouter un relevé**. Indiquez la date, le compteur et la dépense. À moto, donnez les litres et cochez **Plein complet** seulement si vous avez fait le plein. À vélo, indiquez les niveaux avant et après la recharge et, si vous la connaissez, l’énergie en Wh.",
			"Ajoutez éventuellement votre prévision pour le départ suivant puis cliquez sur **Enregistrer le relevé**. Relisez le dernier calcul, l’écart avec la prévision et le **Coût estimé par trajet**.",
			"Pour reprendre la consommation calculée sur la fiche de la monture, cliquez sur **Ajuster le profil** puis **Confirmer l’ajustement**. Les sorties passées restent inchangées.",
		],
		tip: "À moto, le calcul attend deux pleins complets séparés par des kilomètres. À vélo, laissez vide une énergie inconnue. Les dépenses sont comptées même si la consommation ne peut pas encore être calculée.",
		keywords: "recharges pleins partiels consommation autonomie dépense VAE énergie litres",
		related: ["web-saison-composants", "web-saison-fit"],
	},
	{
		id: "web-saison-club",
		title: "Préparer ou choisir une séance du club",
		section: "club",
		platform: "web",
		audience: "membre",
		intro: "Les inscrits peuvent rouler à des rythmes différents autour d’un objectif commun. Choisir une variante et partager son résultat sont deux décisions séparées.",
		steps: [
			"Depuis **Ma saison**, ouvrez **Club** puis **Séances du club**. Sélectionnez votre **Sortie du club**. Si vous venez de sa fiche, **Retour à la sortie** la rouvre. Si elle n’est plus disponible, choisissez une autre sortie avant de continuer.",
			"Si vous encadrez cette sortie, cliquez sur **Préparer une séance**. Indiquez l’objectif commun et préparez deux à six variantes avec durée, pratique, matériel et point de retour. Vérifiez-les avant de cliquer sur **Publier les variantes**. Le premier choix d’un membre verrouille ces fiches.",
			"Comparez les variantes puis cliquez sur **Choisir ma séance**. L’encadrant voit votre participation et la variante choisie. Votre trace, vos capteurs et votre ressenti restent privés.",
			"Pour organiser votre entraînement personnel, cliquez sur **Préparer ma séance au calendrier**. Vérifiez les blocs et cliquez sur **Enregistrer la séance**.",
			"Si vous le souhaitez, indiquez une durée en secondes dans **Mon résultat · facultatif** puis cliquez sur **Partager ma durée**. **Retirer le partage** supprime cette information pour l’encadrant.",
		],
		tip: "Changer de variante ou retirer votre choix efface la durée partagée. Corrigez séparément la séance déjà enregistrée dans votre calendrier personnel.",
		keywords: "séance collective club variantes encadrant choisir ma séance niveaux partager durée",
		related: ["web-saison-calendrier", "web-saison-defis"],
	},
	{
		id: "web-saison-defis",
		title: "Contribuer à un défi coopératif",
		section: "club",
		platform: "web",
		audience: "membre",
		intro: "Deux personnes peuvent reconnaître la même liaison. La découverte compte une fois pour le groupe et chacune peut faire reconnaître sa participation.",
		steps: [
			"Dans **Ma saison**, ouvrez **Club** puis **Défis**. Consultez la pratique et les **Découvertes du club**. Si vous avez accès à **Créer un défi**, indiquez le titre, la pratique et le nombre visé puis cliquez sur **Publier le défi**.",
			"Cliquez sur **Proposer ma contribution** et saisissez le nom du lieu ou de la liaison. Seul ce nom sert à la découverte collective.",
			"Vérifiez **Total prévu**. Si un autre membre a déjà proposé le même lieu, le total ne change pas. Cliquez sur **Valider ma contribution**.",
			"Relisez **Mes contributions** sur la fiche. La mention **Badge obtenu** indique le badge qui vous a été attribué.",
		],
		tip: "Les noms des lieux sont visibles par le club. Évitez les adresses privées. Aucun tracé ni classement de vitesse n’est publié.",
		keywords: "défi coopératif contribution liaison découverte badge objectif commun",
		related: ["web-saison-club", "web-saison-recit"],
	},
	{
		id: "web-saison-recit",
		title: "Composer le récit de saison avec les accords des inscrits",
		section: "club",
		platform: "web",
		audience: "membre",
		intro: "Le livre imprimable est réservé aux personnes inscrites à toutes les sorties retenues. Les mesures sportives et les ressentis en sont exclus.",
		steps: [
			"Ouvrez **Ma saison**, **Club**, **Récit de saison**, puis choisissez l’année dans **Édition**.",
			"Sous **Mes autorisations**, décidez séparément pour chaque photo, trace ou crédit. **Autoriser cet élément** permet aux autres inscrits de le proposer dans un livre. **Retirer l’accord** empêche sa réutilisation dans les prochains exports.",
			"Donnez un titre au livre et cochez jusqu’à douze sorties terminées. Les flèches changent l’ordre des chapitres. Vous pouvez ajouter les totaux de défis du club.",
			"Dans **Montage du livre**, cochez les éléments autorisés à inclure dans chaque chapitre puis cliquez sur **Prévisualiser le montage**. Contrôlez les tracés, les photos et les crédits.",
			"Vérifiez les destinataires. Cochez **Je valide ce montage pour les inscrits communs** puis cliquez sur **Exporter le livre**. Ouvrez le fichier HTML dans un navigateur pour le lire ou l’imprimer.",
		],
		tip: "Si les accords changent, vérifiez la sélection et relancez l’aperçu. Les fichiers déjà distribués restent hors du contrôle de HollyBike.",
		keywords: "récit de saison livre HTML souvenir accords autorisations montage export crédit",
		related: ["web-saison-defis", "web-saison-club"],
	},
];

const pin = (...values: GuideView["pins"][number]) => values;
export const sportsViews: Record<string, GuideView[]> = {
	"web-saison-calendrier": [
		{
			image: "web-saison-calendrier",
			title: "Une semaine entre séances personnelles et sorties du club",
			pins: [
				pin(1, 46, 27, 10.1, 4.9, "Rouvrez ici la date de votre objectif et vos disponibilités."),
				pin(2, 81.5, 46.5, 15, 5.7, "Vérifiez les créneaux libres avant de les ajouter."),
				pin(3, 66.8, 46.5, 14.2, 5.7, "Créez une séance à l’horaire de votre choix."),
				pin(5, 26.4, 46.6, 4.8, 5.5, "Passez à la liste chronologique."),
			],
		},
	],
	"web-saison-bilan": [
		{
			image: "web-saison-bilan",
			title: "Les quatre blocs réalisés et la note personnelle de Nora",
			pins: [
				pin(2, 19.5, 28.1, 7.7, 3.2, "Les quatre blocs ont été terminés."),
				pin(3, 19.5, 81.8, 15.3, 5, "Enregistrez votre ressenti sans le partager."),
				pin(4, 19.5, 89.5, 76.9, 4.9, "Choisissez une mesure pour examiner sa courbe."),
				pin(5, 35, 81.8, 13.2, 5, "Revenez au calendrier pour organiser la suite."),
			],
		},
	],
	"web-saison-fit": [
		{
			image: "web-saison-import",
			title: "Le fichier du compteur et la sortie déjà enregistrée sur le téléphone",
			pins: [pin(1, 20.6, 34, 26, 10.4, "Relisez les informations du fichier avant de l’importer."), pin(2, 19.5, 54.3, 77, 5.8, "Vérifiez qu’il s’agit bien du même trajet.")],
		},
		{
			image: "web-saison-fit",
			title: "Le compteur dispose ici de mesures absentes du téléphone",
			pins: [pin(3, 19.5, 88.4, 18.1, 5.8, "Annulez l’ajout pour garder les données actuelles."), pin(4, 19.5, 81.8, 14.7, 5.8, "Confirmez votre choix pour retenir le compteur dans les cumuls.")],
		},
	],
	"web-saison-ascensions": [
		{
			image: "web-saison-ascensions",
			title: "Les limites de la montée sur le premier trajet",
			pins: [pin(1, 19.5, 38.8, 77, 5.7, "Choisissez vos deux passages dans le même sens."), pin(2, 19.5, 55, 17.4, 5.7, "Lancez la comparaison sur la portion choisie.")],
		},
		{
			image: "web-saison-courbes",
			title: "La courbe en pointillés s’interrompt sur une partie de la montée",
			pins: [pin(3, 20.5, 69.3, 25.8, 7, "Vérifiez les différences d’assistance et de charge."), pin(4, 89.7, 80, 6.7, 13, "Lisez ici les écarts entre les deux passages.")],
		},
	],
	"web-saison-composants": [
		{
			image: "web-saison-composants",
			title: "Deux pièces suivies sur le même vélo",
			pins: [
				pin(1, 19.5, 36.9, 77, 5.7, "Choisissez la monture qui porte actuellement la pièce."),
				pin(2, 84.6, 46, 13.8, 5.9, "Renseignez le composant et sa première date de pose."),
				pin(3, 19.5, 84.5, 16.7, 5.8, "Enregistrez un entretien sur la bonne pièce."),
				pin(4, 36.4, 84.5, 15.8, 5.8, "Préparez le transfert des roues."),
			],
		},
		{
			image: "web-saison-transfert",
			title: "Le cumul des roues suivra le vélo de destination",
			pins: [pin(4, 20.5, 63.4, 34.6, 16.8, "Vérifiez la destination et le cumul conservé.")],
		},
	],
	"web-saison-consommation": [
		{
			image: "web-saison-consommation",
			title: "Autonomie d’un vélo électrique après deux recharges",
			pins: [
				pin(1, 19.5, 36.8, 77, 5.8, "Le formulaire dépend de la monture choisie."),
				pin(2, 83.1, 48.8, 13.5, 5.9, "Saisissez les informations d’une nouvelle recharge."),
				pin(3, 20.6, 68.7, 28, 6.6, "La distance réelle dépasse ici la prévision de trois kilomètres."),
				pin(4, 20.7, 78.6, 10.9, 5.8, "Confirmez l’ajustement pour utiliser la nouvelle consommation."),
			],
		},
	],
	"web-saison-club": [
		{
			image: "web-saison-club",
			title: "Deux variantes pour la sortie autour du lac",
			pins: [
				pin(1, 19.5, 34.6, 77, 5.8, "Ouvrez la sortie qui vous intéresse."),
				pin(3, 59.3, 69.6, 10.6, 4, "Nora a choisi la variante Endurance."),
				pin(4, 19.5, 78.6, 19.2, 5.9, "Reprenez la variante dans votre calendrier personnel."),
			],
		},
	],
	"web-saison-defis": [
		{
			image: "web-saison-defis",
			title: "Une cinquième découverte en attente de confirmation",
			pins: [
				pin(1, 20.7, 55.2, 33.9, 4.7, "Dépliez la liste des quatre villages déjà reconnus."),
				pin(2, 19.5, 70.3, 36.4, 6, "Donnez le nom du village."),
				pin(3, 19.5, 90, 14.7, 5.8, "Validez si le total prévu correspond à votre découverte."),
			],
		},
	],
	"web-saison-recit": [
		{
			image: "web-saison-recit",
			title: "Des accords séparés pour chaque tracé et chaque crédit",
			pins: [pin(1, 89.8, 30.2, 6.9, 5.8, "Choisissez l’année des sorties."), pin(2, 81.4, 81.5, 14.1, 5.8, "Autorisez uniquement le crédit de cette sortie.")],
		},
		{
			image: "web-saison-montage",
			title: "Deux sorties, une trace, un crédit et un défi",
			pins: [pin(3, 19.6, 36, 22.2, 20.5, "Cochez les sorties qui formeront les chapitres."), pin(4, 46.1, 82.7, 50.5, 5.8, "Vérifiez les accords actuels sur les éléments choisis.")],
		},
		{
			image: "web-saison-livre",
			title: "L’aperçu du livre et la validation de ses destinataires",
			pins: [pin(5, 19.5, 78.5, 28, 10, "Confirmez les destinataires avant de télécharger le livre.")],
		},
	],
};
