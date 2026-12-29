import { useState } from "preact/hooks";
import {
	CalendarRange, Clock3, MapPin, BedDouble, Route, Utensils,
} from "lucide-preact";
import { useEventDecision } from "../events/EventDecision";
import { Button } from "../components/Button/Button";
import {
	Field, dateLabel,
} from "../club/shared";
import { distance } from "../journey/metrics";
import { practices } from "../club/activities";
import {
	ordered,
	within,
	civil,
	calendar,
	clock,
	statuses,
	kinds,
	type Slot,
	type Context,
	type Choice,
} from "./model";

export function ServiceRow({ s }: { s: Slot }) {
	return (
		<div className="hb-list">
			<div className="hb-between">
				<strong>{ s.name }</strong>
				<span className="hb-chip">
					{ kinds[s.kind] }
					{ s.kind === "ride" && ` · ${practices[s.activity]}` }
				</span>
			</div>
			<span className="hb-row">
				<Clock3 size={15} />
				{ clock(s.start, s.offset, s.offset !== s.endOffset) } →{ " " }
				{ clock(
					s.end,
					s.endOffset,
					s.offset !== s.endOffset ||
						civil(s.start, s.offset).slice(0, 10) !== civil(s.end, s.endOffset).slice(0, 10),
				) }
				{ s.meters > 0 && ` · ${distance(s.meters)}` }
			</span>
			{ s.destination &&
				<span className="hb-row">
					<MapPin size={16} />
					Reprise · { s.destination }
				</span> }
			{ s.booking && <small>Réservation · { s.booking }</small> }
		</div>
	);
}
function count(list: Slot[]) {
	return (
		<div className="hb-row">
			{ ([
				"ride",
				"meal",
				"stay",
			] as const).map((kind, i) => {
				const Icon = [
					Route,
					Utensils,
					BedDouble,
				][i];
				const total = list.filter(s => s.kind === kind).length;
				return (
					<span key={kind} className="hb-chip">
						<Icon />
						{ total } { kind === "ride" ? "parcours" : kind === "meal" ? "repas" : total > 1 ? "nuits" : "nuit" }
					</span>
				);
			}) }
		</div>
	);
}
const label = (s: Slot) =>
	`${calendar(civil(s.start, s.offset).slice(0, 10))} · ${clock(s.start, s.offset)} · ${s.name}`;
