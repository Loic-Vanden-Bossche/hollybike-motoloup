import { expect, test } from "bun:test";
import {
	budget,
	choosePlaces,
	concurrent,
	coordinates,
	corrections,
	draft,
	impact,
	lineOf,
	mayPublish,
	slim,
	timedStops,
	type Choice,
	type Actual,
	type Loop,
	type Place,
	type Proposal,
	type Route,
	type Step,
	type View,
} from "./src/workshop/model";

const departure = Date.UTC(2027, 1, 23, 23);
const deadline = Date.UTC(2027, 1, 24, 2);
const start = [6, 45],
	via = [6.12, 45.3];
const request: Loop = {
	start,
	departure,
	deadline,
	pause: 30,
	margin: 15,
	activity: "gravel",
	kph: 20,
	technical: "easy",
};
const leg = { shape: [start, via], meters: 10000, seconds: 1800 };
const choice: Choice = {
	name: "A",
	legs: [leg, { ...leg, shape: [via, start] }],
	meters: 20000,
	seconds: 3600,
	arrival: departure + 90 * 60000,
	spare: 90,
	compatible: true,
	detail: "Retour à temps",
	issues: [],
};
const places: Place[] = [
	{ name: "Domicile", point: start, kind: "other" },
	{ name: "Col", point: via, kind: "pass" },
	{ name: "Village", point: [6.15, 45.4], kind: "village" },
];
const route: Route = {
	journey: 3,
	name: "Bois",
	meters: 20000,
	minutes: 60,
	pauses: [0, 30, 0],
	lines: [[start, via, start]],
	stops: [
		{ ...places[0], pause: 0 },
		{ ...places[1], pause: 30 },
		{ ...places[0], pause: 0 },
	],
};

test("overnight deadlines count each minute once, even when pauses consume the whole ride", () => {
	expect(budget(departure, deadline, 30, 15)).toEqual({ total: 180, available: 135 });
	expect(budget(departure, deadline, 165, 15).available).toBe(0);
	expect(budget(departure, departure - 60000, 0, 0).available).toBe(-1);
});
test("club and user coordinates preserve zero and reject missing or impossible values", () => {
	expect(coordinates(" 45.3, 6.12 ")).toEqual(via);
	expect(coordinates("0 0")).toEqual([0, 0]);
	for (const bad of ["", "0", "0,", " ,1", "1,NaN", "-90,0", "0,185", "0 1 2"])
		expect(coordinates(bad)).toBeUndefined();
});
test("the public preview only includes the remaining selected stops in the chosen order", () => {
	const selected = [2, 0, 1, 1, -1, 3].filter((i) => i !== 0);
	expect(choosePlaces(places, selected)).toEqual([places[2], places[1]]);
	expect(choosePlaces(places, [])).toEqual([]);
});
test("a chosen loop preserves departure, point order and the full break in the local copy", () => {
	expect(lineOf(choice)).toEqual([start, via, start]);
	const copy = draft(request, choice, ["Auberge"]);
	expect(copy.stops.map((s) => s.name)).toEqual(["Départ", "Auberge", "Arrivée"]);
	expect(copy.stops.map((s) => s.pause)).toEqual([0, 30, 0]);
	expect(copy.start).toBe(departure);
	expect(copy.kph).toBe(20);
	expect(copy.technical).toBe("easy");
	const direct = draft({ ...request, pause: 720 }, { ...choice, legs: [leg] });
	expect(direct.stops.reduce((s, n) => s + n.pause, 0)).toBe(720);
});
test("weather estimates use ordered stops even on a closed loop, never join disconnected tracks", () => {
	const points = timedStops(route);
	expect(points[0]).toEqual({ meters: 0, pause: 0 });
	expect(points[1].pause).toBe(30);
	expect(Math.abs(points[1].meters * 2 - points[2].meters)).toBeLessThan(2);
	expect(timedStops({ ...route, lines: [...route.lines, [start, via]] })).toEqual([]);
	const long = Array.from({ length: 81003 }, (_, i) => [i, 0]);
	const short = slim(long);
	expect(short.length).toBe(30000);
	expect(short[0]).toEqual(long[0]);
	expect(short.at(-1)).toEqual(long.at(-1));
});
test("changes include removed breaks and preserve unknown distances", () => {
	expect(impact(route, { ...route, meters: null, minutes: 105, pauses: [0, 0] })).toEqual({
		meters: null,
		minutes: 15,
		lost: [2],
	});
	expect(impact(route, { ...route, meters: 18000, minutes: null })).toEqual({
		meters: -2000,
		minutes: null,
		lost: [],
	});
});
test("breaks match by location within 20 metres and each replacement counts once", () => {
	const [first, stop, last] = route.stops!;
	const nearby = { ...stop, point: [via[0], via[1] + 0.00015] };
	const replaced = { ...stop, point: [via[0], via[1] + 0.00020] };
	expect(impact(route, { ...route, stops: [first, replaced, last] }).lost).toEqual([2]);
	const reordered = { ...route, stops: [first, first, nearby, last], pauses: [0, 0, 15, 0] };
	expect(impact(route, reordered).lost).toEqual([]);
	const repeated = { ...route, stops: [first, stop, stop, last], pauses: [0, 15, 15, 0] };
	expect(impact(repeated, reordered).lost).toEqual([3]);
	expect(impact(route, { ...route, stops: [] }).lost).toEqual([]);
	expect(impact(route, { ...reordered, stops: [] }).lost).toEqual([2]);
});
test("measured duration requires one measurement per step and a positive total, independently of breaks", () => {
	const steps = [1, 2].map(id => ({ id, current: route }) as Step);
	const records = [1, 2].map(step => ({ step, minutes: 45, pause: 0 }) as Actual);
	expect(corrections(steps, records, false)).toEqual({ duration: true, pauses: true });
	expect(corrections(steps, [records[0]], false)).toEqual({ duration: false, pauses: true });
	expect(corrections(steps, [records[0], { ...records[1], minutes: null }], true).duration).toBe(false);
	const stationary = records.map(r => ({ ...r, minutes: 0 }));
	expect(corrections(steps, stationary, true).duration).toBe(false);
	expect(corrections(steps, stationary, false).duration).toBe(true);
});
test("only current competing proposals can be reviewed and only managers publish approved versions before departure", () => {
	const p: Proposal = { id: 1, state: "approved", base: "v2", author: "Sam", at: 1, text: "Halte", route };
	const competing = { ...p, id: 2 };
	const obsolete = { ...p, id: 3, base: "v1" };
	const step = { base: "v2", proposals: [p, competing, obsolete, { ...p, id: 4, state: "declined" }] } as Step;
	const view = { start: departure, manager: true, phase: "Scheduled" } as View;
	expect(concurrent(step, p)).toEqual([competing]);
	expect(mayPublish(view, step, p, 1)).toBe(true);
	expect(mayPublish({ ...view, manager: false }, step, p, 1)).toBe(false);
	expect(mayPublish(view, step, p, departure)).toBe(false);
	expect(mayPublish(view, step, { ...p, state: "pending" }, 1)).toBe(false);
	expect(mayPublish(view, step, obsolete, 1)).toBe(false);
	expect(mayPublish({ ...view, phase: "Now" }, step, p, 1)).toBe(false);
});
