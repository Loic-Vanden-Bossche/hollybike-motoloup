import {
	Activity, activityOf,
} from "../club/activities";
import type { Line } from "../club/routePlan";

export const planStates = {
	prepared: "En préparation",
	published: "Publié",
	withdrawn: "Retiré",
};
export interface Plan {
	activity?: Activity;
	step: number;
	version: number;
	meeting: string;
	extraMeters: number;
	extraSeconds: number;
	pauses: number;
	state: keyof typeof planStates;
	confirmed: number[];
}
export interface PlanTrack {
	activity?: Activity;
	points: number[][];
	schedule: {
		meters: number;
		kind?: string;
		name: string;
		pause: number;
		arrival: number;
		departure: number;
	}[];
	navigation?: {
		avoidTolls: boolean;
		avoidHighways: boolean;
		marks: {
			at: number;
			road: string;
			circle: boolean;
		}[];
	};
}
export type PlanRequest = Pick<Plan, "step" | "version"> & (
	{ action: "publishPlan" | "withdrawPlan" | "confirmPlan" } |
	{
		action: "preparePlan";
		track: PlanTrack;
		meeting: string;
		extraMeters: number;
		extraSeconds: number;
	}
);

export const distance = (meters: number) => `${(meters / 1000).toLocaleString("fr-FR", { maximumFractionDigits: 2 })} km`;
export const duration = (seconds: number) => `${Math.round(seconds / 60)} min`;

const kinds = new Set([
	"via",
	"pause",
	"food",
	"fuel",
	"view",
]);

export function validTrack(track: PlanTrack) {
	const {
		points, schedule,
	} = track;
	if (!Array.isArray(points) || points.length < 2 || points.length > 30000 ||
		!points.every((p, i) => Array.isArray(p) && p.length === 3 && p.every(Number.isFinite) &&
			Math.abs(p[0]) <= 180 && Math.abs(p[1]) <= 85 && p[2] <= 10000000 &&
			(i === 0 ? p[2] === 0 : p[2] > points[i - 1][2] && (p[0] !== points[i - 1][0] || p[1] !== points[i - 1][1])))) { return false; }
	if (!Array.isArray(schedule)) { return false; }
	if (!schedule.length) { return true; }
	return schedule.length >= 2 && schedule.length <= 32 && schedule.every((stop, i) => stop &&
		Number.isFinite(stop.meters) && Number.isInteger(stop.pause) && stop.pause >= 0 && stop.pause <= 360 &&
		typeof stop.name === "string" && stop.name.length <= 80 && kinds.has(stop.kind ?? "via") &&
		Number.isInteger(stop.arrival) && stop.departure === stop.arrival + stop.pause * 60 && stop.departure <= 2592000 &&
		(i === 0 ? stop.arrival === 0 && stop.meters === 0 :
			stop.arrival >= schedule[i - 1].departure && stop.meters > schedule[i - 1].meters)) &&
		Math.abs(schedule[schedule.length - 1].meters - points[points.length - 1][2]) <= 1;
}

// Do not invent stops or travel times for imported files without a roadbook.
export function roadbookTrack(line: Line, pauses?: number[]): PlanTrack {
	const {
		points, feature,
	} = line;
	const book = feature.properties?.roadbook;
	const doc = book?.doc;
	const sections = book?.sections;
	if (book?.version !== 1 || !doc || !Array.isArray(doc.stops) || !Array.isArray(sections) ||
		doc.stops.length < 2 || doc.stops.length > 24 || sections.length !== doc.stops.length - 1 ||
		sections[sections.length - 1].end !== points.length - 1 ||
		sections.some((leg, i) => !Number.isInteger(leg.end) || leg.end <= (i ? sections[i-1].end : 0) ||
			!Number.isFinite(leg.seconds) || leg.seconds <= 0 || leg.seconds > 86400) ||
		pauses?.length && pauses.length !== doc.stops.length) {
		throw new Error("Choisissez deux roadbooks avec des horaires et des pauses vérifiables.");
	}
	let departure = 0;
	const schedule = doc.stops.map((s, i) => {
		const leg = sections[i - 1];
		const arrival = i ? departure + Math.round(leg.seconds) : 0;
		const pause = pauses?.[i] ?? s.pause;
		departure = arrival + pause * 60;
		return {
			name: s.name,
			kind: s.kind ?? "via",
			meters: points[i ? leg.end : 0][2],
			arrival,
			pause,
			departure,
		};
	});
	const marks = (book.junctions ?? []).filter(mark => Number.isInteger(mark.index) && points[mark.index] &&
		typeof mark.road === "string" && mark.road.length <= 80 && typeof mark.roundabout === "boolean").map(mark => ({
		at: points[mark.index][2],
		road: mark.road,
		circle: mark.roundabout,
	})).sort((a, b) => a.at - b.at);
	const track = {
		activity: activityOf(doc.activity),
		points,
		schedule,
		navigation: {
			avoidHighways: doc.avoidHighways,
			avoidTolls: doc.avoidTolls,
			marks,
		},
	};
	if (!validTrack(track)) { throw new Error("Le tracé ou les pauses de ce roadbook sont invalides."); }
	return track;
}

export function compareTracks(original: PlanTrack, track: PlanTrack) {
	if (activityOf(original.activity) !== activityOf(track.activity)) { throw new Error("Pratiques incompatibles."); }
	const length = (line: PlanTrack) => line.points[line.points.length - 1][2];
	const time = (line: PlanTrack) => line.schedule[line.schedule.length - 1].departure;
	return {
		extraMeters: Math.round(length(track) - length(original)),
		extraSeconds: time(track) - time(original),
		track,
	};
}
