import { useState } from "preact/hooks";
import {
	Droplets, BatteryCharging, Fuel, Utensils,
} from "lucide-preact";
import { Button } from "../components/Button/Button";
import {
	Field, Tabs, dateLabel,
} from "../club/shared";
import {
	practices, type Activity,
} from "../club/activities";
import { localMinute } from "../events/eventValues";
import { distance } from "../journey/metrics";
import { useEventDecision } from "../events/EventDecision";
import {
	resources, type Context, type Gap,
} from "./model";

export function Autonomy({ ctx }: { ctx: Context }) {
	const {
		day, view,
	} = ctx;
	const gaps = view.gaps.filter(g => g.day === day.id);
	const [chosen, select] = useState<Activity>();
	const modes = [...new Set(gaps.map(g => g.activity))];
	const activity = chosen && modes.includes(chosen) ? chosen : modes[0];
	if (!activity) {
		return (
			<p>Ajoutez un parcours et sa distance dans Réservations pour comparer les points de ravitaillement.</p>
		);
	}
	return (
		<div className="hb-stack">
			<div className="hb-between">
				<h2>Autonomie</h2>
				{ modes.length > 1 &&
					<Field name="Pratique">
						<select value={activity} onChange={e => select(e.currentTarget.value as Activity)}>
							{ modes.map(m =>
								<option key={m} value={m}>
									{ practices[m] }
								</option>) }
						</select>
					</Field> }
			</div>
			<p>
				{ practices[activity] } · { distance(gaps.find(g => g.activity === activity)?.total) } roulés. La plus
				longue portion sans solution est calculée entre le départ, les haltes et l’arrivée. Vérifiez la
				disponibilité des arrêts avant de partir.
			</p>
			<small>
				Déclaration facultative par ressource. Le groupe voit la limite la plus basse et le nombre de réponses
				manquantes. Les données de votre garage restent privées.
			</small>
			{ gaps
				.filter(g => g.activity === activity)
				.map(g =>
					<Resource key={activity + g.kind} gap={g} ctx={ctx} />) }
		</div>
	);
}
function Resource({
	gap, ctx,
}: {
	gap: Gap;
	ctx: Context
}) {
	const {
		day, view, editable, busy, send,
	} = ctx;
	const {
		kind, total, longest, alternative, limit, activity,
	} = gap;
	const Icon = {
		water: Droplets,
		food: Utensils,
		power: BatteryCharging,
		fuel: Fuel,
	}[kind];
	const [form, add] = useState<"stop" | "other">();
	const [source, edit]=useState<number>();
	const item=view.supplies.find(s => s.id===source);
	const matches = (p: {
		day: number;
		kind: string;
		activity: string
	}) =>
		p.day === day.id && p.activity === activity && p.kind === kind;
	const points = view.supplies.filter(matches).sort((a, b) => a.meters - b.meters);
	const declared = view.needs.find(matches);
	const {
		ask, dialog,
	} = useEventDecision();
	const active = !["Finished", "Cancelled"].includes(view.phase);
	const payload = {
		kind,
		activity,
		day: day.id,
	};
	return (
		<section className="hb-item">
			{ dialog }
			<div className="hb-between">
				<h3 className="hb-row">
					<Icon size={18} />
					{ resources[kind] }
				</h3>
				<span className="hb-chip">{ gap.missing } { gap.missing > 1 ? "déclarations manquantes" : "déclaration manquante" }</span>
			</div>
			<div className="hb-between">
				<strong className={limit != null && longest > limit ? "text-yellow" : ""}>
					Sans solution · { distance(longest) }
				</strong>
				<span>Avec repli · { distance(alternative) }</span>
				<span>Limite du groupe · { limit ? distance(limit) : "Inconnue" }</span>
			</div>
			<div aria-hidden="true" className="mx-3 my-3 h-1.5 rounded-full relative bg-surface-1">
				{ points.map(s =>
					<i
						key={s.id}
						style={{ left: `${Math.min(100, s.meters * 100 / Math.max(1, total))}%` }}
						className={`absolute -translate-x-1/2 -translate-y-1/4 w-3 h-3 ring-2 ring-mantle ${s.backup ? "bg-copper rotate-45" : "bg-teal rounded-full"}`}
					/>) }
			</div>
			{ points.map(s =>
				<div key={s.id} className="hb-between">
					<span>
						<strong className={s.backup ? "text-copper" : "text-teal"}>
							{ s.backup ? "Repli" : "Halte" } · { distance(s.meters) }
						</strong>{ " " }
						· { s.name }
					</span>
					<small>{ s.checked ? `Vérifié le ${dateLabel(s.checked, false)}` : "À vérifier" }</small>
					{ editable && !form && <button className="text-teal" disabled={busy} onClick={() => { edit(s.id);add(s.backup?"other":"stop"); }}>Modifier</button> }
					{ editable &&
						<button
							className="text-red"
							disabled={busy}
							onClick={async () => {
								if (
									await ask({
										title: "Retirer cette halte ?",
										description: s.name,
										danger: true,
										action: "Retirer",
									})
								) {
									await send({
										action: "removeSupply",
										id: s.id,
									});
								}
							}}
						>
							Retirer
						</button> }
				</div>) }
			<div className="hb-row">
				{ active &&
					<details>
						<summary>{ declared ? `Ma limite · ${distance(declared.meters)}` : "Renseigner mon besoin" }</summary>
						<form
							className="hb-list"
							onSubmit={async (e) => {
								e.preventDefault();
								await send({
									action: "need",
									need: {
										...payload,
										meters: Math.round(Number(new FormData(e.currentTarget).get("km")) * 1000),
									},
								});
							}}
						>
							<Field name="Distance maximale sans arrêt (km)">
								<input
									key={declared?.meters}
									type="number"
									name="km"
									required
									min=".001"
									step=".001"
									max="5000"
									defaultValue={declared ? declared.meters / 1000 : ""}
								/>
							</Field>
							<div className="hb-row">
								<Button type="submit" disabled={busy}>
									Enregistrer mon besoin
								</Button>
								{ declared &&
									<Button
										type="button"
										disabled={busy}
										tone="secondary"
										onClick={() => send({
											action: "need",
											need: {
												...payload,
												meters: 0,
											},
										})}
									>
										Retirer ma déclaration
									</Button> }
							</div>
						</form>
					</details> }
				{ editable && !form &&
					<>
						<Button tone="secondary" onClick={() => { edit(undefined);add("stop"); }}>
							Ajouter une halte
						</Button>
						<Button tone="secondary" onClick={() => { edit(undefined);add("other"); }}>
							Prévoir une alternative
						</Button>
					</> }
			</div>
			{ editable && form &&
				<form
					className="hb-list"
					onSubmit={async (e) => {
						e.preventDefault();
						const f = new FormData(e.currentTarget);
						const when = String(f.get("date"));
						const supply = {
							...payload,
							id: item?.id??0,
							backup: form === "other",
							name: String(f.get("name")).trim(),
							meters: Math.round(Number(f.get("km")) * 1000),
							checked: when ? new Date(`${when }T00:00`).getTime() : undefined,
						};
						if (await send({
							action: "supply",
							supply,
						})) { add(undefined); }
					}}
				>
					<Tabs
						items={{
							stop: "Halte",
							other: "Repli",
						}} current={form} onSelect={add}
					/>
					<div className="hb-grid">
						<Field name="Nom">
							<input name="name" required defaultValue={item?.name} maxLength={100} />
						</Field>
						<Field name="Depuis le départ (km)">
							<input name="km" type="number" step=".001" min="0" defaultValue={item ? item.meters/1000 : ""} max={total / 1000} required />
						</Field>
						<Field name="Vérification facultative">
							<input name="date" type="date" defaultValue={item?.checked?localMinute(new Date(item.checked)).slice(0, 10):""} max={localMinute(new Date()).slice(0, 10)} />
						</Field>
					</div>
					<div className="hb-row">
						<Button type="submit" loading={busy}>
							Enregistrer l’arrêt
						</Button>
						<Button type="button" tone="secondary" onClick={() => add(undefined)}>
							Annuler
						</Button>
					</div>
				</form> }
		</section>
	);
}
