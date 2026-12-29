import {
	cents, euros,
} from "./eventValues.ts";
import {
	Benefit, ExpenseSplit, ExpenseStatement, SplitMode,
} from "../types/TExpense.ts";

export const modes = {
	budget: "Association",
	individual: "Individuelle",
	equal: "Parts égales",
	custom: "Sur mesure",
};

export type Draft = {
	mode: SplitMode;
	service?: number;
	payer?: number;
	parts: Record<number, string>;
};

export function draftOf(split?: ExpenseSplit): Draft {
	return {
		mode: split?.mode ?? "budget",
		service: split?.service ?? undefined,
		payer: split?.payer,
		parts: Object.fromEntries((split?.shares ?? []).map(part => [part.user, (part.amount / 100).toFixed(2)])),
	};
}

export function forBenefit(draft: Draft, benefit: Benefit, data: ExpenseStatement): Draft {
	const people = data.members.filter(m => m.active);
	const payer = people.find(p => p.id === draft.payer)?.id ?? people.find(p => p.id === data.me)?.id;
	const users = people.filter(p => benefit.users.includes(p.id));
	return {
		mode: users.length === 1 ? "individual" : "equal",
		payer,
		service: benefit.id,
		parts: Object.fromEntries(users.map(p => [p.id, ""])),
	};
}

export function allocation(draft: Draft, total: number) {
	const users = Object.keys(draft.parts)
		.map(Number)
		.sort((a, b) => a - b);
	return users.map((user, i) => ({
		user,
		amount:
			draft.mode === "custom" ?
				cents(draft.parts[user]) ?? 0 :
				Math.floor(total / users.length) + (i < total % users.length ? 1 : 0),
	}));
}

export function toSplit(draft: Draft, total: number, data: ExpenseStatement): ExpenseSplit | undefined {
	if (draft.mode === "budget") {
		return { mode: "budget" };
	}
	const shares = allocation(draft, total);
	const active = new Set(data.members.filter(m => m.active).map(m => m.id));
	if (
		!draft.payer ||
		!active.has(draft.payer) ||
		(draft.mode === "individual" ? shares.length !== 1 : shares.length < 2) ||
		shares.some(s => s.amount <= 0 || !active.has(s.user)) ||
		shares.reduce((sum, s) => sum + s.amount, 0) !== total
	) {
		return;
	}
	return {
		mode: draft.mode,
		service: draft.service,
		payer: draft.payer,
		shares,
	};
}

interface SplitFieldsProps {
	data: ExpenseStatement;
	draft: Draft;
	day?: number;
	setDraft: (v: Draft) => void;
	total: number;
}

