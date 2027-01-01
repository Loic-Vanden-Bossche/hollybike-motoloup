import type {
	Article, GuidePin, GuideView,
} from "./model";

const pin = (...values: GuidePin) => values;

export const voyageTopics: Article[] = [
	{
		id: "voyage-dossier",
		section: "preparer",
		platform: "android",
		audience: "membre",
		title: "Emporter mes billets et mon dossier de voyage",
		intro: "Préparez vos documents avec une connexion avant chaque journée. Les billets personnels et les renseignements du groupe restent séparés.",
		steps: [
			"Dans **Le grand voyage**, ouvrez **Ma journée** puis **Mes documents**. Choisissez la date dans **Journée**. Vous pouvez aussi passer par **Télécharger la journée** puis **Mes documents**.",
			"Touchez **Ajouter un document**. Renseignez le **Titre** et ouvrez **Type de document** pour choisir par exemple **Billet** ou **Adresse**. Remplissez **Adresse ou note** ou touchez **Choisir un fichier à la place**. Sélectionnez un PDF, un JPEG ou un PNG de 3 Mo maximum.",
			"Par défaut, le document indique **Pour moi uniquement**. Si vous organisez le voyage, activez **Pour le groupe** uniquement pour une information destinée à tous les inscrits. Touchez **Enregistrer**.",
			"Touchez **Préparer mon dossier**. Vérifiez le nombre de pièces à actualiser et leur taille, puis choisissez **Télécharger**. Le programme, les solutions de repli et les cartes sont aussi demandés. Contrôlez séparément la disponibilité des cartes.",
			"Dans **Mes téléchargements**, ouvrez **Mes documents** pour le voyage concerné. Repérez la mention **Disponible hors connexion**, puis touchez **Ouvrir**. Faites cet essai avant le départ. Si une nouvelle version manque, **Ouvrir la copie** donne accès à la dernière version enregistrée.",
			"Une fois le réseau revenu, touchez **Vérifier mes droits** et **Actualiser** sur les pièces concernées. Pour libérer de la place, choisissez **Effacer les copies du voyage**. Les documents du serveur et les cartes sont conservés.",
		],
		tip: "Un retrait ne peut pas atteindre un téléphone déconnecté. Ne partagez jamais un billet nominatif ou un code privé avec le groupe. Une copie est liée au compte utilisé pour le téléchargement.",
		keywords: "documents billets train traversée ferry PDF hors connexion mode avion dossier adresse prestataire repli",
		related: [
			"moto-voyage",
			"moto-hors-ligne",
			"grand-trip-participation",
		],
	},
	{
		id: "voyage-prestation",
		section: "organiser",
		platform: "android",
		audience: "organisateur",
		title: "Répartir une dépense selon les présences",
		intro: "Partez des places confirmées pour un repas, une chambre ou une activité. Corrigez la liste avant de figer les parts.",
		steps: [
			"Depuis **Ma journée**, ouvrez **Mes remboursements** puis **Ajouter une dépense**. Vous pouvez aussi partir de la gestion des dépenses du groupe.",
			"Indiquez le montant total. Touchez **Prestation**, puis choisissez le repas ou l’activité à la bonne date. Vérifiez le nombre d’inscrits indiqué sous son nom. Seules les personnes confirmées sont proposées.",
			"Touchez **Payé par** pour choisir la personne qui a avancé le montant. Cochez les personnes réellement présentes et retirez les absentes. Utilisez **Parts égales**, **Individuelle** ou **Sur mesure**. Dans ce dernier cas, indiquez chaque montant au centime près.",
			"Touchez **Vérifier la répartition**. Relisez le payeur et la part de chacun. Pour 10,01 € à trois, deux personnes ont une part de 3,34 € et la troisième une part de 3,33 €.",
			"Touchez **Enregistrer**. Si les présences changent ensuite, la dépense conserve ses parts. Pour corriger une erreur, ouvrez la dépense et vérifiez à nouveau les bénéficiaires avant de valider.",
		],
		tip: "Une place en attente ne donne pas de part automatique. Une facture arrivée tardivement peut être ajoutée sans effacer les règlements confirmés.",
		keywords: "prestation parts bénéficiaires présence convives repas nuit dépense frais facture arrondi",
		related: [
			"depenses",
			"grand-trip-service",
			"voyage-reglements",
		],
	},
	{
		id: "voyage-reglements",
		section: "club",
		platform: "android",
		audience: "membre",
		title: "Déclarer un envoi ou confirmer un remboursement",
		intro: "Les paiements se font directement entre membres. HollyBike garde la trace des déclarations et des réceptions.",
		steps: [
			"Dans **Groupe** ou **Ma journée**, ouvrez **Mes remboursements**. Depuis le bilan des dépenses, vous pouvez aussi toucher **Suivre mes remboursements**.",
			"Comparez le solde en haut et **À envoyer**. Ici, sur 60 € dus, 25 € ont déjà été envoyés. Il reste 35 € à envoyer. Le solde attend la confirmation du destinataire.",
			"Après avoir payé en dehors de HollyBike, touchez **Déclarer un envoi**. Vérifiez le destinataire. Renseignez **Montant envoyé** et **Date du paiement**.",
			"Vérifiez **Reste à envoyer**. Ici, un envoi de 15,45 € sur 35 € laisse 19,55 € à régler. Touchez **Confirmer l’envoi**. En cas d’erreur, **Annuler la déclaration** reste disponible jusqu’à la confirmation du destinataire. Ce bouton n’annule aucun virement bancaire.",
			"Si vous recevez le paiement, vérifiez d’abord sa réception. Touchez **Confirmer la réception** puis **J’ai reçu le règlement**. Le solde est mis à jour et l’opération reste visible dans **Règlements confirmés**.",
		],
		tip: "Attendez la confirmation avant de renvoyer de l’argent. Après une coupure, actualisez la page et vérifiez l’historique avant de refaire une déclaration.",
		keywords: "remboursements paiements partiels acompte facture envoyé reçu reste dû virement argent solde",
		related: ["frais", "voyage-prestation"],
	},
];

