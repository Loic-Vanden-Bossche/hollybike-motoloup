export const sections = {
	debut: "Premiers pas",
	club: "Participer à une sortie",
	organiser: "Organiser une sortie",
	preparer: "Préparer son itinéraire",
	guidage: "Rouler avec HollyBike",
	carnet: "Carnet et garage",
	administration: "Compte et administration",
	gestion: "Sorties et trajets sur le web",
	outils: "Outils du back-office",
};
export const audiences = {
	tous: "Pour tous",
	membre: "Membre",
	organisateur: "Organisateur",
	admin: "Administrateur",
	root: "Super administrateur",
};
export const platforms = {
	android: "Application Android",
	web: "Back-office",
};

export type Section = keyof typeof sections;
// Steps start at 1. The rectangle is expressed as percentages of the
// original capture so it remains aligned in print and at every zoom level.
export type GuidePin = [step: number, x: number, y: number, width: number, height: number, hint: string];
export type GuideView = {
	image: string;
	title: string;
	pins: GuidePin[];
};
export type Article = {
	id: string;
	section: Section;
	title: string;
	intro: string;
	audience: keyof typeof audiences;
	platform: keyof typeof platforms;
	steps: string[];
	tip?: string;
	keywords?: string;
	related?: string[];
	action?: {
		label: string;
		to: string
	};
};
