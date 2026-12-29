import {
	Activity, activityOf, speeds, estimatedTime,
} from "./activities";
import type { Point } from "./mapBridge";
import type { TEventDetail } from "../types/TEventDetail";

export type Step = TEventDetail["journey_steps"][number];
export type CycleOptions = {
	activity?: Activity;
	variant?: string;
	technical?: string;
	trailPercent?: number;
	kph?: number;
};
export type Line = {
	activity?: Activity;
	points: Point[];
	feature: {
		geometry?: { coordinates: Point[] };
		properties?: {
			activity?: Activity;
			roadbook?: {
				version?: number;
				doc?: CycleOptions & {
					stops: {
						point: Point;
						name: string;
						kind?: string;
						pause: number
					}[];
					profile: string;
					avoidHighways: boolean;
					avoidTolls: boolean;
				};
				junctions?: {
					index: number;
					road: string;
					roundabout: boolean;
				}[];
				sections?: {
					end: number;
					seconds: number
				}[];
			};
		};
	};
};
export function measured(points: Point[]) {
	let total = 0;
	const line: Point[] = [];
	for (const point of points) {
		const [x, y] = point;
		if (!Number.isFinite(x) || !Number.isFinite(y) || Math.abs(y) > 90 || Math.abs(x) > 180) {
			throw new Error("Coordonnées illisibles.");
		}
		const last = line[line.length - 1];
		if (last) {
			const meters = 111195 * Math.hypot((x - last[0]) * Math.cos((y + last[1]) * Math.PI / 360), y - last[1]);
			if (meters < 0.01) {
				continue;
			}
			total += meters;
		}
		line.push([
			x,
			y,
			total,
		]);
	}
	if (line.length < 2) {
		throw new Error("Cette étape ne contient pas de tracé exploitable.");
	}
	return line;
}
export async function readLine(step: Step, signal: AbortSignal): Promise<Line> {
	if (!step.journey.file) {
		throw new Error("Le fichier de cette étape est absent.");
	}
	const res = await fetch(step.journey.file, {
		signal,
		credentials: "omit",
		referrerPolicy: "no-referrer",
	});
	if (!res.ok) {
		throw new Error("Impossible de charger le tracé. Actualisez la sortie.");
	}
	const data = await res.json();
	const feature = data.features?.find((f: any) => f.geometry?.type === "LineString") ?? data;
	const shape = feature.geometry ?? feature;
	if (shape.type !== "LineString") {
		throw new Error("Le parcours doit être un tracé continu.");
	}
	return {
		activity: activityOf(step.activity ?? feature?.properties?.roadbook?.doc?.activity ?? feature?.properties?.activity),
		points: measured(shape.coordinates),
		feature,
	};
}

