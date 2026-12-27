import { expect, test } from "bun:test";
import { scanAtlas, type AtlasData } from "./src/club/atlas";
import { levels, riderProgress } from "./src/club/riderProgress";

const now = new Date(2026, 5, 6);
const date = +new Date(2025, 5, 6, 19, 30);
const empty = { records: [], bikes: [], companions: 0 };

test("the web journal uses the app's complete catalogue and exact level boundaries", () => {
	const initial = riderProgress(empty);
	expect(initial.badges.length).toBe(65);
	expect(new Set(initial.badges.map(b => b.title)).size).toBe(65);
	expect(initial.badges.every(b => b.count === 0)).toBe(true);
	expect(initial.xp).toBe(0);
	expect(initial.level).toBe(1);
	expect(levels.length).toBe(20);
	const first = riderProgress({ ...empty, records: [{ id: 1, date, meters: 99999 }] }, undefined, new Date(date));
	expect(first.xp).toBe(50);
	expect(first.level).toBe(2);
	expect(first.next.xp).toBe(125);
	expect(first.closest.title).toBe("La centaine");
	expect(first.badges.find(b => b.title === "Au sommet")?.count).toBeUndefined();
});

test("rides, calendar, service history and XP follow Flutter counting rules", () => {
	const book = {
		records: [
			{ id: 1, event: 3, meters: 249999, bike: 7, date },
			{ id: 2, event: 3, meters: 1, bike: 7, date },
			{ id: -3, meters: 750000, bike: 42, date: +now },
		],
		bikes: [
			{ id: 7, services: 0 },
			{ id: 9, services: 3, archived: true, photo: "jpeg" },
		],
		companions: 5,
	};
	const badges = riderProgress(book, undefined, now).badges;
	const count = (title: string) => badges.find(b => b.title === title)?.count;
	expect(count("Habitué du club")).toBe(2);
	expect(count("Premier anniversaire")).toBe(1);
	expect(count("Grand tourisme")).toBe(1000);
	expect(count("Double jeu")).toBe(2);
	expect(count("En bonne compagnie")).toBe(5);
	expect(count("Deuxième étape")).toBe(1);
	expect(count("En tandem")).toBe(1);
	expect(count("Bien en selle")).toBe(250);
	expect(count("Carnet d’entretien")).toBe(3);
	expect(count("Portrait de moto")).toBe(1);
	expect(count("Le bon rythme")).toBe(2);
	expect(count("Quatre saisons")).toBe(1);
});

test("the atlas keeps GPS segments separate and merges visits from the same outing", () => {
	const data: AtlasData = {
		departments: [["Savoie", [[50000,450000, 10000,0, 0,10000, -10000,0, 0,-10000]]]],
		countries: [["Italie", [[60000,450000, 10000,0, 0,10000, -10000,0, 0,-10000]]]],
		passes: [["pass", "Col test", 5.5, 45.5]],
	};
	const line = [[5.499, 45.5], [5.501, 45.5]];
	const traces = [
		{ id: 1, event: 7, lines: [line, line] },
		{ id: 2, event: 7, lines: [line, [[6.2,45.5], [6.25,45.5]]] },
		{ id: 3, event: 8, lines: [line] },
		{ id: 4, event: 9, lines: [[[5.490,45.5], [5.497,45.5]], [[5.503,45.5], [5.510,45.5]]] },
	];
	const atlas = scanAtlas(data, traces);
	expect(atlas.passes).toEqual(["Col test"]);
	expect(atlas.passPoints.map(point => point[0])).toEqual([0, 1, 2]);
	expect(atlas.passReturns).toBe(2);
	expect(atlas.ridePasses).toBe(1);
	expect(atlas.rideCountries).toBe(2);
	expect(atlas.visits).toEqual(traces.map(() => ["Savoie"]));
	expect(atlas.polygons[0][2]).toEqual([5.5, 45.5]);
	const progress = riderProgress({ ...empty, records: traces.map(t => ({ ...t, date })) }, atlas, now);
	expect(progress.badges.find(b => b.title === "Passeport")?.earned).toBe(true);
	expect(progress.badges.find(b => b.title === "Col favori")?.earned).toBe(false);
});
