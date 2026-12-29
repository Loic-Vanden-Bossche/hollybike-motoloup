import { test, expect } from "bun:test";
import {
	blockSummary,
	clubSessionEvent,
	contribution,
	day,
	duration,
	edition,
	length,
	readyDays,
	rideTotals,
	seasonView,
	sessionFor,
	shown,
	swap,
	toggle,
	validMean,
	week,
	type Board,
	type Challenge,
	type Ride,
	type Session,
} from "./src/season/model";

const date = (d: string) => new Date(d + "T09:00").getTime();

test("returning from challenges keeps the requested ride and agenda page without unrelated parameters", () => {
	const start = new URLSearchParams("vue=club&sortie=8&origine=membre&onglet=inscriptions&page=2&extra=ignore");
	const back = seasonView(seasonView(start, "defis"), "club");
	expect(Object.fromEntries(back)).toEqual({
		vue: "club", sortie: "8", origine: "membre", onglet: "inscriptions", page: "2",
	});
	start.set("sortie", "8e0");
	expect(seasonView(start, "recit").get("sortie")).toBe("");
});

test("local weeks advance across month and time changes without shifting the hour", () => {
	const slots = week(date("2027-03-28"));
	expect(slots.map(day)).toEqual([
		"2027-03-22",
		"2027-03-23",
		"2027-03-24",
		"2027-03-25",
		"2027-03-26",
		"2027-03-27",
		"2027-03-28",
	]);
	expect(week(slots[6], 1)[0]).toBe(date("2027-03-29"));
	expect(week(slots[0], -1)[6]).toBe(date("2027-03-21"));
});

test("weekly planner protects club dates, occupied days, past slots and the goal date", () => {
	const slots = week(date("2027-03-28"));
	const setup = {
		goal: { name: "Les trois cols", date: slots[5], days: [1, 2, 3, 4, 5, 7] },
		sessions: [sessionFor(slots[2] + 3600000)],
		outings: [{ id: 12, name: "Lac", activity: "road" as const, start: slots[1] + 7200000 }],
	};
	expect(readyDays(setup, slots, slots[0])).toEqual(slots.slice(3, 5));
	expect(readyDays({ ...setup, goal: null }, slots, slots[0])).toEqual([]);
});

test("incomplete sessions keep repetitions separate and never infer missing distance", () => {
	const session: Session = {
		...sessionFor(date("2027-04-04")),
		blocks: [{ name: "Série", unit: "meters", target: 500, repeat: 4 }],
		result: {
			start: 10000,
			seconds: 350,
			indoor: true,
			declared: false,
			electric: false,
			load: 0,
			laps: [
				{ block: 0, repeat: 0, state: "partial", seconds: 40, meters: 20 },
				{ block: 0, repeat: 0, state: "done", seconds: 120, meters: 502 },
				{ block: 0, repeat: 1, state: "skip", seconds: 0, meters: 0 },
				{ block: 0, repeat: 2, state: "partial", seconds: 80, meters: null },
			],
		},
	};
	const rows = blockSummary(session);
	expect(rows.map((r) => r.delta)).toEqual([2, null, null, null]);
	expect(rows.map((r) => r.attempts)).toEqual([2, 1, 1, 0]);
	expect(rows.filter((r) => r.lap?.state === "done")).toHaveLength(1);
});

test("zero counts as a measure while gaps do not enter sensor averages", () => {
	expect(validMean([0, null, 90, undefined])).toBe(45);
	expect(validMean([undefined, null])).toBeNull();
	expect(shown(null, "W")).toBe("Non mesuré");
	expect(shown(0, "W")).toBe("0 W");
	expect(length(null)).toBe("Non mesuré");
	expect(duration(0)).toBe("0 s");
});

test("cycling totals ignore replaced sources, indoor and declared distances", () => {
	const base: Ride = {
		key: "t:1",
		name: "Tour",
		activity: "gravel",
		start: 1,
		meters: 9000,
		seconds: 3600,
		indoor: false,
		electric: false,
		declared: false,
		load: 0,
		source: "training",
		selected: true,
	};
	const records: Ride[] = [
		{ ...base, selected: false },
		{ ...base, key: "f:2", source: "fit", meters: 9230 },
		{ ...base, key: "t:3", indoor: true, seconds: 1200 },
		{ ...base, key: "t:4", declared: true },
	];
	expect(rideTotals(records)).toEqual({ count: 3, meters: 9230, indoor: 1200 });
	expect(rideTotals([records[2]]).meters).toBeNull();
});

test("an existing discovery recognizes the second author without adding distance or ranking", () => {
	const challenge: Challenge = {
		id: 1,
		title: "Passages",
		activity: "mtb",
		target: 10,
		progress: 2,
		items: ["Col des Prés", "Pont"],
		mine: ["Pont"],
		badge: true,
	};
	expect(contribution(challenge, "  COL  DES pres  ")).toEqual({ mine: false, duplicate: true, projected: 2 });
	expect(contribution(challenge, "pont").mine).toBeTrue();
	expect(contribution(challenge, "Route bleue").projected).toBe(3);
});

test("the montage uses explicit grants per asset and only completed chapters", () => {
	const board: Board = {
		admin: false,
		events: [1, 2].map((id) => ({
			id,
			name: "Col",
			activity: "gravel",
			start: 100,
			manager: false,
			phase: id === 1 ? "Finished" : "Scheduled",
		})),
		assets: ["photo", "track", "credit"].map((kind, i) => ({
			kind: kind as "photo" | "track" | "credit",
			key: kind,
			event: 1,
			label: kind,
			mine: true,
			allowed: i !== 1,
			lines: [],
		})),
		challenges: [],
	};
	const selection = { title: "  Tour  ", events: [2, 1], keys: ["photo", "track", "absent"], challenges: [42] };
	expect(edition(board, selection)).toEqual({ title: "Tour", events: [1], keys: ["photo"], challenges: [] });
	board.assets[0].allowed = false;
	expect(edition(board, selection).keys).toEqual([]);
	expect(edition(board, { ...selection, events: [], keys: ["credit"] }).keys).toEqual([]);
	expect(selection.keys).toEqual(["photo", "track", "absent"]);
});

test("reordering chapters or blocks leaves the confirmed order intact", () => {
	const original = [1, 3, 2];
	expect(swap(original, 1, 1)).toEqual([1, 2, 3]);
	expect(swap(original, 0, -1)).toEqual(original);
	expect(toggle(original, 3)).toEqual([1, 2]);
	expect(original).toEqual([1, 3, 2]);
});

test("a missing session deep link does not preselect or edit another ride", () => {
	const ride = { id: 8, name: "Les cols", start: 5, activity: "road", phase: "Scheduled", manager: true } as const;
	expect(clubSessionEvent([ride], null)).toBe(ride);
	expect(clubSessionEvent([ride], "8")).toBe(ride);
	for (const value of ["7", "8e0", "", "-1"]) {
		expect(clubSessionEvent([ride], value)).toBeUndefined();
	}
});
