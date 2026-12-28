// Edits to the itinerary also advance the event revision. Merge untouched
// fields from the new snapshot, but never silently overwrite another edit.
export function mergeEventFields<T extends Record<string, string>>(original: T, draft: T, latest: T) {
	const form = { ...latest };
	const conflicts: (keyof T)[] = [];
	for (const key in original) {
		if (draft[key] === original[key]) { continue; }
		if (latest[key] !== original[key] && draft[key] !== latest[key]) { conflicts.push(key); }
		form[key] = draft[key];
	}
	return {
		form,
		conflicts,
	};
}

export function cents(text: string): number | undefined {
	const parts = /^(\d+)(?:[.,](\d{1,2}))?$/.exec(text.trim());
	if (!parts) { return undefined; }
	const amount = Number(parts[1]) * 100 + Number((parts[2] ?? "").padEnd(2, "0"));
	return amount <= 2147483647 ? amount : undefined;
}

export function euros(amount: number) {
	return (amount / 100).toLocaleString("fr-FR", {
		style: "currency",
		currency: "EUR",
	});
}

export function localMinute(date?: Date | null) {
	if (!date || !Number.isFinite(date.getTime())) { return ""; }
	return new Date(date.getTime() - date.getTimezoneOffset() * 60000).toISOString().slice(0, 16);
}

// Reject local times skipped by the daylight-saving transition. Preserve the original
// instant (including seconds and offset) when editing only non-date fields.
export function instant(text: string, original?: Date | null) {
	if (original && text === localMinute(original)) { return original; }
	const date = new Date(text);
	return text && localMinute(date) === text ? date : undefined;
}

// The API counts elapsed hours, including across daylight-saving transitions.
export function effectiveFinish(start: Date, end?: Date | null) {
	return end ?? new Date(start.getTime() + 4 * 3600000);
}

export function remainingMinutes(finish: number, originalFinish: number) {
	return Math.max(0, Math.min(180, 180 - Math.ceil((finish - originalFinish) / 60000)));
}
