import type {
	Member, Pace,
} from "./board";

export const incidentKinds = {
	mechanical: "Panne mécanique",
	flat: "Crevaison",
	accident: "Accident",
	stuck: "Immobilisation",
	fuel: "Manque de carburant",
	other: "Autre besoin d’aide",
};
export const incidentStates = {
	open: "En attente d’aide",
	taken: "Aide en route",
	fixed: "Résolution à confirmer",
	closed: "Clôturé",
};
export type Kind = keyof typeof incidentKinds;
export interface Incident {
	id: number;
	member: number;
	kind: Kind;
	text: string;
	pace: Pace;
	at: number;
	version: number;
	helper?: number | null;
	state: keyof typeof incidentStates;
	lat?: number | null;
	lon?: number | null;
	expires?: number | null;
}
export interface Location {
	lat: number;
	lon: number;
}
export type IncidentRequest = {
	action: "incident";
	kind: Kind;
	text?: string;
	lat?: number;
	lon?: number;
} | {
	action: "take" | "release" | "fixed" | "closeIncident";
	id: number;
	version: number;
};

export function incidentActions(me: Member, incident: Incident) {
	const responsible = incident.member === me.id || me.organizer;
	const aiding = incident.helper === me.id && (incident.state === "taken" || incident.state === "fixed");
	return {
		take: incident.state === "open" && incident.member !== me.id && (me.organizer || me.pace === incident.pace),
		release: aiding,
		fixed: aiding && incident.state === "taken",
		closeIncident: responsible && incident.state !== "closed",
	};
}

export function coordinates(point: Location) {
	return `${point.lat.toFixed(5)}, ${point.lon.toFixed(5)}`;
}

export function pointLifetime(report: Incident, now: number) {
	if (report.state === "closed" || report.lat == null || report.lon == null || report.expires == null) { return 0; }
	return Math.max(0, Math.min(report.expires, report.at + 7200000) - now);
}
