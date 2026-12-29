import type { Activity } from "../club/activities";
import type { Point } from "../workshop/model";
import { gap } from "../events/coordination/comparison";

export const kinds = {
	ride: "Parcours",
	meal: "Repas",
	stay: "Nuitée",
	activity: "Activité",
	train: "Train",
	ferry: "Bac",
	walk: "Marche",
	luggage: "Transfert de bagages",
};
export type Kind = keyof typeof kinds;
export const statuses = {
	confirmed: "Confirmé",
	waiting: "En attente",
	offered: "Place proposée",
};
export type State = keyof typeof statuses;
export const resources = {
	water: "Eau",
	food: "Alimentation",
	power: "Recharge",
	fuel: "Carburant",
};
export type Resource = keyof typeof resources;
export const facilities = {
	cycle: "Abri vélo",
	motor: "Stationnement moto",
	power: "Recharge",
	late: "Arrivée tardive",
};
export type Lodge = {
	id: number;
	day: number;
	name: string
} & Partial<
	Record<keyof typeof facilities, boolean | null>
>;
export type Day = {
	id: number;
	date: string;
	title: string;
	start: number;
	finish: number;
	offset: number;
	endOffset: number;
	bookings: {
		name: string;
		kind: string;
		at?: number | null;
		confirmed: boolean
	}[];
	members: number;
	totals: Partial<Record<Kind, number>>;
};
export type Service = {
	id: number;
	day: number;
	name: string;
	kind: Kind;
	start: number;
	end: number;
	offset: number;
	endOffset: number;
	activity: Activity;
	meters: number;
	destination: string;
	capacity?: number | null;
	deadline?: number | null;
	booking?: string | null;
	step?: number | null;
	pause: number;
};
export type Slot = Service & {
	confirmed: number;
	waiting: number;
	offered: number;
	mine?: State | null;
	expires?: number | null;
	members: {
		id: number;
		name: string;
		state: State;
		expires?: number | null
	}[];
};
export type Choice = {
	from: number;
	to: number;
	services: number[]
};
export type Gear = {
	id: number;
	day: number;
	name: string;
	bag: string;
	quantity: number;
	grams?: number | null;
	personal: boolean;
	carrier?: number | null;
	carrierName?: string | null;
};
type Need = {
	day: number;
	activity: Activity;
	kind: Resource;
	meters: number
};
export type Supply = Need & {
	id: number;
	name: string;
	checked?: number | null;
	backup: boolean
};
export type Gap = Omit<Need, "meters"> & {
	total: number;
	longest: number;
	alternative: number;
	limit?: number | null;
	missing: number;
};
export type Stage = {
	day: number;
	step?: number | null;
	start: number;
	end: number;
	meters: number;
	ascent?: number | null;
	minutes: number;
	overTime: boolean;
	overRange: boolean;
	changes: string[];
	line: Point[];
};
export type Timing = {
	id: number;
	name: string;
	start: number;
	limit: number;
	arrival: number;
	offset: number;
	endOffset: number;
	margin: number;
	affected: string[];
	steps: {
		name: string;
		start: number;
		minutes: number;
		pause: number;
		offset: number
	}[];
};
export type Template = {
	days: {
		number: number;
		steps: number;
		checks?: number;
		providers: string[];
		services: {
			kind: Kind;
			minutes: number;
			duration: number;
			activity: Activity
		}[];
	}[];
};
export type View = {
	event: number;
	self: number;
	manager: boolean;
	revision: number;
	phase: string;
	from: number;
	to: number;
	activity: Activity;
	days: Day[];
	services: Slot[];
	participation?: Choice | null;
	gear: Gear[];
	needs: Need[];
	supplies: Supply[];
	gaps: Gap[];
	lodgings: Lodge[];
	steps: {
		id: number;
		name: string;
		activity: Activity
	}[];
	stages: Stage[];
	created?: number | null;
};
export type Context = {
	view: View;
	day: Day;
	slots: Slot[];
	editable: boolean;
	busy: boolean;
	send: (action: object) => Promise<View | undefined>;
	refresh: () => void;
};
export type AlertInfo = {
	title: string;
	eta: number;
	expires: number;
	updated: number;
	arrived?: number | null;
	lat?: number | null;
	lon?: number | null;
	offset: number;
};
export type AlertLink = AlertInfo & {
	id: number;
	day: number;
	service?: number | null
};

export const duration = (n: number) =>
	n < 60 ? `${n} min` : `${Math.floor(n / 60)} h ${String(n % 60).padStart(2, "0")}`;
export const civil = (at: number, offset: number) => new Date(at + offset * 60000).toISOString().slice(0, 16);
export const epoch = (text: string, offset: number) => Date.parse(`${text }Z`) - offset * 60000;
export const calendar = (date: string) =>
	new Date(`${date }T12:00Z`).toLocaleDateString("fr-FR", {
		weekday: "long",
		day: "numeric",
		month: "long",
		timeZone: "UTC",
	});
export const zone = (offset: number) =>
	`UTC${offset < 0 ? "−" : "+"}${String(Math.floor(Math.abs(offset) / 60)).padStart(2, "0")}:${String(Math.abs(offset) % 60).padStart(2, "0")}`;
export const clock = (at: number, offset: number, full = false) => {
	const time = civil(at, offset);
	return full ?
		`${time.slice(8, 10)}/${time.slice(5, 7)}/${time.slice(0, 4)} · ${time.slice(11)} (${zone(offset)})` :
		time.slice(11);
};
export const ordered = (slots: Slot[]) => [...slots].sort((a, b) => a.start - b.start || a.id - b.id);
export function within(orderedIds: number[], choice: Choice) {
	const a = orderedIds.indexOf(choice.from),
		b = orderedIds.indexOf(choice.to);
	return a < 0 || b < a ? [] : orderedIds.slice(a, b + 1);
}
export function summary(items: Gear[]) {
	return items.reduce(
		(total, row) => ({
			known: total.known + (row.grams ?? 0) * row.quantity,
			missing: total.missing + (row.grams == null ? row.quantity : 0),
		}),
		{
			known: 0,
			missing: 0,
		},
	);
}
export function nearest(stages: Stage[], point: Point) {
	let best = Infinity,
		at = 0;
	for (const stage of stages) {
		const distance = stage.line.map((p, i) => i ? gap(stage.line[i - 1], p) : 0);
		const total = distance.reduce((a, b) => a + b, 0);
		let n = 0;
		stage.line.forEach((p, i) => {
			n += distance[i];
			const d = gap(point, p);
			if (d < best && total > 0) {
				best = d;
				at = stage.start + Math.round(n / total * (stage.end - stage.start));
			}
		});
	}
	return at;
}
export function validStops(values: number[], length: number) {
	return values.every((v, i) => Number.isInteger(v) && v > (values[i - 1] ?? 0) && v < length);
}
export function canOffer(slot: Slot, now: number) {
	return (
		slot.waiting > 0 &&
		(slot.capacity == null || slot.confirmed + slot.offered < slot.capacity) &&
		Math.min(slot.deadline ?? Infinity, slot.start) > now
	);
}
