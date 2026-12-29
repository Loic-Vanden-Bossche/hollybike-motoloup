import {
	activities, type Activity,
} from "../club/activities";
import { localMinute } from "../events/eventValues";
import { distance } from "../journey/metrics";
import {
	agendaParams, agendaPosition,
} from "../portal/model";

export const cycling = activities.filter(a => a !== "moto");
export const kinds = {
	distance: "Distance",
	ascent: "Dénivelé",
	endurance: "Endurance",
	technique: "Technique",
};
export const units = {
	distance: "m",
	ascent: "m D+",
	endurance: "min",
	technique: "min",
};
export const sources = {
	fit: "Fichier FIT",
	training: "Séance guidée",
	phone: "Téléphone",
};
export const parts = {
	chain: "Chaîne",
	tire: "Pneu",
	wheel: "Roue ou paire de roues",
	pad: "Plaquettes",
	battery: "Batterie",
	other: "Autre pièce",
};
export const channels = {
	speed: "Vitesse",
	power: "Puissance",
	heart: "Fréquence cardiaque",
	cadence: "Cadence",
	altitude: "Altitude",
};
export const metrics = {
	speed: "km/h",
	power: "W",
	heart: "bpm",
	cadence: "tr/min",
	altitude: "m",
};
export type Sensor = keyof typeof metrics;
export type Goal = {
	name: string;
	date: number;
	days: number[];
};
export type Block = {
	name: string;
	unit: "seconds" | "meters";
	target: number;
	repeat: number;
};
export type Lap = {
	block: number;
	repeat: number;
	state: "done" | "partial" | "skip";
	seconds: number;
	meters?: number | null;
};
export type Result = {
	start: number;
	seconds: number;
	meters?: number | null;
	indoor: boolean;
	declared: boolean;
	bike?: string | null;
	electric: boolean;
	load: number;
	laps: Lap[];
};
export type Outing = {
	id: number;
	name: string;
	start: number;
	activity: Activity;
};
export type Session = Outing & {
	kind: keyof typeof kinds;
	target?: number | null;
	event?: number | null;
	blocks: Block[];
	result?: Result | null;
	feeling?: string | null;
};
export type Sample = Partial<Record<Sensor | "lon" | "lat" | "meters", number | null>> & { seconds: number };
export type Ride = OutingFields & {
	key: string;
	seconds?: number | null;
	meters?: number | null;
	indoor: boolean;
	declared: boolean;
	bike?: string | null;
	electric: boolean;
	load: number;
	device?: string | null;
	source: keyof typeof sources;
	session?: number | null;
	selected: boolean;
};
type OutingFields = Omit<Outing, "id">;
export type ActivityDetail = {
	record: Ride;
	samples: Sample[];
};
export type FitPreview = ActivityDetail & {
	matches: Ride[];
	duplicate: boolean;
};
export type Measure = {
	seconds: number;
	speed: number;
	ascent?: number | null;
	pause?: number | null;
	power?: number | null;
};
export type Comparison = {
	first: Ride;
	second: Ride;
	common: number;
	length: number;
	sections: {
		from: number;
		to: number;
		first?: Measure | null;
		second?: Measure | null;
	}[];
};
export type Bike = {
	key: string;
	name: string;
	activity: Activity;
	electric: boolean;
	estimate?: number | null;
	capacity?: number | null;
};
export type Part = {
	id: number;
	name: string;
	kind: keyof typeof parts;
	bike: string;
	since: number;
	limitMeters?: number | null;
	limitHours?: number | null;
	meters: number;
	seconds: number;
	retired: boolean;
	moves: {
		bike: string;
		at: number;
	}[];
	services: {
		at: number;
		text: string;
		cost?: number | null;
		invoice?: string | null;
	}[];
};
export type Reading = {
	id: number;
	bike: string;
	at: number;
	odometer: number;
	cost: number;
	amount?: number | null;
	full: boolean;
	before?: number | null;
	after?: number | null;
	forecast?: number | null;
};
export type Usage = {
	bike: string;
	spent: number;
	rate?: number | null;
	range?: number | null;
	delta?: number | null;
	distance?: number | null;
	count: number;
	trips: {
		key: string;
		cost: number;
	}[];
};
export type Season = {
	revision: number;
	owner: number;
	goal?: Goal | null;
	sessions: Session[];
	outings: Outing[];
	records: Ride[];
	bikes: Bike[];
	components: Part[];
	readings: Reading[];
	consumptions: Usage[];
};
export type Personal = {
	view: Season;
	busy: boolean;
	send: (body: object) => Promise<Season | undefined>;
};
export type Variant = {
	name: string;
	activity: Activity;
	minutes: number;
	gear: string;
	meeting: string;
};
export type GroupSession = {
	title: string;
	revision: number;
	options: Variant[];
	choice?: number | null;
	seconds?: number | null;
	members: {
		name: string;
		choice: number;
		seconds?: number | null;
	}[];
};
export type ClubEvent = Outing & {
	manager: boolean;
	phase: "Pending" | "Scheduled" | "Now" | "Finished";
	session?: GroupSession | null;
};
// An explicit deep link must never send a member's response to a different ride.
export function seasonView(params: URLSearchParams, view: string) {
	const next = agendaParams(agendaPosition(params));
	next.set("vue", view);
	const origin = params.get("origine");
	if (origin === "bureau" || origin === "membre") { next.set("origine", origin); }
	const ride = params.get("sortie");
	// A malformed link still requires an explicit choice after a tab change.
	if (ride !== null) { next.set("sortie", /^[1-9]\d*$/.test(ride) ? ride : ""); }
	return next;
}

