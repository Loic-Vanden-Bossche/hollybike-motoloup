import { expect, test } from "bun:test";
import { messageText, readReceipts, validOptions, type Group, type Member, type Post } from "./src/events/board";
import { EEventStatus } from "./src/types/EEventStatus";

test("the meeting template requires both places and keeps optional details", () => {
	expect(messageText("  Bonjour  ")).toBe("Bonjour");
	expect(messageText("suite", { from: "  ", to: "Parking" })).toBe("");
	expect(messageText("", { from: "Parking", to: "" })).toBe("");
	const change = { from: " Place ", to: "Col " };
	expect(messageText("", change)).toBe("Ancien rendez-vous · Place\nNouveau rendez-vous · Col");
	expect(messageText("  10 h ", change)).toBe("Ancien rendez-vous · Place\nNouveau rendez-vous · Col\n10 h");
});

test("polls are optional with two to five unique, nonempty options of at most 80 characters", () => {
	for (const values of [[], ["A", "B"], ["1", "2", "3", "4", "X".repeat(80)]]) {
		expect(validOptions(values)).toBe(true);
	}
	for (const values of [["1"], ["1", " "], ["Oui", " OUI "], ["1", "2", "3", "4", "5", "6"], ["1", "X".repeat(81)]]) {
		expect(validOptions(values)).toBe(false);
	}
});

const members: Member[] = [1, 2, 3, 4].map(id => ({
	id, name: String(id), pace: id === 4 ? "main" : "brisk", organizer: id === 1 || id === 4,
	duty: "rider", attendance: "pending",
}));
const group: Group = { self: 2, members, phase: EEventStatus.Scheduled };
const post: Post = {
	id: 1, version: 1, text: "Départ à 9 h", at: 100, pace: "brisk", author: 1,
	name: "1", announcement: true, required: true, pinned: true,
	confirmed: [3, 4, 5], likes: [], options: [], votes: [],
};

test("read receipts exclude the author, other paces and departed participants", () => {
	expect(readReceipts(post, group)).toEqual({ total: 2, missing: [members[1]], canConfirm: true });
	for (const self of [1, 3, 4]) {
		expect(readReceipts(post, { ...group, self }).canConfirm).toBe(false);
	}
	expect(readReceipts({ ...post, required: false }, group).canConfirm).toBe(false);
});

test("editing clears previous confirmations and an untargeted change includes every pace", () => {
	const edit = { ...post, version: 2, pace: null, confirmed: [] };
	expect(readReceipts(edit, { ...group, self: 4 })).toEqual({ total: 3, missing: members.slice(1), canConfirm: true });
});