export function checkpoints({
	points, feature,
}: Line, step: Step) {
	const end = points.length - 1,
		[
			, , distance,
		] = points[end];
	const book = feature.properties?.roadbook;
	const stops = book?.doc?.stops;
	const sections = book?.sections;
	if (
		activityOf(book?.doc?.activity) === activityOf(step.activity ?? feature.properties?.activity) &&
		stops &&
		stops.length > 1 &&
		stops.length <= 24 &&
		sections?.length === stops.length - 1 &&
		sections[sections.length - 1]?.end === end &&
		sections.every((s, i) =>
			Number.isInteger(s.end) &&
				s.end > (i ? sections[i - 1].end : 0) &&
				s.end <= end &&
				Number.isFinite(s.seconds) &&
				s.seconds >= 0)
	) {
		let seconds = 0;
		return stops.map((
			s: {
				name: string;
				pause: number;
			},
			i: number,
		) => {
			const point = points[i ? sections[i - 1].end : 0];
			const pause = step.pauses?.[i] ?? s.pause ?? 0;
			const row = {
				seconds,
				point: point.slice(0, 2),
				at: point[2],
				meters: point[2],
				stage: 0,
				name: s.name,
				pause,
			};
			seconds += pause * 60 + Math.round(sections[i]?.seconds ?? 0);
			return row;
		}) as Stop[];
	}
	const seconds = estimatedTime(distance, step.activity ?? feature.properties?.activity, step.difficulty?.seconds);
	const n = Math.min(end, Math.max(3, Math.min(11, Math.ceil(distance / 12000))));
	return Array.from({ length: n + 1 }, (_, i) => {
		const point = points[Math.round(end * i / n)];
		const name =
			i === 0 ?
				step.journey.start?.city_name ?? "Départ" :
				i === n ?
					step.journey.end?.city_name ?? "Arrivée" :
					"";
		return {
			point: point.slice(0, 2),
			seconds: Math.round(seconds * point[2] / distance),
			stage: 0,
			at: point[2],
			meters: point[2],
			name,
			pause: 0,
		};
	});
}
type Stop = {
	point: Point;
	at: number;
	meters: number;
	seconds: number;
	name: string;
	pause: number;
	stage: number;
};
export async function forecast(line: Line, step: Step, departure: Date, signal: AbortSignal) {
	const stops = checkpoints(line, step);
	const ending = stops[stops.length - 1];
	const duration = ending.seconds + ending.pause * 60,
		start = Math.floor(+departure / 1000);
	const day = (seconds: number) => new Date(seconds * 1000).toISOString().slice(0, 10);
	if (start < Date.now() / 1000 - 6 * 86400 || start + duration > Date.now() / 1000 + 15 * 86400) {
		throw new Error("Prévisions disponibles de six jours avant aujourd’hui à quinze jours après.");
	}
	const params = new URLSearchParams({
		latitude: stops.map(s => s.point[1].toFixed(3)).join(","),
		longitude: stops.map(s => s.point[0].toFixed(3)).join(","),
		hourly:
			"temperature_2m,weather_code,precipitation_probability,precipitation,wind_speed_10m,wind_gusts_10m,is_day",
		timeformat: "unixtime",
		timezone: "UTC",
		start_date: day(start - 10800),
		end_date: day(start + duration + 10800),
	});
	const res = await fetch(`https://api.open-meteo.com/v1/forecast?${params}`, {
		signal,
		credentials: "omit",
		referrerPolicy: "no-referrer",
	});
	if (!res.ok) {
		throw new Error("Prévisions indisponibles pour ces dates.");
	}
	const data = await res.json();
	if (!Array.isArray(data) || data.length !== stops.length || data.some(r => !r.hourly?.time?.length)) {
		throw new Error("Prévisions incomplètes.");
	}
	return {
		stops: stops.map((s, i) => ({
			...s,
			hours: data[i].hourly,
		})),
		lines: [line.points],
		title: step.name || step.journey.name,
		start,
		duration,
		distance: ending.meters,
		timing: line.feature.properties?.roadbook && activityOf(line.feature.properties.roadbook.doc?.activity) === activityOf(line.activity) ?
			"Horaires du roadbook" : step.difficulty?.seconds ? "Durée du club" : `Estimation à ${speeds[activityOf(line.activity)]} km/h`,
		timed: false,
	};
}

export type Notice = {
	kind: string;
	points: Point[];
	start: number;
	end?: number;
	place: string;
	details: string;
	updated: number;
};
// Keep the club's route local. Only the public bulletin is downloaded.
export function nearby(points: Point[], notices: Notice[], start: number, end: number, radius = 150) {
	const cells = new Map<string, number[]>();
	const cell = (n: number) => Math.floor(n * 100);
	for (let i = 1; i < points.length; i++) {
		const a = points[i - 1],
			b = points[i],
			steps = Math.min(100, Math.max(1, Math.ceil((b[2] - a[2]) / 300)));
		for (let j = 0; j < steps; j++) {
			const k = `${cell(a[0] + (b[0] - a[0]) * j / steps)},${cell(a[1] + (b[1] - a[1]) * j / steps)}`;
			const list = cells.get(k) ?? [];
			list.push(i);
			cells.set(k, list);
		}
	}
	return notices
		.flatMap((notice) => {
			if (notice.start > end || notice.end != null && notice.end < start) {
				return [];
			}
			let closest = radius,
				at = 0;
			for (const [lon, lat] of notice.points) {
				const scale = Math.cos(lat * Math.PI / 180);
				for (let x = cell(lon) - 1; x <= cell(lon) + 1; x++) {
					for (let y = cell(lat) - 1; y <= cell(lat) + 1; y++) {
						for (const i of cells.get(`${x},${y}`) ?? []) {
							const a = points[i - 1],
								b = points[i];
							const dx = (b[0] - a[0]) * scale,
								dy = b[1] - a[1],
								vx = (lon - a[0]) * scale,
								vy = lat - a[1];
							const ratio = Math.max(0, Math.min(1, (vx * dx + vy * dy) / (dx * dx + dy * dy)));
							const d = 111195 * Math.hypot(vx - ratio * dx, vy - ratio * dy);
							if (d < closest) {
								closest = d;
								at = a[2] + ratio * (b[2] - a[2]);
							}
						}
					}
				}
			}
			return closest < radius ?
				[
					{
						notice,
						at,
						closest,
					},
				] :
				[];
		})
		.sort((a, b) => a.at - b.at);
}

