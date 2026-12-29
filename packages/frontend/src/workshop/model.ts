import type { Activity } from "../club/activities";
import { gap } from "../events/coordination/comparison";

export type Point = number[];
export type Lines = Point[][];
export type Place = {
	name: string;
	point: Point;
	kind: keyof typeof kinds
};
export const kinds = {
	pass: "Col",
	greenway: "Voie verte",
	view: "Point de vue",
	village: "Village",
	other: "Autre lieu",
};
export type Collection = {
	id: number;
	revision: number;
	name: string;
	places: Place[];
	shared: boolean
};
export type Book = {
	collections: Collection[];
	token?: string
};
export type Loop = {
	start: Point;
	end?: Point;
	via?: Point[];
	activity: Activity;
	departure: number;
	deadline?: number;
	pause: number;
	margin: number;
	km?: number;
	profile?: string;
	avoidHighways?: boolean;
	avoidTolls?: boolean;
	avoid?: Point[];
	kph?: number;
	maxAscent?: number;
	trailPercent?: number;
	tailwind?: boolean;
	technical?: string;
	budget?: number;
	liters?: number;
	price?: number;
};
export type Choice = {
	name: string;
	legs: {
		shape: Point[];
		meters: number;
		seconds: number
	}[];
	meters: number;
	seconds: number;
	arrival: number;
	spare?: number | null;
	compatible: boolean;
	issues: string[];
	ascent?: number | null;
	trailPercent?: number | null;
	knownPercent?: number | null;
	cost?: number | null;
	wind?: number | null;
	detail: string;
};
export type Result = {
	choices: Choice[];
	available?: number;
	issues: string[]
};
export type WeatherRoute = {
	name: string;
	shape: Point[];
	seconds: number;
	pause: number;
	stops?: {
		meters: number;
		pause: number
	}[];
};
export type Sample = {
	at: number;
	point: Point;
	meters: number;
	wind?: number | null;
	gust?: number | null;
	rain?: number | null;
	exposed?: boolean | null;
};
export type Slot = {
	route: number;
	departure: number;
	arrival: number;
	samples: Sample[]
};
export type Forecast = {
	checked: number;
	slots: Slot[]
};
export type Route = {
	journey: number;
	name: string;
	meters: number | null;
	minutes: number | null;
	pauses: number[];
	stops?: {
		name: string;
		point: Point;
		pause: number
	}[];
	lines: Lines;
};
export type Proposal = {
	id: number;
	author: string;
	at: number;
	text: string;
	base: string;
	state: "pending" | "approved" | "published" | "declined";
	route: Route;
};
export type Step = {
	id: number;
	name: string;
	activity: Activity;
	base: string;
	version: number;
	assignee: number | null;
	reviewers: number[];
	reviewerName: string | null;
	current: Route;
	proposals: Proposal[];
	history: {
		version: number;
		at: number;
		route: Route
	}[];
	comments: {
		author: string;
		at: number;
		text: string;
		km?: number | null
	}[];
	groups: string[];
	affected: number;
};
export const obstacles = {
	barrier: "Barrière",
	works: "Travaux",
	mud: "Boue",
	carry: "Portage",
	water: "Fontaine tarie",
	other: "Autre constat",
};
export type Note = {
	id: number;
	step: number | null;
	kind: keyof typeof obstacles;
	activity: Activity;
	author: string;
	source: string;
	at: number;
	expires: number;
	resolved: boolean;
	text: string;
	point: Point | null;
	media: "photo" | "audio" | null;
	revision: number;
};
export type Actual = {
	step: number;
	meters: number | null;
	minutes: number | null;
	pause: number | null;
	count: number;
	lines: Lines;
	start: number | null;
	end: number | null;
};
export type Report = {
	covered: number;
	total: number;
	budget: number | null;
	spent: number;
	steps: Actual[]
};
export type View = {
	event: number;
	name: string;
	self: number;
	manager: boolean;
	phase: "Pending" | "Scheduled" | "Now" | "Finished" | "Cancelled";
	start: number;
	end: number | null;
	members: {
		id: number;
		name: string
	}[];
	steps: Step[];
	notes: Note[];
	report: Report | null;
	draft: number | null;
};
export type Send = (body: object) => Promise<View | undefined>;
export type Group = {
	branch?: number | null;
	name: string;
	offset: number;
	speed: number;
	autonomy: number;
	extraPause: number
};
export type Simulation = {
	groups: (Group & {
		legs: {
			step: number;
			start: number;
			end: number | null;
			pause: number;
			warning?: string | null
		}[];
	})[];
};

