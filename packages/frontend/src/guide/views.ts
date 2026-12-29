import { voyageViews } from "./voyageTopics";
import { grandTripViews } from "./grandTripTopics";
import { travelViews } from "./travelTopics";
import { memberClubViews } from "./memberClubTopics";
import type { GuideView } from "./model";
import { memberViews } from "./memberViews";
import { webViews } from "./webViews";
import { rideViews } from "./rideViews";
import { groupViews } from "./groupTopics";
import { cycleViews } from "./cycleTopics";
import { dayViews } from "./dayTopics";
import { coordinationViews } from "./coordinationTopics";
import { portalViews } from "./portalTopics";
import { journalViews } from "./journalTopics";
import { rescueViews } from "./rescueTopics";
import { colsViews } from "./colsTopics";
import { loopViews } from "./loopTopics";
import { workshopViews } from "./workshopTopics";
import { atelierViews } from "./atelierTopics";
import { trainingViews } from "./trainingTopics";
import { seasonViews } from "./seasonTopics";
import { sportsViews } from "./sportsTopics";

export const views: Record<string, GuideView[]> = {
	...memberViews,
	...memberClubViews,
	...webViews,
	...rideViews,
	...rescueViews,
	...colsViews,
	...journalViews,
	...groupViews,
	...cycleViews,
	...dayViews,
	...coordinationViews,
	...portalViews,
	...loopViews,
	...workshopViews,
	...atelierViews,
	...trainingViews,
	...seasonViews,
	...sportsViews,
	...voyageViews,
	...grandTripViews,
	...travelViews,
	"moto-lieux": [
		{
			image: "lieux-explorer",
			title: "Les bonnes adresses dans Explorer",
			pins: [
				[
					1,
					4,
					8,
					92,
					14.6,
					"Touchez la grande image sous la barre de recherche.",
				],
			],
		},
		{
			image: "lieux-adresses",
			title: "La liste des adresses",
			pins: [
				[
					1,
					8.3,
					42.4,
					83.3,
					5.3,
					"Touchez « Toutes les catégories » pour ne voir, par exemple, que les parkings moto.",
				],
				[
					4,
					66.3,
					35.4,
					25.5,
					5.6,
					"Pour proposer un nouveau lieu, revenez à la liste et touchez « Ajouter ».",
				],
			],
		},
		{
			image: "lieux-belvedere",
			title: "La fiche d’un point de vue",
			pins: [
				[
					2,
					8.2,
					66.5,
					40.9,
					5.3,
					"Touchez « Y aller » pour obtenir l’itinéraire vers ce point de vue.",
				],
				[
					3,
					61.3,
					82.1,
					30.5,
					5.2,
					"Touchez « Contribuer » pour donner votre avis ou ajouter une photo.",
				],
			],
		},
	],
};
