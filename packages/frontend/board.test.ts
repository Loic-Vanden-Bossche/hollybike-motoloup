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

import { attendance, canMark, type Stop } from "./src/events/stopAttendance";

test("roll call counts people and bikes separately per pace and ignores the earlier check-in", () => {
	const participants: Member[] = Array.from({ length: 12 }, (_, i) => ({
		...members[0], id: i + 1, attendance: "here", pilot: i >= 10 ? i - 9 : null,
		pace: i === 9 ? "main" : "brisk",
	}));
	const stop: Stop = {
		id: 1, at: 0, name: "La Grave", closed: false,
		marks: participants.slice(1).map(({ id }) => ({
			member: id, version: 1, state: id === 10 ? "meet" : id === 12 ? "left" : "here",
		})),
	};
	const total = attendance(participants, stop);
	expect(total).toMatchObject({ present: 9, expected: 10, bikesHere: 8, bikes: 9 });
	expect(total.rows[0]).toMatchObject({ state: "pending", version: 0 });
	stop.marks.push({ member: 1, version: 1, state: "here" });
	expect(attendance(participants, stop, "brisk")).toMatchObject({ present: 10, expected: 10, bikesHere: 9, bikes: 9 });
	expect(attendance(participants, stop, "main")).toMatchObject({ present: 0, expected: 0, bikesHere: 0, bikes: 0 });
	expect(attendance(participants, { ...stop, id: 2, marks: [] })).toMatchObject({ present: 0, expected: 12, bikes: 10 });
});

test("roll call allows self, organizer or group leaders with the same pace", () => {
	const [organizer, rider, samePace, differentPace] = members;
	expect(canMark(rider, rider)).toBe(true);
	expect(canMark(organizer, differentPace)).toBe(true);
	expect(canMark(rider, samePace)).toBe(false);
	for (const duty of ["lead", "sweep"] as const) {
		expect(canMark({ ...rider, duty }, samePace)).toBe(true);
		expect(canMark({ ...rider, duty }, differentPace)).toBe(false);
	}
});