export function duration(minutes: number) {
	const value = Math.abs(Math.round(minutes));
	return (
		(minutes < 0 ? "−" : "") +
		(value < 60 ? `${value} min` : `${Math.floor(value / 60)} h${value % 60 ? ` ${value % 60} min` : ""}`)
	);
}
export function time(t: number, day?: boolean) {
	return new Date(t).toLocaleString("fr-FR", {
		day: day ? "2-digit" : undefined,
		month: day ? "short" : undefined,
		hour: "2-digit",
		minute: "2-digit",
	});
}
export function budget(departure: number, deadline: number, pause: number, margin: number) {
	const total = Math.floor((deadline - departure) / 60000);
	return {
		total,
		available: total - pause - margin,
	};
}
export function choosePlaces(list: Place[], selection: number[]) {
	return [...new Set(selection)].filter(i => Number.isInteger(i) && i >= 0 && i < list.length).map(i => list[i]);
}
export function coordinates(text: string): Point | undefined {
	const parts = text.trim().split(/[,\s;]+/);
	if (parts.length !== 2 || parts.some(part => !part || !Number.isFinite(Number(part)))) { return; }
	const [lat, lon] = parts.map(Number);
	if (Math.abs(lon) <= 180 && Math.abs(lat) <= 85) { return [lon, lat]; }
}
export function position([lon, lat]: Point) {
	return `${lat.toFixed(5)}, ${lon.toFixed(5)}`;
}
export function lineOf(choice: Choice) {
	return choice.legs.flatMap(({ shape }, i) => i ? shape.slice(1) : shape);
}
export function slim(shape: Point[]) {
	if (shape.length <= 30000) { return shape; }
	return Array.from({ length: 30000 }, (_, i) => shape[Math.round(i * (shape.length - 1) / 29999)]);
}
export function draft(request: Loop, choice: Choice, names: string[] = []) {
	const points = [choice.legs[0].shape[0], ...choice.legs.map(leg => leg.shape[leg.shape.length - 1])];
	let rest = request.pause;
	const stops = points.map((point, index) => {
		const pause = index > 0 && index < points.length - 1 ? Math.min(rest, 360) : 0;
		rest -= pause;
		return {
			name:
				index === 0 ? "Départ" : index === points.length - 1 ? "Arrivée" : names[index - 1] || `Passage ${index}`,
			point: point.slice(0, 2),
			kind: "via",
			pause,
		};
	});
	// A direct link still needs the entire planned pause in its schedule.
	if (rest) {
		stops[0].pause = Math.min(360, rest);
		stops[stops.length - 1].pause = rest - stops[0].pause;
	}
	return {
		name: `Boucle ${choice.name}`,
		activity: request.activity,
		start: request.departure,
		profile: request.profile ?? "fast",
		avoidTolls: request.avoidTolls ?? true,
		avoidHighways: request.avoidHighways ?? true,
		technical: request.technical,
		kph: request.kph,
		trailPercent: request.trailPercent,
		stops,
	};
}
export function impact(a: Route, b: Route) {
	const pauses = (r: Route) => r.pauses.reduce((sum, n) => sum + n, 0);
	const remaining = new Set(b.pauses.flatMap((n, i) => n > 0 ? [i] : []));
	const lost: number[] = [];
	for (const [i, pause] of a.pauses.entries()) {
		if (!pause) { continue; }
		const before = a.stops?.[i]?.point;
		let nearest = 20;
		let match: number | undefined;
		for (const j of remaining) {
			const after = b.stops?.[j]?.point;
			// A repeated visit to the same place can only account for one break.
			if (before && after) {
				const meters = gap(before, after);
				if (meters <= nearest) {
					match = j;
					nearest = meters;
				}
			} else if (i === j && match == null) {
				match = j;
			}
		}
		if (match == null) { lost.push(i + 1); } else { remaining.delete(match); }
	}
	return {
		meters: a.meters == null || b.meters == null ? null : b.meters - a.meters,
		minutes: a.minutes == null || b.minutes == null ? null : b.minutes + pauses(b) - a.minutes - pauses(a),
		lost,
	};
}
export function corrections(steps: Step[], actual: Actual[], usePauses: boolean) {
	let complete = steps.length > 0,
		duration = 0,
		pauses = false;
	for (const step of steps) {
		const row = actual.find(r => r.step === step.id);
		const planned = step.current.pauses.reduce((sum, n) => sum + n, 0);
		if (row?.minutes == null) { complete = false; }
		if (planned && row?.pause != null) { pauses = true; }
		duration += (row?.minutes ?? 0) + (usePauses && planned ? row?.pause ?? planned : planned);
	}
	return {
		pauses,
		duration: complete && duration > 0,
	};
}
export function concurrent(step: Step, proposal: Proposal) {
	return step.proposals.filter(p => p.id !== proposal.id && p.base === proposal.base && (p.state === "approved" || p.state === "pending"));
}
export function mayPublish(view: View, step: Step, p: Proposal, now: number) {
	return (
		view.manager &&
		(view.phase === "Pending" || view.phase === "Scheduled") &&
		view.start > now &&
		p.state === "approved" &&
		p.base === step.base
	);
}

export function timedStops(route: Route) {
	if (route.lines.length !== 1 || !route.stops?.length) { return []; }
	const [shape] = route.lines;
	const meters = [0];
	for (let i = 1; i < shape.length; i++) {
		meters.push(meters[i - 1] + gap(shape[i - 1], shape[i]));
	}
	let previous = 0;
	return route.stops.map(({
		point: [x, y], pause,
	}, stop) => {
		let nearest = Infinity,
			best = previous;
		for (let i = previous; i < shape.length; i++) {
			const [lon, lat] = shape[i];
			const distance = (lat - y) ** 2 + ((lon - x) * Math.cos(y * Math.PI / 180)) ** 2;
			if (distance < nearest) {
				nearest = distance;
				best = i;
			}
		}
		previous = stop === route.stops!.length - 1 ? shape.length - 1 : best;
		return {
			meters: Math.round(meters[previous]),
			pause,
		};
	});
}
