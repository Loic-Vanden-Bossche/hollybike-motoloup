export type Invitation = {
	verify: string;
	association: number;
	invitation: number;
	role: "User" | "Admin" | "Root";
};

export function invitationFrom(search: string): Invitation | undefined {
	const params = new URLSearchParams(search);
	const verify = params.get("verify")?.replace(/ /g, "+");
	const association = Number(params.get("association"));
	const invitation = Number(params.get("invitation"));
	const role = params.get("role");
	if (
		!verify ||
		!Number.isSafeInteger(association) ||
		association <= 0 ||
		!Number.isSafeInteger(invitation) ||
		invitation <= 0 ||
		role !== "User" && role !== "Admin" && role !== "Root"
	) {
		return;
	}
	return {
		verify,
		association,
		invitation,
		role,
	};
}

// Only navigate to a local ride. The proof never controls the API origin.
export function afterJoining(search: string) {
	const value = new URLSearchParams(search).get("event") ?? "";
	const event = /^\d+$/.test(value) ? Number(value) : 0;
	return Number.isSafeInteger(event) && event > 0 ? `/balades/${event}` : "/balades";
}

export function inviteForRide(link: string, origin: string, event?: number) {
	const url = new URL("/invite", origin);
	url.search = new URL(link, origin).search;
	url.searchParams.delete("event");
	if (event) {
		url.searchParams.set("event", String(event));
	}
	return url.href;
}

export function privateCalendar(path: string, backend: string) {
	if (!/^\/api\/[a-zA-Z0-9._/-]+$/.test(path) || path.includes("..")) {
		return;
	}
	const origin = new URL(backend);
	if (!["https:", "http:"].includes(origin.protocol) || origin.username || origin.password) {
		return;
	}
	return new URL(path, origin).href;
}

export function civilTime(minutes?: number | null) {
	return minutes == null ?
		"" :
		`${String(Math.floor(minutes / 60)).padStart(2, "0")}:${String(minutes % 60).padStart(2, "0")}`;
}

export function countLabel(value: number, label: string, plural = `${label}s`) {
	return `${value} ${value > 1 ? plural : label}`;
}

export function minutes(value: FormDataEntryValue | null) {
	if (!value) {
		return null;
	}
	const [hour, minute] = String(value).split(":");
	return Number(hour) * 60 + Number(minute);
}

export function checkpointKey(backend: string, user: number, event: number, team: string, station: number) {
	return `hollybike:rally:${JSON.stringify([
		backend,
		user,
		event,
		team,
		station,
	])}`;
}

export const agendaTabs = {
	agenda: "Agenda",
	inscriptions: "Mes inscriptions",
	filtres: "Filtres de sorties",
	interclubs: "Interclubs",
};

export type AgendaTab = keyof typeof agendaTabs;

export function agendaPosition(search: URLSearchParams) {
	const raw = search.get("onglet") ?? "";
	const tab: AgendaTab = Object.prototype.hasOwnProperty.call(agendaTabs, raw) ? raw as AgendaTab : "agenda";
	const page = search.get("page") ?? "";
	return {
		tab,
		page: (tab === "agenda" || tab === "inscriptions") && /^[1-9]\d{0,6}$/.test(page) ? Number(page) : 1,
	};
}

// Only carry where the member came from. Never copy a filter, invite proof or unrelated query.
export function agendaParams(position: ReturnType<typeof agendaPosition>) {
	const params = new URLSearchParams();
	if (position.tab !== "agenda") { params.set("onglet", position.tab); }
	if (position.page > 1) { params.set("page", String(position.page)); }
	return params;
}

export function withAgenda(path: string, position: ReturnType<typeof agendaPosition>) {
	const params = agendaParams(position);
	return params.size ? `${path}${path.includes("?") ? "&" : "?"}${params}` : path;
}
