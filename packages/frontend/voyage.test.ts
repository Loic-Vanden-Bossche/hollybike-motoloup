import { expect, test } from "bun:test";
import {
	canOffer, civil, epoch, nearest, ordered, summary, validStops, within, zone, type Slot, type Stage, type Gear,
} from "./src/voyage/model";
import { allocation, draftOf, forBenefit, toSplit } from "./src/events/ExpenseSharing";
import type { ExpenseStatement, Benefit } from "./src/types/TExpense";

test("the ferry uses both local dates even when the browser is in a third timezone", () => {
	const start = epoch("2027-07-12T23:15", -180);
	expect(civil(start, -180)).toBe("2027-07-12T23:15");
	expect(civil(start + 45 * 60_000, 120)).toBe("2027-07-13T05:00");
	expect(zone(-210)).toBe("UTC−03:30");
});

test("pick a night by distance on the nearest segment and reject reversed stops", () => {
	const stages = [
		{ start: 0, end: 10000, line: [[4, 45], [4, 46]] },
		{ start: 10000, end: 20000, line: [[4, 46], [4, 46.5], [4, 47]] },
	] as Stage[];
	expect(nearest(stages, [4.01, 46.501])).toBe(15000);
	expect(validStops([10000, 15000], 20000)).toBe(true);
	for (const bad of [[0], [20000], [10000, 10000], [17000, 11000]]) {
		expect(validStops(bad, 20000)).toBe(false);
	}
});

test("arrival and departure include only the selected weekend services", () => {
	const ids = ordered([{ id: 8, start: 20 }, { id: 2, start: 10 }, { id: 7, start: 20 }, { id: 3, start: 23 }] as Slot[]).map(s => s.id);
	const choice = { from: 7, to: 8, services: [7, 8] };
	expect(within(ids, choice)).toEqual([7, 8]);
	expect(within(ids, { ...choice, to: 2 })).toEqual([]);
	expect(within(ids, { ...choice, from: 17 })).toEqual([]);
});

test("a pending offer occupies a seat until its deadline", () => {
	const s = { start: 50, capacity: 3, confirmed: 2, offered: 1, waiting: 1, deadline: 43 } as Slot;
	expect(canOffer(s, 42)).toBe(false);
	expect(canOffer({ ...s, offered: 0 }, 42)).toBe(true);
	expect(canOffer({ ...s, offered: 0 }, 43)).toBe(false);
});

test("unknown gear weight is visible and quantities are included", () => {
	expect(summary([{ quantity: 3, grams: 150 }, { quantity: 2, grams: null }] as Gear[])).toEqual({ known: 450, missing: 2 });
});

const statement = {
	me: 2, members: [1, 2, 3, 4].map(id => ({ id, active: id !== 4 })),
} as ExpenseStatement;
test("service attendance only seeds the expense, late confirmation never reallocates a cent", () => {
	const benefit = { id: 11, users: [2, 1, 4] } as Benefit;
	const draft = forBenefit(draftOf(), benefit, statement);
	expect(draft.payer).toBe(2);
	const split = toSplit(draft, 1001, statement)!;
	benefit.users.push(3);
	expect(split.service).toBe(11);
	expect(split.shares).toEqual([{ user: 1, amount: 501 }, { user: 2, amount: 500 }]);
	expect(toSplit(draftOf(split), 1001, statement)).toEqual(split);
	expect(allocation(draft, 1001)).toEqual(split.shares);
});

test("a single service guest can be paid by another member and corrections must balance", () => {
	const draft = forBenefit(draftOf(), { id: 12, users: [1] } as Benefit, statement);
	expect(toSplit(draft, 1200, statement)?.shares).toEqual([{ user: 1, amount: 1200 }]);
	const correction = { ...draft, mode: "custom" as const, parts: { 1: "9,99", 3: "2,00" } };
	expect(toSplit(correction, 1200, statement)).toBeUndefined();
	correction.parts[1] = "10";
	expect(toSplit(correction, 1200, statement)?.shares).toEqual([{ user: 1, amount: 1000 }, { user: 3, amount: 200 }]);
});