export const voyageViews: Record<string, GuideView[]> = {
	"voyage-dossier": [
		{
			image: "voyage-documents",
			title: "Un billet personnel enregistré et une adresse du groupe à télécharger",
			pins: [
				pin(1, 8, 15, 84, 8, "Vérifiez la journée à emporter."),
				pin(2, 20, 34, 60, 6, "Ajoutez une note ou un fichier."),
				pin(4, 7, 26, 86, 8, "Préparez le dossier complet de cette journée."),
				pin(5, 7, 66, 25, 7, "Ouvrez le billet déjà disponible sur le téléphone."),
			],
		},
		{
			image: "voyage-piece",
			title: "Choisir un fichier et conserver la visibilité personnelle",
			pins: [pin(2, 7, 69.3, 86, 5.7, "Sélectionnez un fichier à la place d’une note."), pin(3, 7, 81, 86, 8, "Laissez « Pour le groupe » désactivé pour un billet personnel.")],
		},
	],
	"voyage-prestation": [
		{
			image: "voyage-prestation",
			title: "Les trois convives du dîner sont proposés",
			pins: [
				pin(2, 4, 37, 92, 10.5, "Vérifiez le nom de la prestation, la date et le nombre d’inscrits."),
				pin(3, 4, 71.5, 92, 8, "Choisissez le payeur dans « Payé par »."),
				pin(4, 4, 92, 92, 7, "Vérifiez chaque part avant de valider."),
			],
		},
		{
			image: "voyage-verifier",
			title: "Le contrôle des parts, centimes compris",
			pins: [pin(4, 14, 39.5, 72, 11, "Le total des trois parts correspond à l’addition."), pin(5, 54, 64, 33, 8, "Enregistrez les bénéficiaires de ce repas.")],
		},
	],
	"voyage-reglements": [
		{
			image: "voyage-reglements",
			title: "Un premier envoi de 25 € attend sa confirmation",
			pins: [
				pin(1, 7, 15, 86, 8, "Retrouvez votre solde dans Mes remboursements."),
				pin(2, 7, 65, 86, 6, "Le prochain envoi proposé tient déjà compte des 25 €."),
				pin(3, 7, 75, 86, 7, "Déclarez seulement un paiement déjà effectué."),
			],
		},
		{
			image: "voyage-envoi",
			title: "Déclarer une partie du montant restant",
			pins: [pin(4, 7, 77.5, 86, 6.5, "Le reste se met à jour quand vous modifiez le montant. Vérifiez-le avant de confirmer l’envoi.")],
		},
		{
			image: "voyage-reception",
			title: "Le destinataire confirme la réception des 25 €",
			pins: [pin(5, 7, 45, 86, 7, "Vérifiez la réception avant de confirmer.")],
		},
	],
};
