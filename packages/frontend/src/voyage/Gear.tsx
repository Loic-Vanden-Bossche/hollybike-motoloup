import { useState } from "preact/hooks";
import {
	Backpack, Scale,
} from "lucide-preact";
import { Button } from "../components/Button/Button";
import {
	Tabs, Field,
} from "../club/shared";
import { useEventDecision } from "../events/EventDecision";
import {
	calendar, summary, type Gear as Item, type Context,
} from "./model";

function weight(items: Item[]) {
	const {
		known, missing,
	} = summary(items);
	const shown = (known / 1000).toLocaleString("fr-FR");
	if (!missing) { return `${shown} kg`; }
	return `${known ? `${shown} kg connus · ` : ""}${missing} sans poids renseigné`;
}

export function Gear({ ctx }: { ctx: Context }) {
	const {
		view, day, send, busy, editable, slots,
	} = ctx;
	const [tab, set] = useState<"mine" | "club">("club");
	const [mode, group] = useState<"carrier" | "bag">("carrier");
	const [adding, show] = useState(false);
	const {
		dialog, ask,
	} = useEventDecision();
	const personal = tab === "mine";
	const active = !["Finished", "Cancelled"].includes(view.phase);
	const manage = editable || personal && active;
	const today = view.gear.filter(i => i.day === day.id);
	const carried = today.filter(i => i.carrier === view.self);
	const visible = today.filter(i => i.personal === personal);
	const byPerson = mode === "carrier" && !personal;
	const groups = new Map<string, Item[]>();
	for (const item of visible) {
		const name = byPerson ? String(item.carrier ?? 0) : item.bag || "Sans sacoche";
		groups.set(name, [...groups.get(name) ?? [], item]);
	}
	const other = view.days.filter(d => d.id !== day.id && view.gear.some(i => i.day === d.id && i.personal === personal));
	const present = view.manager && !view.participation || slots.some(s => s.mine === "confirmed");
	return (
		<div className="hb-stack">
			{ dialog }
			<div className="hb-between">
				<h2 className="hb-row">
					<Backpack size={20} />
					Matériel commun
				</h2>
				<Tabs
					items={{
						club: "Groupe",
						mine: "Ma liste privée",
					}}
					current={tab}
					onSelect={(t) => {
						show(false);
						set(t);
					}}
				/>
			</div>
			<div className="hb-item" data-active>
				<strong className="text-teal hb-row">
					<Scale size={17} />
					Ma charge du jour · { weight(carried) }
				</strong>
				<small>
					Objets personnels et lots communs que vous transportez. Seuls les lots communs sont visibles du groupe.
				</small>
			</div>
			{ !personal && !present &&
				<p>Confirmez votre présence sur une prestation de la journée pour prendre un lot.</p> }
			<div className="hb-between">
				{ !personal &&
					<Tabs
						items={{
							carrier: "Par porteur",
							bag: "Par sacoche",
						}} current={mode} onSelect={group}
					/> }
				{ manage && !adding && <Button onClick={() => show(true)}>Ajouter un objet</Button> }
			</div>
			{ manage && adding &&
				<form
					className="hb-item"
					onSubmit={async (e) => {
						e.preventDefault();
						const f = new FormData(e.currentTarget);
						const gear = {
							id: 0,
							day: day.id,
							personal,
							name: String(f.get("name")).trim(),
							bag: String(f.get("bag")).trim(),
							quantity: Number(f.get("quantity")),
							grams: Number(f.get("grams")) || undefined,
						};
						if (await send({
							action: "gear",
							gear,
						})) { show(false); }
					}}
				>
					<div className="hb-grid">
						<Field name="Objet">
							<input name="name" required maxLength={100} />
						</Field>
						<Field name="Sacoche">
							<input name="bag" maxLength={60} />
						</Field>
						<Field name="Quantité">
							<input name="quantity" type="number" defaultValue="1" min="1" max="100" required />
						</Field>
						<Field name="Poids unitaire (g)">
							<input name="grams" type="number" min="1" max="200000" placeholder="Inconnu" />
						</Field>
					</div>
					<div className="hb-row">
						<Button type="submit" loading={busy}>
							{ personal ? "Ajouter à ma liste privée" : "Ajouter au matériel commun" }
						</Button>
						<Button type="button" tone="secondary" onClick={() => show(false)}>
							Annuler
						</Button>
					</div>
				</form> }
			{ !visible.length && <p>Cette liste est vide pour la journée.</p> }
			<div className="hb-grid">
				{ [...groups].map(([key, items]) =>
					<section className="hb-item" key={key}>
						<h3>{ byPerson ? items[0].carrierName ?? "À répartir" : key }</h3>
						<small>{ weight(items) }</small>
						{ items.map(i =>
							<div key={i.id} className="hb-list border-t border-surface-1 pt-3">
								<div className="hb-between">
									<strong>
										{ i.quantity } × { i.name }
									</strong>
									<span>{ weight([i]) }</span>
								</div>
								{ byPerson && i.bag && <small>{ i.bag }</small> }
								{ !personal &&
									<span className="hb-chip">{ i.carrier ? `Attribué · ${i.carrierName}` : "À répartir" }</span> }
								<div className="hb-row">
									{ active && !personal && !i.carrier &&
										<Button
											tone="secondary"
											disabled={busy || !present}
											onClick={async () => {
												if (
													await ask({
														title: "Prendre ce lot ?",
														action: "Je le prends",
														description: `${i.quantity} × ${i.name} · ${weight([i])}. Ma charge après ajout · ${weight([...carried, i])}.`,
													})
												) {
													await send({
														action: "take",
														id: i.id,
													});
												}
											}}
										>
											Je le prends
										</Button> }
									{ !personal && active && !!i.carrier && (editable || i.carrier === view.self) &&
										<Button
											disabled={busy}
											tone="secondary"
											onClick={() => send({
												action: "release",
												id: i.id,
											})}
										>
											Remettre à répartir
										</Button> }
									{ manage &&
										<button
											className="text-red"
											disabled={busy}
											onClick={async () => {
												if (
													await ask({
														title: "Retirer cet objet ?",
														description: i.name,
														action: "Retirer",
														danger: true,
													})
												) {
													await send({
														action: "removeGear",
														id: i.id,
													});
												}
											}}
										>
											Retirer
										</button> }
								</div>
							</div>) }
					</section>) }
			</div>
			{ manage && other.length > 0 &&
				<form
					className="hb-item"
					onSubmit={async (e) => {
						e.preventDefault();
						const source = Number(new FormData(e.currentTarget).get("source"));
						if (
							await ask({
								title: "Ajouter ces objets ?",
								action: "Recopier la liste",
								description:
									"Les objets s’ajoutent à ceux de la journée. Les porteurs du matériel commun seront à choisir.",
							})
						) {
							await send({
								action: "copyGear",
								day: source,
								target: day.id,
								personal,
							});
						}
					}}
				>
					<Field name="Réutiliser une liste">
						<select name="source">
							{ other.map(d =>
								<option key={d.id} value={d.id}>
									{ calendar(d.date) } · { d.title }
								</option>) }
						</select>
					</Field>
					<Button className="justify-self-start" tone="secondary" type="submit" disabled={busy}>
						Recopier la liste
					</Button>
				</form> }
		</div>
	);
}