export function trackFile(tracks: {
	name: string;
	points: Point[];
}[]) {
	const xml = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
	const data = tracks
		.map(({
			name, points,
		}) =>
			`<trk><name>${xml(name)}</name><trkseg>${points
				.map(([lon, lat]) => `<trkpt lat="${lat}" lon="${lon}"/>`)
				.join("")}</trkseg></trk>`)
		.join("");
	return `<?xml version="1.0" encoding="UTF-8"?><gpx version="1.1" creator="HollyBike" xmlns="http://www.topografix.com/GPX/1/1">${
		data
	}</gpx>`;
}
export function gpx(points: Point[]) {
	return trackFile([
		{
			name: "HollyBike",
			points,
		},
	]);
}
export function copyRoute(points: Point[], name: string, when: Date) {
	const n = Math.min(points.length - 1, 12);
	const stops = Array.from({ length: n + 1 }, (_, i) => ({
		point: points[Math.round((points.length - 1) * i / n)].slice(0, 2),
		name: i === 0 ? "Départ" : i === n ? "Arrivée" : `Passage ${i}`,
		kind: "via",
		pause: 0,
	}));
	return {
		name: name.slice(0, 80),
		profile: "winding",
		avoidTolls: true,
		avoidHighways: true,
		start: +when,
		stops,
	};
}

export type Leg = CycleOptions & {
	start: Point;
	end: Point;
	avoid: Point[];
	profile: string;
	avoidTolls: boolean;
	avoidHighways: boolean;
};
// Keep every stop, including breaks. Never reroute a GPX from just its two endpoints.
export async function variant(
	line: Line,
	obstacle: Notice,
	bulletin: Notice[],
	from: number,
	to: number,
	route: (req: Leg) => Promise<Point[]>,
) {
	const doc = line.feature.properties?.roadbook?.doc;
	if (!doc) {
		return;
	}
	const activity = activityOf(line.activity ?? doc.activity);
	const cycle = activity !== "moto";
	const stops = doc.stops.map(s => s.point);
	if (stops.length < 2 || stops.length > 24 || obstacle.points.length > 8 || !obstacle.points.length) {
		return;
	}
	const path: Point[] = [];
	for (let i = 1; i < stops.length; i++) {
		const shape = await route({
			start: stops[i - 1],
			end: stops[i],
			profile: cycle ? "fast" : doc.profile,
			avoidTolls: cycle || doc.avoidTolls,
			avoidHighways: cycle || doc.avoidHighways,
			...cycle ? {
				activity,
				variant: doc.variant ?? "direct",
				kph: doc.kph,
				trailPercent: doc.trailPercent,
				technical: doc.technical,
			} : {},
			avoid: obstacle.points,
		});
		if (!shape?.length) {
			return;
		}
		path.push(...shape);
	}
	const points = measured(path);
	const checks = bulletin.filter(n => n === obstacle || [
		"winter",
		"closed",
		"blocked",
		"obstacle",
		"animals",
	].includes(n.kind));
	if (nearby(points, checks, from, to, 201).length) {
		return;
	}
	return points;
}
