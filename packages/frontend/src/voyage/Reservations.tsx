import { useState } from "preact/hooks";
import {
	Hotel, Plus, Users,
} from "lucide-preact";
import { toast } from "react-toastify";
import { Button } from "../components/Button/Button";
import {
	Field, dateLabel,
} from "../club/shared";
import {
	practices, type Activity,
} from "../club/activities";
import { useEventDecision } from "../events/EventDecision";
import { ServiceRow } from "./Participation";
import {
	civil,
	zone,
	epoch,
	kinds,
	statuses,
	canOffer,
	facilities,
	type Kind,
	type Slot,
	type Service,
	type Context,
} from "./model";

const transit: Kind[] = [
	"train",
	"ferry",
	"walk",
	"luggage",
];
const offsets = Array.from({ length: 105 }, (_, i) => (i - 48) * 15);
function Editor({
	ctx, initial, close,
}: {
	ctx: Context;
	initial: Partial<Service>;
	close: () => void
}) {
	const {
		view, day, busy, send,
	} = ctx;
	const [kind, choose] = useState<Kind>(initial.kind ?? "ride");
	const [step, setStep] = useState(initial.step);
	const [activity, change] = useState<Activity>(initial.activity ?? view.activity);
	const [name, rename] = useState(initial.name ?? "");
	const [offset, startZone] = useState(initial.offset ?? day.offset);
	const [endOffset, endZone] = useState(initial.endOffset ?? day.endOffset);
	const [start, begin] = useState(civil(initial.start ?? day.start, offset));
	const [end, finish] = useState(civil(initial.end ?? Math.min((initial.start ?? day.start) + 3600000, view.to), endOffset));
	const travel = transit.includes(kind);
	const {
		ask, dialog,
	} = useEventDecision();
	return (
		<form
			className="hb-item"
			onSubmit={async (e) => {
				e.preventDefault();
				const f = new FormData(e.currentTarget);
				const get = (k: string) => String(f.get(k) ?? "").trim();
				const at = epoch(start, offset),
					until = epoch(end, endOffset);
				const deadline = get("deadline") ? epoch(get("deadline"), offset) : undefined;
				if (at < day.start || at > day.finish || until <= at || until > view.to || deadline && deadline > at) { return toast.warn("Vérifiez les heures locales, les fuseaux et la date limite. Le départ doit être dans la journée, la fin dans le séjour."); }
				const service: Service = {
					id: initial.id ?? 0,
					day: day.id,
					name: name.trim(),
					kind,
					activity,
					start: at,
					end: until,
					offset,
					endOffset,
					meters: Math.round(+get("distance") * 1000),
					destination: get("destination"),
					capacity: +get("capacity") || undefined,
					deadline,
					booking: get("booking") || undefined,
					step: kind === "ride" ? step : undefined,
					pause: +get("pause"),
				};
				if (
					initial.id &&
					(initial.start !== at || initial.end !== until) &&
					!await ask({
						title: "Déplacer cette prestation ?",
						description:
							"Vérifiez les horaires des repas, les correspondances et les réservations. Aucun billet n’est modifié.",
						action: "Confirmer les horaires",
					})
				) { return; }
				if (await send({
					action: "service",
					service,
				})) { close(); }
			}}
		>
			{ dialog }
			<h3>{ initial.id ? "Modifier la prestation" : travel ? "Ajouter une liaison" : "Ajouter une prestation" }</h3>
			<div className="hb-grid">
				<Field name="Type">
					<select value={kind} onChange={e => choose(e.currentTarget.value as Kind)}>
						{ Object.entries(kinds).map(([v, label]) =>
							<option key={v} value={v}>
								{ label }
							</option>) }
					</select>
				</Field>
				{ kind === "ride" &&
					<Field name="Étape du parcours">
						<select
							value={step ?? ""}
							onChange={(e) => {
								const choice = view.steps.find(s => s.id === +e.currentTarget.value);
								setStep(choice?.id);
								if (choice) {
									if (!name) { rename(choice.name); }
									change(choice.activity);
								}
							}}
						>
							<option value="">Sans étape associée</option>
							{ view.steps.map(s =>
								<option key={s.id} value={s.id}>
									{ s.name }
								</option>) }
						</select>
					</Field> }
				<Field name="Nom">
					<input required maxLength={100} value={name} onInput={e => rename(e.currentTarget.value)} />
				</Field>
				{ kind === "ride" &&
					<Field name="Pratique">
						<select
							value={activity}
							disabled={!!step}
							onChange={e => change(e.currentTarget.value as Activity)}
						>
							{ Object.entries(practices).map(([key, title]) =>
								<option key={key} value={key}>
									{ title }
								</option>) }
						</select>
					</Field> }
			</div>
			<div className="hb-grid">
				<Field name="Début local">
					<input type="datetime-local" value={start} onChange={e => begin(e.currentTarget.value)} required />
				</Field>
				<Field name="Fuseau au départ">
					<select value={offset} onChange={e => startZone(+e.currentTarget.value)}>
						{ offsets.map(n =>
							<option key={n} value={n}>
								{ zone(n) }
							</option>) }
					</select>
				</Field>
				<Field name="Fin locale">
					<input type="datetime-local" value={end} onChange={e => finish(e.currentTarget.value)} required />
				</Field>
				<Field name="Fuseau à l’arrivée">
					<select value={endOffset} onChange={e => endZone(+e.currentTarget.value)}>
						{ offsets.map(n =>
							<option key={n} value={n}>
								{ zone(n) }
							</option>) }
					</select>
				</Field>
			</div>
			<div className="hb-grid">
				{ (travel || kind === "ride") &&
					<Field name="Distance (km)">
						<input
							type="number"
							step=".001"
							min="0"
							name="distance"
							defaultValue={(initial.meters ?? 0) / 1000}
						/>
					</Field> }
				<Field name="Point de reprise">
					<input name="destination" required={travel} maxLength={160} defaultValue={initial.destination} />
				</Field>
				<Field name="Pause à prévoir (min)">
					<input name="pause" type="number" min="0" max="1440" defaultValue={initial.pause ?? 0} />
				</Field>
				<Field name="Places (vide si illimité)">
					<input name="capacity" type="number" min="1" defaultValue={initial.capacity ?? ""} />
				</Field>
				<Field name="Date limite au départ">
					<input
						name="deadline"
						type="datetime-local"
						max={start}
						defaultValue={initial.deadline ? civil(initial.deadline, offset) : ""}
					/>
				</Field>
				<Field name="Réservation collective">
					<input
						name="booking"
						placeholder="Sans référence privée"
						maxLength={100}
						defaultValue={initial.booking ?? ""}
					/>
				</Field>
			</div>
			<small>Les heures sont celles des lieux concernés. Seuls les parcours alimentent la distance roulée.</small>
			<div className="hb-row">
				<Button type="submit" loading={busy}>
					Enregistrer la prestation
				</Button>
				<Button tone="secondary" type="button" disabled={busy} onClick={close}>
					Annuler
				</Button>
			</div>
		</form>
	);
}
function Capacity({
	s, ctx, edit,
}: {
	s: Slot;
	ctx: Context;
	edit: () => void
}) {
	const {
		view, editable, busy, send,
	} = ctx;
	const {
		ask, dialog,
	} = useEventDecision();
	const first = s.members.find(m => m.state === "waiting");
	const until = Math.min(s.start, s.deadline ?? Infinity);
	return (
		<section className="hb-item">
			{ dialog }
			<ServiceRow s={s} />
			<strong className="text-teal">
				{ s.confirmed } confirmé{ s.confirmed > 1 ? "s" : "" }{ s.capacity != null && ` sur ${s.capacity}` } · { s.offered } option{ s.offered > 1 ? "s" : "" } ·{ " " }
				{ s.waiting } en attente
			</strong>
			{ s.capacity != null &&
				<progress max={s.capacity} value={s.confirmed + s.offered} aria-label="Places réservées ou proposées" /> }
			{ s.deadline && <small>Clôture le { dateLabel(s.deadline) }</small> }
			{ s.mine && <p>Ma place · { statuses[s.mine] }</p> }
			{ view.manager && s.members.length > 0 &&
				<details>
					<summary>Vérifier les réservations</summary>
					{ s.members.map(m =>
						<p key={m.id}>
							{ m.name } · { statuses[m.state] }
							{ m.expires && ` jusqu’au ${dateLabel(m.expires)}` }
						</p>) }
				</details> }
			{ editable && first && canOffer(s, Date.now()) &&
				<form
					className="hb-list"
					onSubmit={async (e) => {
						e.preventDefault();
						const expires = epoch(String(new FormData(e.currentTarget).get("until")), s.offset);
						if (expires <= Date.now() || expires > until) { return toast.warn("Choisissez une échéance à venir avant la clôture."); }
						if (
							await ask({
								title: "Proposer la place ?",
								description: `${s.name} · ${first.name} a jusqu’au ${dateLabel(expires)} pour accepter.`,
								action: "Proposer la place",
							})
						) {
							await send({
								action: "offer",
								id: s.id,
								expires,
							});
						}
					}}
				>
					<Field name={`Prochaine place · ${first.name} · réponse avant (${zone(s.offset)})`}>
						<input
							name="until"
							required
							type="datetime-local"
							max={civil(until, s.offset)}
							defaultValue={civil(Math.min(Date.now() + 86400000, until - 60000), s.offset)}
						/>
					</Field>
					<Button type="submit" loading={busy}>
						Proposer la place
					</Button>
				</form> }
			{ editable &&
				<div className="hb-row">
					<Button tone="secondary" disabled={busy} onClick={edit}>
						Modifier
					</Button>
					{ s.confirmed + s.waiting + s.offered > 0 ?
						<small>Retrait possible après libération des places et demandes.</small> :
						<button
							disabled={busy}
							className="text-red font-semibold"
							onClick={async () => {
								if (
									await ask({
										title: "Retirer cette prestation ?",
										action: "Retirer",
										description: `${s.name} et les demandes associées seront retirées.`,
										danger: true,
									})
								) {
									await send({
										action: "removeService",
										id: s.id,
									});
								}
							}}
						>
							Retirer
						</button> }
				</div> }
		</section>
	);
}
function Lodgings({ ctx }: { ctx: Context }) {
	const {
		view, day, editable, busy, send,
	} = ctx;
	const lodges = view.lodgings.filter(l => l.day === day.id);
	const [edit, set] = useState<number>();
	const row = lodges.find(l => l.id === edit);
	const {
		ask, dialog,
	} = useEventDecision();
	if (!lodges.length && !editable) { return null; }
	const keys = Object.keys(facilities) as (keyof typeof facilities)[];
	return (
		<div className="hb-stack">
			{ dialog }
			<div className="hb-between">
				<h3 className="hb-row">
					<Hotel size={19} />
					Comparer les hébergements
				</h3>
				{ editable &&
					<Button tone="secondary" onClick={() => set(0)}>
						Ajouter un hébergement
					</Button> }
			</div>
			{ editable && edit != null &&
				<form
					key={edit}
					className="hb-item"
					onSubmit={async (e) => {
						e.preventDefault();
						const f = new FormData(e.currentTarget);
						const lodging = {
							id: edit,
							day: day.id,
							name: String(f.get("name")).trim(),
							...Object.fromEntries(keys.map(k => [k, f.get(k) ? f.get(k) === "yes" : null])),
						};
						if (await send({
							action: "lodging",
							lodging,
						})) { set(undefined); }
					}}
				>
					<Field name="Hébergement">
						<input name="name" required maxLength={100} defaultValue={row?.name} />
					</Field>
					<div className="hb-grid">
						{ keys.map(k =>
							<Field key={k} name={facilities[k]}>
								<select name={k} defaultValue={row?.[k] == null ? "" : row[k] ? "yes" : "no"}>
									<option value="">À confirmer</option>
									<option value="yes">Oui</option>
									<option value="no">Non</option>
								</select>
							</Field>) }
					</div>
					<div className="hb-row">
						<Button type="submit" loading={busy}>
							Enregistrer
						</Button>
						<Button tone="secondary" type="button" onClick={() => set(undefined)}>
							Annuler
						</Button>
					</div>
				</form> }
			<div className="hb-grid">
				{ lodges.map(l =>
					<div key={l.id} className="hb-item">
						<strong>{ l.name }</strong>
						{ keys.map(k =>
							<div key={k} className="hb-between">
								<span>{ facilities[k] }</span>
								<b className={l[k] == null ? "text-yellow" : l[k] ? "text-teal" : ""}>
									{ l[k] == null ? "À confirmer" : l[k] ? "Oui" : "Non" }
								</b>
							</div>) }
						{ editable &&
							<div className="hb-row">
								<Button tone="secondary" onClick={() => set(l.id)}>
									Modifier
								</Button>
								<button
									className="text-red"
									onClick={async () => {
										if (
											await ask({
												title: "Retirer cet hébergement ?",
												action: "Retirer",
												description: l.name,
												danger: true,
											})
										) {
											await send({
												action: "removeLodging",
												id: l.id,
											});
										}
									}}
								>
									Retirer
								</button>
							</div> }
					</div>) }
			</div>
		</div>
	);
}
export function Reservations({ ctx }: { ctx: Context }) {
	const {
		slots, editable, day,
	} = ctx;
	const [form, edit] = useState<Partial<Service>>();
	const origin = day.bookings.filter(b => !slots.some(s => s.name === b.name));
	return (
		<div className="hb-stack">
			<div className="hb-between">
				<h2 className="hb-row">
					<Users size={20} />
					Réservations et liaisons
				</h2>
				{ editable && !form &&
					<div className="hb-row">
						<Button tone="secondary" onClick={() => edit({ kind: "train" })}>
							Ajouter une liaison
						</Button>
						<Button onClick={() => edit({})}>
							<Plus size={16} />
							Ajouter une prestation
						</Button>
					</div> }
			</div>
			{ editable && origin.length > 0 && !form &&
				<div className="hb-row">
					<small>Ouvrir les inscriptions à partir du programme</small>
					{ origin.map((b, i) =>
						<button
							className="hb-chip"
							key={i}
							onClick={() =>
								edit({
									name: b.name,
									kind: b.kind === "food" ? "meal" : b.kind === "stay" ? "stay" : "activity",
									start: b.at ?? day.start,
								})}
						>
							{ b.name }
						</button>) }
				</div> }
			{ editable && form && <Editor ctx={ctx} initial={form} close={() => edit(undefined)} /> }
			{ !slots.length &&
				<p>Les places seront accessibles dans Ma participation dès qu’une prestation sera proposée.</p> }
			<div className="hb-grid">
				{ slots.map(s =>
					<Capacity
						key={s.id}
						s={s}
						ctx={ctx}
						edit={() => {
							edit(s);
							document.getElementById("voyage-panel")?.scrollIntoView();
						}}
					/>) }
			</div>
			<Lodgings ctx={ctx} />
		</div>
	);
}
