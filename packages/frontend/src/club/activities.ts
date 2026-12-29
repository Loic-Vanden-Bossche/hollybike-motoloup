export const practices = {
	moto: "Moto",
	road: "Vélo de route",
	leisure: "Balade sur voie verte",
	hybrid: "VTC",
	gravel: "Gravel",
	mtb: "VTT",
};
export type Activity = keyof typeof practices;
export const activities = Object.keys(practices) as Activity[];
export function activityOf(activity?: string | null): Activity {
	return activities.find(value => value === activity) ?? "moto";
}

export const speeds = {
	moto: 50,
	road: 23,
	leisure: 14,
	hybrid: 17,
	gravel: 16,
	mtb: 11,
};
export function estimatedTime(meters?: number, activity?: Activity, seconds?: number) {
	if (seconds != null && seconds > 0) { return seconds; }
	return meters && meters > 0 ? Math.max(60, Math.round(meters * 3.6 / speeds[activityOf(activity)])) : 0;
}
export interface Section {
	id: number;
	name: string;
	activities: Activity[];
	leaders: number[];
	equipment: string;
	vocabulary: string;
	subscribed: boolean;
}
export type Sections = {
	canManage: boolean;
	sections: Section[];
};
export function chooseSection(sections: Section[], id: number, current: Activity) {
	const section = sections.find(s => s.id === id);
	return {
		sectionId: section?.id ?? 0,
		activity: section && !section.activities.includes(current) ? section.activities[0] : current,
	};
}

export const effort = {
	easy: "Léger",
	moderate: "Modéré",
	hard: "Soutenu",
};
export const technical = {
	easy: "Facile",
	moderate: "Intermédiaire",
	hard: "Difficile",
};
export type Difficulty = {
	effort?: keyof typeof effort;
	technical?: keyof typeof technical;
	climbMeters?: number;
	waterGapMeters?: number;
	seconds?: number;
	note?: string;
};
export function difficultyFrom(form: FormData): Difficulty {
	const number = (name: string) => {
		const value = form.get(name);
		return value ? Number(value) : undefined;
	};
	const minutes = number("minutes");
	return {
		effort: (form.get("effort") || undefined) as Difficulty["effort"],
		technical: (form.get("technical") || undefined) as Difficulty["technical"],
		climbMeters: number("climbMeters"),
		waterGapMeters: number("waterGapMeters"),
		seconds: minutes == null ? undefined : minutes * 60,
		note: String(form.get("note") ?? "").trim() || undefined,
	};
}
