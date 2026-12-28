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
const group: Group = { self: 2, now: 0, members, phase: EEventStatus.Scheduled };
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

import { coordinates, incidentActions, pointLifetime, type Incident } from "./src/events/incident";

const report: Incident = {
	id: 1, version: 1, member: 2, kind: "flat", text: "", at: 0, pace: "brisk", state: "open",
};

test("a rider cannot take their own incident and a helper can hand over or report a fix", () => {
	const [organizer, caller, helper] = members;
	expect(incidentActions(caller, report)).toEqual({ take: false, release: false, fixed: false, closeIncident: true });
	expect(incidentActions(helper, report).take).toBe(true);
	expect(incidentActions({ ...helper, pace: "main" }, report).take).toBe(false);
	expect(incidentActions({ ...organizer, pace: "main" }, report).take).toBe(true);
	const taken = { ...report, helper: helper.id, state: "taken" as const };
	expect(incidentActions(helper, taken)).toEqual({ take: false, release: true, fixed: true, closeIncident: false });
	expect(incidentActions(caller, taken).fixed).toBe(false);
	expect(incidentActions(organizer, taken).closeIncident).toBe(true);
	const fixed = { ...taken, state: "fixed" as const };
	expect(incidentActions(helper, fixed)).toEqual({ take: false, release: true, fixed: false, closeIncident: false });
	expect(incidentActions(caller, fixed).closeIncident).toBe(true);
});

test("closed incidents expose no controls and GPS values use a decimal point even on the meridian", () => {
	for (const me of members) {
		expect(Object.values(incidentActions(me, { ...report, helper: 3, state: "closed" })).some(Boolean)).toBe(false);
	}
	expect(coordinates({ lat: 45.123456, lon: 0 })).toBe("45.12346, 0.00000");
});

test("an incident location expires on closure or deadline with a two hour maximum", () => {
	const shared = { ...report, lat: 0, lon: 0, expires: 3600000 };
	expect(pointLifetime(report, 5000)).toEqual(0);
	expect(pointLifetime(shared, 5000)).toEqual(3595000);
	expect(pointLifetime(shared, 3600000)).toEqual(0);
	expect(pointLifetime({ ...shared, state: "closed" }, 10000)).toEqual(0);
	expect(pointLifetime({ ...shared, expires: 9000000 }, 0)).toEqual(7200000);
});

import { compareTracks, roadbookTrack, validTrack } from "./src/events/alternative";
import { trackFile, type Line } from "./src/club/routePlan";

function book(length: number): Line {
	const points = [[6, 45, 0], [6.012, 45, 1000], [6.031, 45.01, length]];
	return {
		points,
		feature: { properties: { roadbook: {
			version: 1,
			doc: {
				avoidTolls: true, avoidHighways: true, profile: "scenic",
				stops: points.map((point, i) => ({ point, kind: i === 1 ? "pause" : "via", name: String(i), pause: i === 1 ? 15 : 0 })),
			},
			sections: [{ end: 1, seconds: 100 }, { end: 2, seconds: 200 }],
			junctions: [{ index: 1, road: "D 9", roundabout: true }],
		} } },
	};
}

test("plan B compares measured distance and full duration including event pause overrides", () => {
	const original = roadbookTrack(book(3000), [0, 10, 0]);
	const alternate = roadbookTrack(book(2500));
	expect(compareTracks(original, alternate)).toMatchObject({ extraMeters: -500, extraSeconds: 300 });
	expect(alternate.schedule[1]).toMatchObject({ arrival: 100, departure: 1000, pause: 15 });
	expect(alternate.schedule[2].arrival).toBe(1200);
	expect(alternate.navigation?.marks).toEqual([{ at: 1000, road: "D 9", circle: true }]);
	const gpx = trackFile([{ points: alternate.points, name: "Lac & col" }]);
	expect(gpx).toContain("Lac &amp; col");
	expect(gpx).toContain('<trkpt lat="45.01" lon="6.031"/>');
	expect(gpx).not.toContain("2500");
});

test("plan B rejects malformed tracks and avoids inventing a schedule for GPX imports", () => {
	expect(() => roadbookTrack({ points: book(3000).points, feature: {} })).toThrow();
	expect(() => roadbookTrack(book(3000), [0, 400, 0])).toThrow();
	expect(() => roadbookTrack(book(1000))).toThrow();
	const track = roadbookTrack(book(3000));
	expect(validTrack({ ...track, schedule: [] })).toBe(true);
	expect(validTrack({ ...track, points: [[6,45,0],[6,45,1]], schedule: [] })).toBe(false);
	expect(validTrack({ ...track, points: [[6,45,0],[6,86,1]], schedule: [] })).toBe(false);
	expect(validTrack({ ...track, schedule: track.schedule.slice(0, 2) })).toBe(false);
	expect(validTrack({ ...track, schedule: track.schedule.map(s => ({ ...s, departure: s.departure + 60 })) })).toBe(false);
});

import { effectiveFinish, remainingMinutes } from "./src/events/eventValues";

test("the four-hour fallback uses elapsed time across midnight and DST, preserving an explicit finish", () => {
	const start = new Date("2026-03-28T23:15:00+01:00");
	expect(effectiveFinish(start).toISOString()).toBe("2026-03-29T02:15:00.000Z");
	const custom = new Date("2026-03-29T10:00:00+02:00");
	expect(effectiveFinish(start, custom)).toEqual(custom);
});

test("extension choices are bounded by the initial deadline plus three hours", () => {
	const initial = Date.parse("2026-03-28T23:15:00+01:00");
	for (const [added, available] of [[0, 180], [30, 150], [120, 60], [150, 30], [180, 0], [240, 0]]) {
		expect(remainingMinutes(initial + added * 60000, initial)).toBe(available);
	}
});
