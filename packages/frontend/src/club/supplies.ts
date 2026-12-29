import { api } from "../utils/useApi";

interface Supply {
	id: number;
	name: string;
	point: number[];
	category: string;
	verified?: number | null;
}

type Snapshot = {
	items: Supply[];
	at: number;
};

// Keep only the details needed for filtering a loaded route when the connection drops.
// Never reuse another session's directory, or show old entries after an access refusal.
export async function supplies(signal: AbortSignal) {
	const items: Supply[] = [];
	let after = 0;
	for (;;) {
		const response = await api<Supply[]>(`/places?after=${after}`, {
			signal,
			parseDates: false,
		});
		if (!response.data || !Array.isArray(response.data)) {
			throw new Error(response.status === 403 ? "Vous n’avez plus accès à ces lieux." : "Recherche de ravitaillement indisponible.");
		}
		for (const place of response.data) {
			if (!Number.isInteger(place.id) || place.id <= after) { throw new Error("Liste incomplète."); }
			after = place.id;
			if ([
				"water",
				"pump",
				"parking",
				"workshop",
				"charging",
				"shelter",
			].includes(place.category)) {
				const {
					id, name, category, point, verified,
				} = place;
				items.push({
					id,
					name,
					category,
					point,
					verified,
				});
			}
		}
		if (response.data.length < 200) {
			return {
				items,
				at: Date.now(),
			} satisfies Snapshot;
		}
	}
}