export function SplitFields({
	data, draft, setDraft, total, day,
}: SplitFieldsProps) {
	const people = data.members.filter(m => m.active);
	const byId = new Map(people.map(m => [m.id, m]));
	const missing =
		Object.keys(draft.parts).some(id => !byId.has(Number(id))) || !!draft.payer && !byId.has(draft.payer);
	const benefits = [...data.benefits ?? []].sort((a, b) => Number(b.day === day) - Number(a.day === day));
	const selected = allocation(draft, total);
	const left = total - selected.reduce((sum, s) => sum + s.amount, 0);
	const individual = draft.mode === "individual";
	function change(mode: SplitMode, payer = draft.payer ?? people.find(p => p.id === data.me)?.id) {
		const all = Object.fromEntries(people.map(person => [person.id, ""]));
		const parts =
			mode === "individual" ?
				payer ?
					{ [payer]: "" } :
					{} :
				draft.mode === "budget" || !draft.service && draft.mode === "individual" ?
					all :
					mode === "custom" && draft.mode === "equal" ?
						Object.fromEntries(selected.map(s => [s.user, (s.amount / 100).toFixed(2)])) :
						draft.parts;
		setDraft({
			mode,
			service: mode === "budget" ? undefined : draft.service,
			payer,
			parts,
		});
	}
	return (
		<fieldset className={"sm:col-span-2 min-w-0 rounded-2xl bg-surface-0/30 p-3 grid gap-3"}>
			<legend className={"font-semibold px-1"}>Répartition</legend>
			{ (benefits.length > 0 || !!draft.service) &&
				<label className="grid gap-1">
					Prestation
					<select
						className="ui-control p-2 min-w-0 w-full"
						value={draft.service ?? ""}
						onChange={(e) => {
							const choice = benefits.find(b => b.id === +e.currentTarget.value);
							setDraft(choice ? forBenefit(draft, choice, data) : {
								...draft,
								service: undefined,
							});
						}}
					>
						<option value="">Choisir librement les bénéficiaires</option>
						{ draft.service && !benefits.some(b => b.id === draft.service) &&
							<option value={draft.service}>Prestation archivée</option> }
						{ benefits.map(b =>
							<option key={b.id} value={b.id}>
								{ b.day === day ? "Cette journée · " : "" }
								{ new Date(`${b.date}T12:00`).toLocaleDateString("fr-FR") } · { b.name } · { b.users.length }{ " " }
								confirmé{ b.users.length > 1 ? "s" : "" }
							</option>) }
					</select>
					<small className="text-subtext-0">
						Choisir une prestation propose ses inscrits confirmés. Ajustez leurs parts avant validation. Les
						présences futures ne changeront pas cette dépense.
					</small>
				</label> }

			<div className={"grid grid-cols-2 gap-2"}>
				{ (Object.keys(modes) as SplitMode[]).map(mode =>
					<button
						key={mode}
						type={"button"}
						aria-pressed={draft.mode === mode}
						className={
							"min-h-11 px-2 py-2 text-sm rounded-full border border-surface-1 aria-pressed:border-teal aria-pressed:text-teal aria-pressed:bg-teal/10 transition-colors"
						}
						onClick={() => change(mode)}
					>
						{ modes[mode] }
					</button>) }
			</div>
			{ draft.mode === "budget" ?
				<p className={"text-sm text-subtext-0"}>Budget de la sortie, sans remboursement.</p> :
				<>
					{ missing &&
						<button
							type={"button"}
							className={"text-teal text-sm text-left font-semibold"}
							onClick={() =>
								setDraft({
									...draft,
									payer: draft.payer && byId.has(draft.payer) ? draft.payer : undefined,
									parts: Object.fromEntries(Object.entries(draft.parts).filter(([id]) => byId.has(Number(id)))),
								})}
						>
							Retirer les anciens inscrits de la répartition
						</button> }
					<label className={"grid gap-1"}>
						Payé par
						<select
							className={"ui-control p-2 min-w-0 w-full"}
							value={draft.payer && byId.has(draft.payer) ? draft.payer : ""}
							onChange={(e) => {
								const payer = Number(e.currentTarget.value);
								if (individual && (selected.length === 0 || !draft.service && selected[0].user === draft.payer)) {
									change(draft.mode, payer);
								} else {
									setDraft({
										...draft,
										payer,
									});
								}
							}}
						>
							<option value={""} disabled>
								Choisir une personne
							</option>
							{ people.map(p =>
								<option key={p.id} value={p.id}>
									{ p.name }
									{ p.id === data.me ? " (moi)" : "" }
								</option>) }
						</select>
					</label>
					<p className={"font-semibold text-sm"}>{ individual ? "Bénéficiaire" : "Bénéficiaires" }</p>
					{ data.members
						.filter(m => m.active || m.id in draft.parts)
						.map((m) => {
							const share = selected.find(s => s.user === m.id);
							return (
								<div key={m.id} className={"flex flex-wrap gap-2 justify-between items-center"}>
									<label className={"flex gap-2 items-center min-w-0 cursor-pointer min-h-9"}>
										<input
											type={individual ? "radio" : "checkbox"}
											checked={!!share}
											className={"accent-teal shrink-0 size-4"}
											onChange={() => {
												const parts = individual ? ({} as Record<number, string>) : { ...draft.parts };
												if (share && !individual) {
													delete parts[m.id];
												} else {
													parts[m.id] = "";
												}
												setDraft({
													...draft,
													parts,
												});
											}}
										/>
										<span className={"break-words min-w-0"}>
											{ m.name }
											{ !m.active && " (désinscrit)" }
										</span>
									</label>
									{ share &&
										(draft.mode === "custom" ?
											<input
												aria-label={`Part de ${m.name} (€)`}
												inputMode={"decimal"}
												className={"ui-control px-2 py-1 w-28 text-right"}
												value={draft.parts[m.id]}
												onInput={e =>
													setDraft({
														...draft,
														parts: {
															...draft.parts,
															[m.id]: e.currentTarget.value,
														},
													})}
											/> :
											<b>{ euros(share.amount) }</b>
										) }
								</div>
							);
						}) }
					{ draft.mode === "custom" &&
						<p role={"status"} className={left < 0 ? "text-red" : "text-teal"}>
							{ !left ?
								"Montant entièrement réparti" :
								`${left < 0 ? "En trop" : "Reste à répartir"} · ${euros(Math.abs(left))}` }
						</p> }
				</> }
		</fieldset>
	);
}

export function Balance({ data }: { data: ExpenseStatement }) {
	const net = data.net ?? data.paid - data.share;
	const name = (id: number) => data.members.find(m => m.id === id)?.name ?? `Ancien participant #${id}`;
	return (
		<section className={"grid gap-2 rounded-2xl bg-teal/10 p-4 mb-4 text-sm break-words"}>
			{ data.entries.length > 0 || net !== 0 ?
				<>
					<h3 className={"text-teal font-semibold text-base"}>
						{ net === 0 ?
							"Comptes équilibrés" :
							`${euros(Math.abs(net))} ${net > 0 ? "à recevoir" : "à rembourser"}` }
					</h3>
					<details>
						<summary className={"cursor-pointer"}>
							Avancé { euros(data.paid) } · Ma part { euros(data.share) }
						</summary>
						{ data.entries.map(e =>
							<p key={e.id} className={"mt-2"}>
								{ e.name } · avancé { euros(e.paid) } · part { euros(e.share) }
							</p>) }
					</details>
				</> :
				<p>Aucune dépense personnelle.</p> }
			{ data.transfers.length > 0 &&
				<p className={"font-semibold mt-1"}>{ data.manager ? "Virements du groupe" : "Mes virements" }</p> }
			{ data.transfers.map(t =>
				<div className={"flex flex-wrap gap-2 justify-between"} key={`${t.from}-${t.to}`}>
					<span className={"min-w-0"}>
						{ name(t.from) } → { name(t.to) }
					</span>
					<b className={"tabular-nums"}>{ euros(t.amount) }</b>
				</div>) }
			{ data.transfers.length > 0 &&
				<p className={"text-subtext-0 text-xs"}>Propositions après compensation. Paiements hors HollyBike.</p> }
		</section>
	);
}