export function clubSessionEvent(events: ClubEvent[], requested: string | null) {
	if (requested != null) {
		return /^[1-9]\d*$/.test(requested) ? events.find(e => String(e.id) === requested) : undefined;
	}
	return events.find(e => !!e.session && e.phase === "Scheduled") ??
		events.find(e => e.manager && e.phase === "Scheduled") ??
		events[0];
}
export type Challenge = {
	id: number;
	title: string;
	activity: Activity;
	target: number;
	progress: number;
	items: string[];
	mine: string[];
	badge: boolean;
};
export type Asset = {
	key: string;
	event: number;
	kind: "photo" | "track" | "credit";
	label: string;
	mine: boolean;
	allowed: boolean;
	url?: string | null;
	lines: number[][][];
};
export type Board = {
	admin: boolean;
	events: ClubEvent[];
	challenges: Challenge[];
	assets: Asset[];
};
export type Club = {
	board: Board;
	busy: boolean;
	send: (body: object) => Promise<Board | undefined>;
};
export type Montage = {
	title: string;
	events: number[];
	keys: string[];
	challenges: number[];
};
export type Preview = {
	revision: string;
	assets: Asset[];
	missing: string[];
};

export function day(ms: number) {
	return localMinute(new Date(ms)).slice(0, 10);
}
export const days = [
	"Lun",
	"Mar",
	"Mer",
	"Jeu",
	"Ven",
	"Sam",
	"Dim",
];
export function week(ms: number, offset = 0) {
	const first = new Date(ms);
	first.setHours(9, 0, 0, 0);
	first.setDate(first.getDate() - (first.getDay() + 6) % 7 + 7 * offset);
	return days.map((_, index) => {
		const date = new Date(first);
		date.setDate(first.getDate() + index);
		return date.getTime();
	});
}
export function readyDays(view: Pick<Season, "goal" | "outings" | "sessions">, slots: number[], now: number) {
	const { goal } = view;
	if (!goal) {
		return [];
	}
	const occupied = new Set([...view.outings, ...view.sessions].map(s => day(s.start)));
	return slots.filter((start, index) =>
		goal.days.includes(index + 1) && start > now && day(start) <= day(goal.date) && !occupied.has(day(start)));
}
export function sessionFor(
	start: number,
	activity: Activity = "road",
	minutes = 45,
	name = "Endurance",
	event?: number,
): Session {
	return {
		id: 0,
		name,
		kind: "endurance",
		activity,
		start,
		event,
		target: minutes,
		blocks: [
			{
				name: "Endurance",
				unit: "seconds",
				target: minutes * 60,
				repeat: 1,
			},
		],
	};
}
export function blockSummary(session: Session) {
	return session.blocks.flatMap((block, index) =>
		Array.from({ length: block.repeat }, (_, rep) => {
			const attempts = session.result?.laps.filter(l => l.block === index && l.repeat === rep) ?? [];
			const lap = attempts.find(a => a.state === "done") ?? attempts[attempts.length - 1];
			const actual = lap?.[block.unit];
			return {
				block,
				rep,
				lap,
				attempts: attempts.length,
				delta: actual == null || lap.state === "skip" ? null : actual - block.target,
			};
		}));
}
export function validMean(values: (number | null | undefined)[]) {
	const measured = values.filter((n): n is number => n != null && Number.isFinite(n));
	return measured.length ? measured.reduce((sum, n) => sum + n, 0) / measured.length : null;
}
export function shown(value: number | null | undefined, unit = "", signed = false) {
	if (value == null || !Number.isFinite(value)) {
		return "Non mesuré";
	}
	return `${value.toLocaleString("fr-FR", {
		maximumFractionDigits: 2,
		signDisplay: signed ? "exceptZero" : "auto",
	})} ${unit}`.trim();
}
export function duration(seconds?: number | null) {
	if (seconds == null) {
		return "Non mesuré";
	}
	const h = Math.floor(seconds / 3600),
		m = Math.floor(seconds / 60) % 60,
		s = seconds % 60;
	return [
		h && `${h} h`,
		m && `${m} min`,
		(s || !seconds) && `${s} s`,
	].filter(Boolean).join(" ");
}
export function length(meters?: number | null) {
	return meters == null ? "Non mesuré" : distance(meters);
}
export function rideTotals(rides: Ride[]) {
	const selected = rides.filter(r => r.selected);
	const meters = selected
		.filter(r => !r.indoor && !r.declared)
		.map(r => r.meters)
		.filter((x): x is number => x != null);
	return {
		count: selected.length,
		meters: meters.length ? meters.reduce((a, b) => a + b, 0) : null,
		indoor: selected.filter(r => r.indoor).reduce((a, r) => a + (r.seconds ?? 0), 0),
	};
}
export function normalizedLabel(value: string) {
	return value
		.toLowerCase()
		.normalize("NFD")
		.replace(/[\u0300-\u036f]/g, "")
		.trim()
		.replace(/\s+/g, " ");
}
export function contribution(challenge: Challenge, label: string) {
	const candidate = normalizedLabel(label);
	const matches = (value: string) => normalizedLabel(value) === candidate;
	const duplicate = challenge.items.some(matches);
	return {
		duplicate,
		mine: challenge.mine.some(matches),
		projected: challenge.progress + (label.trim() && !duplicate ? 1 : 0),
	};
}
export function edition(board: Board, selection: Montage) {
	const events = selection.events.filter(id => board.events.some(e => e.id === id && e.phase === "Finished"));
	const keys = selection.keys.filter(key =>
		board.assets.some(a => a.key === key && a.allowed && events.includes(a.event)));
	const challenges = selection.challenges.filter(id => board.challenges.some(c => c.id === id));
	return {
		title: selection.title.trim(),
		events,
		keys,
		challenges,
	};
}
export function toggle<T>(values: T[], value: T) {
	return values.includes(value) ? values.filter(v => v !== value) : [...values, value];
}
export function swap<T>(values: T[], index: number, offset: number) {
	const result = [...values];
	if (index >= 0 && index < result.length && index + offset >= 0 && index + offset < result.length) {
		[result[index], result[index + offset]] = [result[index + offset], result[index]];
	}
	return result;
}