export function Participation({
	ctx, editing,
}: {
	ctx: Context;
	editing: boolean
}) {
	const {
		view, send, busy, slots,
	} = ctx;
	const all = ordered(view.services);
	const ids = all.map(s => s.id);
	const active = !["Finished", "Cancelled"].includes(view.phase);
	const initial = view.participation ?? {
		from: ids[0],
		to: ids[ids.length - 1],
		services: [],
	};
	const [draft, set] = useState<Choice | undefined>(() => editing && active ? initial : undefined);
	const {
		ask, dialog,
	} = useEventDecision();
	if (!all.length) { return <p>Aucune prestation à choisir. L’organisateur peut en créer dans Réservations.</p>; }
	const first = all.find(s => s.id === view.participation?.from),
		last = all.find(s => s.id === view.participation?.to);
	const mine = slots.filter(s => s.mine);
	if (!draft || !active) {
		return (
			<div className="hb-stack">
				{ dialog }
				<div className="hb-between">
					<h2 className="hb-row">
						<CalendarRange size={19} />
						Ma participation
					</h2>
					{ active &&
						<Button
							disabled={busy}
							onClick={() => set(initial)}
						>
							{ first ? "Modifier ma participation" : "Choisir mes étapes" }
						</Button> }
				</div>
				{ first && last &&
					<div className="hb-item" data-active>
						<strong>
							Du { label(first) } au { label(last) }
						</strong>
						{ count(all.filter(s => s.mine === "confirmed")) }
					</div> }
				{ !mine.length && <p>Vous n’avez aucune prestation pour cette journée.</p> }
				{ mine.map(s =>
					<div key={s.id} className="hb-item">
						<ServiceRow s={s} />
						<div className="hb-between">
							<strong className={s.mine === "confirmed" ? "text-teal" : "text-yellow"}>
								{ statuses[s.mine!] }
							</strong>
							{ s.expires && <span>Jusqu’au { dateLabel(s.expires) }</span> }
						</div>
						{ s.mine === "offered" && active &&
							<>
								<small>Un refus libère uniquement cette place. Vos autres prestations restent inchangées.</small>
								<div className="hb-row">
									<Button
										disabled={busy} onClick={() => send({
											action: "accept",
											id: s.id,
										})}
									>
										Accepter la place
									</Button>
									<Button
										disabled={busy} tone="secondary" onClick={() => send({
											action: "decline",
											id: s.id,
										})}
									>
										Refuser cette place
									</Button>
								</div>
							</> }
					</div>) }
				{ active && first &&
					<button
						className="text-red justify-self-start font-semibold"
						disabled={busy}
						onClick={async () => {
							if (
								await ask({
									title: "Libérer toutes mes places ?",
									description:
										"Les repas, les nuits et les autres prestations du séjour seront libérés. Le matériel commun que vous portez sera à réattribuer. Votre inscription à la sortie est conservée.",
									action: "Libérer mes places",
									danger: true,
								})
							) { await send({ action: "leave" }); }
						}}
					>
						Libérer toutes mes places
					</button> }
			</div>
		);
	}
	const upper = all.find(s => s.id === draft.to)?.end ?? 0;
	const allowed = within(ids, draft).filter(id => all[ids.indexOf(id)].end <= upper);
	const outside = draft.services.filter(id => !allowed.includes(id));
	const selected = all.filter(s => draft.services.includes(s.id));
	const released = all.filter(s => s.mine && !draft.services.includes(s.id));
	return (
		<div className="hb-stack">
			{ dialog }
			<h2>Choisir mes étapes</h2>
			<div className="hb-grid">
				{ (["from", "to"] as const).map(k =>
					<Field key={k} name={k === "from" ? "Je rejoins le groupe à" : "Je quitte le groupe après"}>
						<select
							value={draft[k]} onChange={e => set({
								...draft,
								[k]: +e.currentTarget.value,
							})}
						>
							{ all.map(s =>
								<option key={s.id} value={s.id}>
									{ label(s) }
								</option>) }
						</select>
					</Field>) }
			</div>
			{ !allowed.length ?
				<p role="alert" className="text-red">
					Placez votre départ après l’arrivée.
				</p> :
				outside.length > 0 &&
					<div role="alert" className="hb-item">
						<p>
							Hors de votre séjour ·{ " " }
							{ selected
								.filter(s => outside.includes(s.id))
								.map(s => s.name)
								.join(", ") }
							. Modifiez l’arrivée ou le départ, ou retirez ces prestations.
						</p>
						<Button
							tone="secondary"
							className="justify-self-start"
							onClick={() => set({
								...draft,
								services: draft.services.filter(id => !outside.includes(id)),
							})}
						>
							Retirer les choix hors séjour
						</Button>
					</div> }
			<small>
				Les bornes indiquent votre présence. Cochez chaque prestation souhaitée, y compris celles d’arrivée et de
				départ. Une place complète vous inscrit sur sa liste d’attente.
			</small>
			<div className="hb-grid">
				{ view.days.filter(d => all.some(s => s.day===d.id)).map(d =>
					<section className="hb-item" key={d.id}>
						<h3>{ calendar(d.date) }</h3>
						{ all
							.filter(s => s.day === d.id)
							.map((s) => {
								const checked = draft.services.includes(s.id);
								const blocked =
									!checked && (!allowed.includes(s.id) || !s.mine && Date.now() >= (s.deadline ?? s.start));
								return (
									<label
										key={s.id}
										className={`border-t border-surface-1 py-2 ${blocked ? "text-subtext-0" : ""}`}
									>
										<input
											type="checkbox"
											checked={checked}
											disabled={blocked}
											onChange={() =>
												set({
													...draft,
													services: checked ?
														draft.services.filter(i => i !== s.id) :
														[...draft.services, s.id],
												})}
										/>
										{ clock(s.start, s.offset) } · { s.name }
										<small className="block ms-6">
											{ kinds[s.kind] } ·{ " " }
											{ s.mine ?
												statuses[s.mine] :
												s.waiting || s.capacity != null && s.confirmed + s.offered >= s.capacity ?
													"Attente" :
													blocked ?
														"Indisponible" :
														"Places ouvertes" }
										</small>
									</label>
								);
							}) }
					</section>) }
			</div>
			{ allowed.length > 0 &&
				<div className="hb-item" data-active>
					<strong>
						Du { label(all[ids.indexOf(draft.from)]) } au { label(all[ids.indexOf(draft.to)]) }
					</strong>
					{ count(selected) }
					<small>
						{ selected.length } { selected.length > 1 ? "prestations demandées" : "prestation demandée" }. Vérifiez ensuite les confirmations et les attentes.
					</small>
				</div> }
			<div className="hb-row">
				<Button
					loading={busy}
					disabled={!allowed.length || !!outside.length || !draft.services.length}
					onClick={async () => {
						if (
							released.length &&
							!await ask({
								title: "Confirmer les retraits ?",
								description: `Vous libérez ces places · ${released.map(s => s.name).join(", ")}. Vérifiez le matériel commun des journées quittées.`,
								action: "Confirmer les choix",
							})
						) { return; }
						if (await send({
							action: "join",
							participation: draft,
						})) { set(undefined); }
					}}
				>
					Confirmer mes choix
				</Button>
				<Button tone="secondary" onClick={() => set(undefined)}>
					Annuler
				</Button>
			</div>
		</div>
	);
}
