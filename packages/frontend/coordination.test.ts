import { expect, test } from "bun:test";
import { readReceipts, type Board, type Member, type Post } from "./src/events/board";
import { EEventStatus } from "./src/types/EEventStatus";
import {
	arrival, canChoose, canMarkAtStop, crew, label, localInput, permissions, situation,
	type Branch, type Coordination,
} from "./src/events/coordination/model";
import { compare } from "./src/events/coordination/comparison";

const a: Branch = {
	id: 1, step: 13, order: 0, name: "Grenoble", kind: "short", pace: "easy", activity: "moto",
	depart: 100, at: 400, meeting: "Sommet", ready: "pending", lead: 1, sweep: 2, members: [1, 2, 3, 4],
};
const b: Branch = { ...a, id: 2, step: 17, order: 1, kind: "long", name: "Chambéry", members: [5, 6], lead: 5, sweep: 6 };
const groups = [a, b];
const roster: Member[] = [1, 2, 3, 4, 5, 6].map(id => ({
	id, name: String(id), organizer: false, branch: id < 5 ? 1 : 2,
	pace: "easy", duty: "rider", attendance: "pending", pilot: id === 4 ? 3 : null,
}));
const board: Board = {
	group: { self: 2, phase: EEventStatus.Now, now: 300, members: roster },
	finish: 400, sharingUntil: 350, originalFinish: 350, posts: [], muted: false, steps: [],
	plans: [{ step: 13, version: 3, meeting: "Col", state: "published", confirmed: [1], extraSeconds: 30, extraMeters: 100, pauses: 1 }],
	incidents: [{ id: 1, member: 4, kind: "flat", text: "", pace: "easy", at: 110, version: 1, state: "open" }],
	stops: [{ id: 1, at: 180, name: "Pause", closed: false,
		marks: [1, 3, 4, 5].map(member => ({ member, state: "here", version: 1 })) }],
};
const coord: Coordination = {
	version: 4, updated: 500, branches: groups, requests: [], marks: [],
	meal: [], mealOnly: false, briefing: "",
};
const message: Post = {
	id: 7, name: "Luc", author: 1, at: 320, text: "Col", version: 3, options: [], votes: [], likes: [],
	branch: 1, required: true, announcement: true, pinned: false, confirmed: [2, 4, 6],
};

test("two same-pace branches keep their letter and have independent rights, notices and receipts", () => {
	expect(label({ ...a, name: "Gare", order: 5 })).toEqual("A · Gare");
	expect(canMarkAtStop(roster[1], roster[2], groups)).toBe(true);
	expect(canMarkAtStop(roster[1], roster[5], groups)).toBe(false);
	expect(canMarkAtStop(roster[1], roster[2], [{ ...a, sweep: 3 }, b])).toBe(false);
	expect(permissions(a, roster[2]).canManage).toBe(false);
	expect(permissions({ ...a, lead: 3 }, roster[2]).lead).toBe(true);
	expect(permissions(a, roster[2]).lead).toBe(false);
	expect(readReceipts(message, board.group)).toEqual({ total: 3, missing: [roster[2]], canConfirm: false });
	const other = { ...message, branch: 2, at: 330 };
	expect(situation({ ...board, posts: [other, message] }, coord, a).latest).toBe(message);
	expect(situation({ ...board, posts: [other, message] }, coord, b).latest).toBe(other);
});

test("roll call separates people, drivers, absences and incidents without inferring GPS", () => {
	expect(crew(roster, 4).map(m => m.id)).toEqual([3, 4]);
	const status = situation(board, coord, a);
	expect(status.counts).toMatchObject({ present: 3, expected: 4, bikesHere: 2, bikes: 3 });
	expect(status.pending.map(m => m.id)).toEqual([2]);
	expect(status.help).toHaveLength(1);
	expect(status.plan?.version).toBe(3);
	const other = situation(board, coord, b);
	expect(other.help).toHaveLength(0);
	expect(other.counts.present).toBe(1);
	expect(other.plan).toBeUndefined();
	const awaiting = situation(board, { ...coord, marks: [{ member: 2, branch: 1, at: 120, state: "here" }] }, a);
	expect(awaiting.counts.present).toBe(3);
	const received = situation(board, { ...coord, marks: [{ member: 2, branch: 1, at: 210, state: "here" }] }, a);
	expect(received.counts.present).toBe(4);
	const pause = situation(board, { ...coord, marks: [{ member: 2, branch: 1, at: 210, state: "pause" }] }, a);
	expect(pause.pending).toHaveLength(0);
	expect(pause.paused.has(2)).toBe(true);
	expect(pause.counts.present).toBe(3);
	const away = { ...coord, requests: [{ id: 8, branch: 1, kind: "detach" as const, pending: [], members: [3, 4] }] };
	const resolved = situation({ ...board, incidents: [] }, away, a);
	expect(resolved.counts).toMatchObject({ present: 1, expected: 2, bikes: 2 });
	expect(resolved.away).toHaveLength(1);
});

test("20 motos and 23 riders keep exactly their crews after two riders move together", () => {
	const participants = Array.from({ length: 23 }, (_, i) => ({
		...roster[0], id: i+1, pilot: i >= 20 ? i-19 : null,
	}));
	const all = participants.map(m => m.id);
	const data = { ...board, stops: [], group: { ...board.group, members: participants } };
	for (const first of [[1, 21, 2, 22, 3, 23], [2, 22, 3, 23]]) {
		const other = all.filter(id => !first.includes(id));
		const count = [first, other].map((members, i) => situation(data, coord, { ...groups[i], members }).counts);
		expect(count[0].bikes + count[1].bikes).toBe(20);
		expect(count[0].expected + count[1].expected).toBe(23);
	}
});

test("a suggestion cannot replace a closed or incompatible loop", () => {
	expect(canChoose(a, b)).toBe(true);
	expect(canChoose({ ...a, closed: "Piste fermée" }, b)).toBe(false);
	expect(canChoose({ ...a, activity: "road" }, b)).toBe(false);
	expect(canChoose({ ...a, kind: "approach" }, b)).toBe(false);
	expect(arrival({}, Date.now())).toBe("Arrivée inconnue");
	const at = new Date(2027, 5, 1, 9, 20).getTime();
	expect(Date.parse(localInput(at))).toBe(at);
});

test("comparison routes each group using its own activity and refuses legacy car responses for cycling", async () => {
	const points = async (step: number) => step === 13 ? [5.5, 45.2] : [5.6, 45.3];
	const activities: string[] = [];
	const result = await compare([a, { ...b, activity: "gravel" }], [1, 2], points, async req => {
		activities.push(req.activity);
		return { status: 200, data: { meters: 12000, seconds: 600, shape: [req.start, req.end] } };
	}, new AbortController().signal);
	expect(activities).toEqual(["gravel", "moto"]);
	expect(result[0].costs.get(2)).toEqual({ error: "Liaison non vérifiée" });
	expect(result[1].costs.get(1)).toEqual({ meters: 12000, seconds: 600 });
	expect(result[1].costs.get(2)).toEqual({ meters: 0, seconds: 0 });
	const blocked = await compare(groups, [1], points, async () => ({ status: 422 }), new AbortController().signal);
	expect(blocked[0].costs.get(2)).toEqual({ error: "Aucun accès compatible" });
});
