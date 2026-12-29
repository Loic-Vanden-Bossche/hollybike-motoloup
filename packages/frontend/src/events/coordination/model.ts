import type {
	Activity, Difficulty,
} from "../../club/activities";
import type {
	Board, Member, Pace,
} from "../board";
import type { Step } from "../../club/routePlan";
import {
	attendance, canMark,
} from "../stopAttendance";

export const kinds = {
	approach: "Approche",
	short: "Boucle courte",
	long: "Boucle longue",
	summit: "Sommet",
};
export const readiness = {
	pending: "En attente",
	ready: "Groupe prêt",
	blocked: "Départ en attente",
	review: "À revérifier",
	go: "Départ confirmé",
};
export interface Window {
	from?: number | null;
	until?: number | null;
}
export interface BranchInput {
	name: string;
	kind: keyof typeof kinds;
	step: number;
	pace: Pace;
	depart: number;
	meeting: string;
	at: number;
	lead: number;
	sweep?: number | null;
	members: number[];
	order: number;
}
export interface Branch extends BranchInput, Window {
	id: number;
	activity: Activity;
	closed?: string | null;
	ready: keyof typeof readiness;
	reason?: string | null;
	updated?: number | null;
	source?: string | null;
	meters?: number | null;
	climb?: number | null;
	effort?: Difficulty["effort"] | null;
}
export interface Request {
	id: number;
	kind: "transfer" | "relay" | "detach";
	branch: number;
	to?: number | null;
	members: number[];
	pending: number[];
	text?: string | null;
	until?: number | null;
	meeting?: string | null;
}
export interface Meal extends Window {
	activity: Activity;
	people: number;
	vehicles: number;
	late: number;
}
export interface Coordination {
	version: number;
	branches: Branch[];
	requests: Request[];
	marks: {
		member: number;
		branch: number;
		state: "here" | "pause" | "left";
		at: number;
	}[];
	meeting?: string | null;
	at?: number | null;
	commonStep?: number | null;
	volunteer?: number | null;
	meal: Meal[];
	mealOnly: boolean;
	briefing: string;
	updated: number;
}
export type Command =
	BranchInput & {
		action: "branch";
		id?: number;
	} | {
		action: "close";
		branch: number;
		text: string;
	} | {
		action: "meeting";
		meeting: string;
		at: number;
		commonStep?: number;
		volunteer?: number;
	} | {
		action: "choose" | "go";
		branch: number;
	} | {
		action: "ready";
		branch: number;
		state: "ready" | "blocked";
		text?: string;
	} | {
		action: "eta";
		branch: number;
		from: number;
		until: number;
	} | {
		action: "transfer";
		branch: number;
		to: number;
		target: number;
	} | {
		action: "detach";
		branch: number;
		target: number;
		companion: number;
		text: string;
		meeting: string;
	} | {
		action: "relay";
		branch: number;
		target: number;
		until: number;
	} | {
		action: "endRelay" | "rejoin";
		id: number;
	} | {
		action: "answer";
		id: number;
		value: boolean;
	};

export interface Schedule {
	coord: Coordination;
	board: Pick<Board, "group">;
	me: Member;
	steps: Step[];
	start: number;
	locked: boolean;
	send: (command: Command) => Promise<boolean>;
}

export interface Programme extends Schedule { board: Board; }

export const letter = (id: number) => id > 26 ? String(id) : String.fromCharCode(64 + id);
export const label = (branch: Branch) => `${letter(branch.id)} · ${branch.name}`;
export const nameOf = (board: Pick<Board, "group">, id?: number | null) => board.group.members.find(m => m.id === id)?.name ?? "Membre indisponible";
export const time = (at: number) => new Date(at).toLocaleTimeString("fr-FR", {
	hour: "2-digit",
	minute: "2-digit",
});
export const when = (at: number, ref: number) =>
	new Date(at).toDateString() === new Date(ref).toDateString() ? time(at) :
		new Date(at).toLocaleString("fr-FR", {
			day: "numeric",
			month: "short",
			hour: "2-digit",
			minute: "2-digit",
		});
export const arrival = (item: Window, start: number) =>
	item.from == null || item.until == null ? "Arrivée inconnue" :
		item.from === item.until ? when(item.from, start) : `${when(item.from, start)} – ${when(item.until, start)}`;
export const localInput = (at: number) => new Date(at - new Date(at).getTimezoneOffset() * 60000).toISOString().slice(0, 16);

export function crew(members: Member[], id: number) {
	const pilot = members.find(m => m.id === id)?.pilot ?? id;
	return members.filter(m => m.id === pilot || m.pilot === pilot);
}

export function canChoose(branch: Branch, chosen?: Branch) {
	if (branch.closed) { return false; }
	if (!chosen) { return true; }
	return chosen.activity === branch.activity &&
		(chosen.kind === "short" && branch.kind === "long" || chosen.kind === "long" && branch.kind === "short");
}

export function permissions(branch: Branch, me: Member) {
	const lead = branch.lead === me.id;
	const sweep = branch.sweep === me.id;
	return {
		lead,
		sweep,
		canManage: me.organizer || lead || sweep,
	};
}

export function canMarkAtStop(me: Member, target: Member, branches: Branch[]) {
	if (me.organizer || me.id === target.id) { return true; }
	if (!branches.length) { return canMark(me, target); }
	const branch = branches.find(b => b.id === target.branch || b.members.includes(target.id));
	if (branch) { return permissions(branch, me).canManage; }
	return !target.branch && !me.branch && !branches.some(b => b.members.includes(me.id)) && canMark(me, target);
}

// A branch is identified by its immutable id. Paces and positions can be identical.
export function situation(board: Board, coord: Coordination, branch?: Branch) {
	const active = board.stops.find(s => !s.closed && (!branch || s.step == null || s.step === branch.step || s.step === coord.commonStep));
	const roster = board.group.members.filter(m => !branch || branch.members.includes(m.id));
	const away = coord.requests.filter(r => r.kind === "detach" && r.pending.length === 0 && (!branch || r.branch === branch.id));
	const detached = new Set(away.flatMap(r => r.members));
	const marks = new Map(active?.marks.map(m => [m.member, m]));
	for (const mark of coord.marks) {
		if (mark.branch !== branch?.id || mark.state === "pause" || active && mark.at < active.at) { continue; }
		if (!marks.has(mark.member)) {
			marks.set(mark.member, {
				member: mark.member,
				state: mark.state,
				version: 0,
			});
		}
	}
	const counts = attendance(roster.filter(m => !detached.has(m.id)), {
		id: 0,
		name: "",
		at: 0,
		closed: false,
		marks: [...marks.values()],
	});
	const paused = new Set(coord.marks.filter(m => m.branch === branch?.id && m.state === "pause" && (!active || m.at >= active.at)).map(m => m.member));
	const pending = counts.rows.filter(r => r.state === "pending" && !paused.has(r.member.id)).map(r => r.member);
	const help = board.incidents.filter(i => i.state !== "closed" && roster.some(m => m.id === i.member));
	const plan = board.plans.find(p => p.state === "published" && p.step === (branch?.step ?? active?.step));
	const [latest] = board.posts.filter(p => p.announcement && (p.branch == null || p.branch === branch?.id) && (!p.pace || p.pace === branch?.pace))
		.sort((a, b) => b.at - a.at);
	return {
		active,
		counts,
		away,
		detached,
		pending,
		paused,
		help,
		plan,
		latest,
	};
}
