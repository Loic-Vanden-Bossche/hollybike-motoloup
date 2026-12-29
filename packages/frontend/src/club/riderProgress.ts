import { Activity, activityOf, practices } from "./activities";
import catalogue from "../../../app/assets/ride_map/rider_badges.json";

export type RecordLine = {
	activity?: Activity;
	cycle?: {
		name?: string;
		kph?: number;
		load?: number;
		electric?: boolean;
	};
	revision?: number;
	personalId?: string;
	id: number;
	event?: number | null;
	date: number;
	bike?: number | null;
	title?: string;
	meters?: number | null;
};
export function cycleGroups(records: RecordLine[]) {
	const groups = new Map<string, RecordLine[]>();
	for (const ride of records) {
		const activity = activityOf(ride.activity);
		if (activity === "moto") { continue; }
		const name = [practices[activity], typeof ride.cycle?.name === "string" && ride.cycle.name].filter(Boolean).join(" · ");
		if (!groups.has(name)) { groups.set(name, []); }
		groups.get(name)?.push(ride);
	}
	return [...groups.entries()];
}

export function filterRecords(records: RecordLine[], activity: string, bike: string, kind: "all" | "club" | "private") {
	return records.filter(r =>
		(!activity || activityOf(r.activity) === activity) &&
		(!bike || activityOf(r.activity) === "moto" && (r.bike ?? 0) === +bike) &&
		(kind === "all" || (kind === "club") === (r.id > 0)));
}

type Book = {
	records: RecordLine[];
	bikes: {
		id: number;
		photo?: string | null;
		services?: number | null
	}[];
	companions: number;
};

export type Trace = {
	id: number;
	title?: string;
	lines: number[][][]
};
export type Atlas = {
	countries: string[];
	departments: string[];
	passes: string[];
	visits: string[][];
	passPoints: [number, string, number, number][];
	polygons: [string, number[][], number[]?][];
	tones: Record<string, number>;
	rideCountries: number;
	rideDepartments: number;
	ridePasses: number;
	passReturns: number;
	charted: number;
};

// Keep standalone recordings and multi-stage events in separate namespaces.
export const outing = (r: Pick<RecordLine, "event" | "id">) => r.event == null ? `ride-${r.id}` : `event-${r.event}`;

function yearsSince(start: Date, now: Date) {
	const anniversary = new Date(now.getFullYear(), start.getMonth(), start.getDate());
	return Math.max(0, now.getFullYear() - start.getFullYear() - Number(now < anniversary));
}

export const { levels } = catalogue;
export function riderProgress(book: Book, atlas?: Atlas, now = new Date()) {
	const {
		records, bikes, companions,
	} = book;
	const months = new Set<string>(), seasons = new Set<number>(), weekdays = new Set<number>();
	const rides = new Set<string>(), club = new Set<string>(), personal = new Set<string>();
	const steps = new Map<number, number>();
	const garage = new Map(bikes.map(bike => [
		bike.id,
		{
			rides: new Set<string>(),
			meters: 0,
		},
	]));
	let first: Date | undefined;
	let distance = 0;
	for (const r of records) {
		const key = outing(r);
		rides.add(key);
		if (r.id < 0) { personal.add(key); }
		if (r.id > 0) { club.add(key); }
		if (r.event != null) { steps.set(r.event, (steps.get(r.event) ?? 0) + 1); }
		const date = new Date(r.date);
		if (!first || date < first) { first = date; }
		months.add(`${date.getFullYear()}-${date.getMonth()}`);
		seasons.add(Math.floor((date.getMonth() + 1) % 12 / 3));
		weekdays.add(date.getDay());
		distance += r.meters ?? 0;
		const bike = r.bike == null || r.activity && r.activity !== "moto" ? undefined : garage.get(r.bike);
		if (bike) {
			bike.rides.add(key);
			bike.meters += r.meters ?? 0;
		}
	}
	const services = Math.max(0, ...bikes.map(bike => bike.services ?? 0));
	const unknownService = bikes.some(bike => bike.services == null);
	const geo = (count?: number) => !records.length ? 0 : atlas?.charted ? count : undefined;
	const values: Record<string, number | undefined> = {
		rides: rides.size,
		distance: Math.floor(distance / 1000),
		privateRides: personal.size,
		modes: Number(personal.size > 0) + Number(club.size > 0),
		passes: geo(atlas?.passes.length),
		departments: geo(atlas?.departments.length),
		countries: geo(atlas?.countries.length),
		ridePasses: geo(atlas?.ridePasses),
		rideDepartments: geo(atlas?.rideDepartments),
		rideCountries: geo(atlas?.rideCountries),
		passReturns: geo(atlas?.passReturns),
		companions,
		clubRides: club.size,
		trips: [...steps.values()].filter(n => n > 1).length,
		months: months.size,
		weekdays: weekdays.size,
		years: first ? yearsSince(first, now) : 0,
		seasons: seasons.size,
		bikeRides: Math.max(0, ...[...garage.values()].map(b => b.rides.size)),
		bikeDistance: Math.floor(Math.max(0, ...[...garage.values()].map(b => b.meters)) / 1000),
		bikes: bikes.length,
		bikePhotos: bikes.filter(b => b.photo).length,
		maintenance: !services && unknownService ? undefined : services,
	};
	const badges = catalogue.series.flatMap((series) => {
		const count = values[series.metric];
		return series.milestones.map(m => ({
			...m,
			metric: series.metric,
			category: series.category,
			count,
			xp: catalogue.xpByTier[m.tier - 1],
			earned: count != null && count >= m.target,
			fraction: Math.min(1, (count ?? 0) / m.target),
		}));
	});
	const earned = badges.filter(b => b.earned);
	const xp = earned.reduce((sum, b) => sum + b.xp, 0);
	const level = levels.filter(l => xp >= l.xp).length;
	const current = levels[level - 1];
	const next = levels[level];
	const [closest] = badges.filter(b => !b.earned && b.fraction > 0 && b.metric !== "modes")
		.sort((a, b) => b.fraction - a.fraction);
	return {
		badges,
		xp,
		level,
		unlocked: earned.length,
		current,
		next,
		closest,
		missingDistance: records.some(r => r.meters == null),
		unknownService,
	};
}
