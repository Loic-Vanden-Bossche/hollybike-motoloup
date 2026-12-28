import type {
	Member, Pace,
} from "./board";

export const stopStates = {
	here: "Sur place",
	pending: "Attendu",
	left: "Parti de son côté",
	meet: "Prochain arrêt",
};
export type StopState = keyof typeof stopStates;
export interface Mark {
	member: number;
	state: StopState;
	version: number;
}
export interface Stop {
	id: number;
	step?: number | null;
	name: string;
	at: number;
	closed: boolean;
	marks: Mark[];
}

export type StopRequest = {
	action: "startStop";
	text: string;
	step?: number;
} | {
	action: "mark";
	id: number;
	target: number;
	state: StopState;
	version: number;
} | {
	action: "endStop";
	id: number;
};

export function canMark(me: Member, target: Member) {
	return me.id === target.id || me.organizer ||
		me.pace === target.pace && (me.duty === "lead" || me.duty === "sweep");
}

export function attendance(members: Member[], stop: Stop, pace?: Pace) {
	const marks = new Map(stop.marks.map(mark => [mark.member, mark]));
	const rows = members.filter(m => !pace || m.pace === pace).map((member) => {
		const mark = marks.get(member.id);
		return {
			member,
			state: mark?.state ?? "pending",
			version: mark?.version ?? 0,
		};
	});
	const expected = rows.filter(r => r.state === "here" || r.state === "pending");
	const present = expected.filter(r => r.state === "here");
	return {
		rows,
		expected: expected.length,
		present: present.length,
		bikes: expected.filter(r => r.member.pilot == null).length,
		bikesHere: present.filter(r => r.member.pilot == null).length,
	};
}
