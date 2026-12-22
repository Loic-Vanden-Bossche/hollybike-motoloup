import {
	elapsed, distance, meters,
} from "../journey/metrics";

export interface Rider {
	id: number;
	name: string;
	mine: boolean;
	distance?: number;
	seconds?: number;
	gain?: number;
	summit?: number;
	road?: {
		left?: number;
		right?: number;
		hairpins?: number;
		sectors: number[];
		moving?: number;
		stopped?: number;
		pauses?: number;
		unknown?: number;
	};
}
export function median(values: (number | undefined)[]) {
	const ordered = values.filter((v): v is number => Number.isFinite(v)).sort((a, b) => a - b);
	const i = Math.floor(ordered.length / 2);
	return !ordered.length ? undefined : ordered.length % 2 ? ordered[i] : (ordered[i - 1] + ordered[i]) / 2;
}
function turns({ road }: Rider) {
	return road?.left != null && road.right != null ? road.left + road.right : undefined;
}
export function density(r: Rider) {
	const bends = turns(r);
	return bends != null && r.distance != null && r.distance > 0 ? 10000 * bends / r.distance : undefined;
}
const duration = (v: number) => elapsed(Math.round(v));
export const metrics: [string, (r: Rider) => number | undefined, ((v: number) => string)?][] = [
	["Virages / 10 km", density],
	["Virages", turns],
	["Dont épingles", r => r.road?.hairpins],
	[
		"Distance",
		r => r.distance,
		distance,
	],
	[
		"Dénivelé positif",
		r => r.gain,
		meters,
	],
	[
		"Point culminant",
		r => r.summit,
		meters,
	],
	[
		"En selle",
		r => r.road?.moving,
		duration,
	],
	[
		"À l’arrêt",
		r => r.road?.stopped,
		duration,
	],
	["Pauses ≥ 1 min", r => r.road?.pauses],
	[
		"Temps sans signal",
		r => r.road?.unknown,
		duration,
	],
	[
		"Durée",
		r => r.seconds,
		duration,
	],
];
