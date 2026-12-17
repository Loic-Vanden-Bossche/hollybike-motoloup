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
