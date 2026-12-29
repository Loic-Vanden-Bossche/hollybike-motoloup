type Member = {
	member: number;
	name: string;
	until?: number;
	sections: number[];
	renew: boolean;
	enabled: boolean
};
export type SeasonView = {
	year: number;
	admin: boolean;
	sections: {
		id: number;
		name: string
	}[];
	members: Member[];
	me: number;
};
export function recipients(members: Member[], selected: number[]) {
	return members.filter(m => selected.includes(m.member) && m.enabled && m.renew);
}
export function seasonCsv(data: SeasonView) {
	function quote(value: string) {
		const safe = /^\s*[+@=-]/.test(value) ? `'${value}` : value;
		return `"${safe.replace(/"/g, '""')}"`;
	}
	const rows = data.members.map(m => [
		String(data.year),
		m.name,
		m.until ? new Date(m.until).toLocaleDateString("fr-FR") : "",
		data.sections
			.filter(s => m.sections.includes(s.id))
			.map(s => s.name)
			.join(", "),
		m.renew ? "Oui" : "Non",
		m.enabled ? "Oui" : "Non",
	]);
	return (
		`\ufeff${
			[
				[
					"Saison",
					"Membre",
					"Échéance",
					"Sections",
					"À renouveler",
					"Relances",
				],
				...rows,
			]
				.map(row => row.map(quote).join(";"))
				.join("\r\n")}`
	);
}
