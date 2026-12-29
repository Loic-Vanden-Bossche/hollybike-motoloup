import type {
	Stop, StopRequest,
} from "./stopAttendance";
import type {
	Incident, IncidentRequest,
} from "./incident";
import type {
	Plan, PlanRequest,
} from "./alternative";
import type { EEventStatus } from "../types/EEventStatus";

export const paces = {
	main: "Principal",
	easy: "Tranquille",
	steady: "Régulier",
	brisk: "Dynamique",
};
export const duties = {
	rider: "Pilote",
	lead: "Ouvreur",
	sweep: "Serre-file",
};
export const signals = {
	ok: "Tout va bien",
	pause: "Pause",
	fuel: "Besoin d’essence",
	mechanical: "Panne",
	meet: "Prochain arrêt",
};

export type Pace = keyof typeof paces;
export interface Member {
	branchDuty?: keyof typeof duties | null;
	branch?: number | null;
	id: number;
	name: string;
	pace: Pace;
	duty: keyof typeof duties;
	pilot?: number | null;
	signal?: keyof typeof signals;
	attendance: string;
	arrival?: number;
	reported?: number;
	organizer: boolean;
}
export interface Group {
	members: Member[];
	phase: EEventStatus;
	self: number;
	now: number;
}

export interface Post {
	branch?: number | null;
	id: number;
	author: number;
	name: string;
	at: number;
	version: number;
	text: string;
	pace?: Pace | null;
	announcement: boolean;
	pinned: boolean;
	required: boolean;
	confirmed: number[];
	likes: number[];
	options: string[];
	votes: number[];
	choice?: number | null;
}
export interface Board {
	group: Group;
	muted: boolean;
	posts: Post[];
	steps: {
		activity?: string;
		id: number;
		name: string;
	}[];
	stops: Stop[];
	incidents: Incident[];
	plans: Plan[];
	finish: number;
	originalFinish: number;
	sharingUntil: number;
}

export interface NewPost {
	branch?: number;
	action: "post";
	text: string;
	pace?: Pace;
	announcement: boolean;
	required: boolean;
	pinned: boolean;
	options: string[];
}
export type BoardRequest =
	NewPost | StopRequest | IncidentRequest | PlanRequest |
	{
		action: "extend";
		minutes: 30 | 60;
		expectedFinish: number;
	} |
	{
		action: "mute";
		value: boolean
	} |
	Pick<Post, "id" | "version"> & (
		{
			action: "like" | "pin";
			value: boolean
		} |
		{
			action: "edit";
			text: string
		} |
		{
			action: "vote";
			choice: number
		} |
		{ action: "confirm" | "delete" | "remind" }
	);
export interface BoardProps {
	data: Board;
	me: Member;
	busy: boolean;
	send: (request: BoardRequest) => Promise<boolean>;
}

export function messageText(note: string, meeting?: {
	from: string;
	to: string
}) {
	if (!meeting) { return note.trim(); }
	if (!meeting.from.trim() || !meeting.to.trim()) { return ""; }
	return [
		`Ancien rendez-vous · ${meeting.from.trim()}`,
		`Nouveau rendez-vous · ${meeting.to.trim()}`,
		note.trim(),
	].filter(Boolean).join("\n");
}

export function validOptions(values: string[]) {
	const options = values.map(option => option.trim().toLowerCase());
	return options.length === 0 ||
		options.length >= 2 && options.length <= 5 && options.every(option => option.length > 0 && option.length <= 80) &&
		new Set(options).size === options.length;
}

export function readReceipts(post: Post, group: Group) {
	const eligible = group.members.filter(m => post.required && post.author !== m.id && (!post.pace || post.pace === m.pace) && (post.branch == null || post.branch === m.branch));
	const confirmed = new Set(post.confirmed);
	const missing = eligible.filter(m => !confirmed.has(m.id));
	return {
		total: eligible.length,
		missing,
		canConfirm: missing.some(m => m.id === group.self),
	};
}
