import { Link } from "react-router-dom";
import { useState } from "preact/hooks";
import {
	Hotel, CalendarDays, Plus,
} from "lucide-preact";
import { toast } from "react-toastify";
import type { TEventDetail } from "../types/TEventDetail";
import { EEventStatus } from "../types/EEventStatus";
import { useApi } from "../utils/useApi";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import {
	cents, euros, instant, localMinute,
} from "../events/eventValues";
import { useEventDecision } from "../events/EventDecision";
import {
	Field, Feedback, useAction,
} from "./shared";

type Booking = {
	kind: string;
	name: string;
	note?: string;
	at?: number;
	confirmed?: boolean;
};
type Room = {
	name: string;
	guests: string[];
};
type Day = {
	id?: number;
	date: Date | string;
	title: string;
	start: number;
	finish: number;
	offset: number;
	endOffset: number;
	budget?: number;
	steps?: number[];
	bookings?: Booking[];
	rooms?: Room[];
};
type TripPlan = {
	revision: number;
	manager: boolean;
	members: Record<string, string>;
	days: Day[];
};
const kinds: Record<string, string> = {
	stay: "Hébergement",
	food: "Repas",
	other: "Activité",
};
const dateKey = (date: Day["date"]) => typeof date === "string" ? date : date.toISOString().slice(0, 10);
const clock = (time: number) =>
	new Date(time).toLocaleTimeString("fr-FR", {
		hour: "2-digit",
		minute: "2-digit",
	});
export function Trip({
	detail, onChange,
}: {
	detail: TEventDetail,
	onChange?: () => void
}) {
	const {
		event, journey_steps: steps,
	} = detail;
	const url = `/events/${event.id}/trip`;
	const [tick, refresh] = useState(0);
	const {
		data, status,
	} = useApi<TripPlan>(url, [tick, detail.event.update_date_time]);
	const [edit, set] = useState<{
		day?: Day;
		revision: number;
	}>();
	const {
		busy, run,
	} = useAction();
	const {
		dialog, ask,
	} = useEventDecision();
	const retry = () => {
		set(undefined);
		refresh(n => n + 1);
	};
	if (!data) {
		return (
			<Card>
				<Feedback status={status} retry={retry} />
			</Card>
		);
	}
	const pendingSteps = steps.filter(s => !data.days.some(d => d.steps?.includes(s.id))).length;
	const editable = data.manager && ![EEventStatus.Cancelled, EEventStatus.Finished].includes(event.status);
	const change = (date: string, revision: number, update: { day: Day } | { confirmRemoval: true }) => {
		run<TripPlan>(
			url,
			{
				revision,
				date,
				...update,
			},
			() => {
				toast.success("Voyage mis à jour");
				onChange?.();
				retry();
			},
		);
	};
	return (
		<Card className="hb-stack">
			{ dialog }
			<div className="hb-between">
				<div className="hb-row">
					<CalendarDays className="text-teal" />
					<h2>
						Voyage · { data.days.length } journée{ data.days.length !== 1 ? "s" : "" }
					</h2>
				</div>
				<div className="hb-row">
					{ !onChange &&
						<Link className="ui-trigger px-3 py-2 text-teal font-semibold" to={`/voyage/${event.id}?origine=bureau`}>
							{ event.status === EEventStatus.Finished ? "Bilan et modèle de voyage" : "Ouvrir mon voyage" }
						</Link> }
					<Button tone="secondary" disabled={busy} onClick={retry}>
						Actualiser
					</Button>
					{ editable && !edit &&
						<Button onClick={() => set({ revision: data.revision })}>
							<Plus size={16} />
							Ajouter une journée
						</Button> }
				</div>
			</div>
			{ edit && editable ?
				<DayForm
					plan={data}
					detail={detail}
					current={edit.day}
					busy={busy}
					close={() => set(undefined)}
					save={async (d) => {
						const previous = edit.day;
						if (previous && previous.start !== d.start && !await ask({
							title: "Déplacer cette journée ?",
							description: `${dateKey(previous.date)} → ${dateKey(d.date)}. Les prestations et les dates limites se décaleront avec le départ. Vérifiez les repas et les réservations auprès des prestataires. Aucun billet ne sera modifié. ${previous.bookings?.map(b => b.name).join(", ")??""}`,
							action: "Confirmer le déplacement",
						})) { return; }
						change(dateKey(previous?.date ?? d.date), edit.revision, { day: d });
					}}
				/> :
				<>
					<small>
						Horaires locaux · { pendingSteps } étape{ pendingSteps > 1 ? "s" : "" } à répartir · Budget journalier cumulé{ " " }
						{ euros(data.days.reduce((n, d) => n + (d.budget ?? 0), 0)) }
					</small>
					<div className="hb-grid">
						{ data.days.map(d =>
							<section className="hb-item" key={dateKey(d.date)}>
								<span className="hb-chip">
									{ new Date(`${dateKey(d.date)}T12:00`).toLocaleDateString("fr-FR", { dateStyle: "full" }) }
								</span>
								<h3>{ d.title }</h3>
								<span>
									{ clock(d.start) } → { clock(d.finish) }
									{ d.budget != null && ` · ${euros(d.budget)}` }
								</span>
								{ steps
									.filter(s => d.steps?.includes(s.id))
									.map(s =>
										<p key={s.id}>
											{ s.position }. { s.name ?? s.journey.name }
										</p>) }
								{ d.bookings?.map((b, i) =>
									<div key={i} className="border-t border-surface-2/40 pt-2">
										<small>
											{ b.at ? `${clock(b.at)} · ` : "" }
											{ kinds[b.kind] } · { b.confirmed ? "Confirmé" : "À confirmer" }
										</small>
										<p className="font-semibold">{ b.name }</p>
										<p>{ b.note }</p>
									</div>) }
								{ d.rooms?.map(r =>
									<p key={r.name}>
										<Hotel size={15} className="inline" /> <strong>{ r.name }</strong> ·{ " " }
										{ r.guests.map(g => data.members[g]).join(", ") }
									</p>) }
								{ editable &&
									<div className="hb-row">
										<Button
											tone="secondary"
											onClick={() =>
												set({
													day: d,
													revision: data.revision,
												})}
										>
											Modifier
										</Button>
										<button
											className="text-red"
											disabled={busy}
											onClick={async () => {
												if (
													await ask({
														title: "Retirer cette journée ?",
														description: `${d.title} · Les prestations, réservations, chambres, bagages et documents privés et partagés de cette journée seront définitivement supprimés. Les liens envoyés aux proches seront révoqués. Les itinéraires et dépenses resteront intacts.`,
														action: "Retirer",
														danger: true,
													})
												) {
													change(dateKey(d.date), data.revision, { confirmRemoval: true });
												}
											}}
										>
											Retirer
										</button>
									</div> }
							</section>) }
					</div>
					{ !data.days.length && <p>Le programme du séjour reste à préparer.</p> }
				</> }
		</Card>
	);
}
function DayForm({
	plan,
	detail,
	current: d,
	busy,
	close,
	save,
}: {
	plan: TripPlan;
	detail: TEventDetail;
	current?: Day;
	busy: boolean;
	close: () => void;
	save: (d: Day) => void;
}) {
	const {
		event, journey_steps: steps,
	} = detail;
	const [bookings, book] = useState(d?.bookings ?? []);
	const [rooms, room] = useState(d?.rooms ?? []);
	const other = plan.days.filter(row => !d || dateKey(row.date) !== dateKey(d.date));
	const sleep = bookings.some(b => b.kind === "stay");
	const first = localMinute(event.start_date_time),
		last = localMinute(event.end_date_time);
	function patch(i: number, values: Partial<Booking>) {
		book(bookings.map((b, j) =>
			j === i ?
				{
					...b,
					...values,
				} :
				b));
	}
	function assign(i: number, values: Partial<Room>) {
		room(rooms.map((r, j) =>
			i === j ?
				{
					...r,
					...values,
				} :
				r));
	}
	return (
		<form
			className="hb-stack hb-enter"
			onSubmit={(e) => {
				e.preventDefault();
				const f = new FormData(e.currentTarget);
				const text = (k: string) => String(f.get(k) ?? "").trim();
				const start = instant(text("start"), d ? new Date(d.start) : undefined),
					finish = instant(text("finish"), d ? new Date(d.finish) : undefined);
				const date = text("start").slice(0, 10),
					budget = cents(text("budget"));
				if (
					!start ||
					!finish ||
					start >= finish ||
					text("finish").slice(0, 10) !== date ||
					other.some(x => dateKey(x.date) === date || +start < x.finish && +finish > x.start)
				) {
					return toast.error("Choisissez une journée libre et deux horaires sur cette même date.");
				}
				if (
					!text("title") ||
					text("budget") && budget == null ||
					bookings.some(b => !b.name.trim() || b.at != null && (b.at < +start || b.at > +finish))
				) {
					return toast.error("Vérifiez le titre, le budget et les horaires des réservations.");
				}
				if (
					rooms.length &&
					(!sleep ||
						rooms.some(r => !r.name.trim() || !r.guests.length) ||
						new Set(rooms.map(r => r.name.trim().toLowerCase())).size !== rooms.length)
				) {
					return toast.error("Chaque chambre nécessite un hébergement, un nom distinct et des occupants.");
				}
				save({
					id: d?.id,
					date,
					title: text("title"),
					start: +start,
					finish: +finish,
					offset: -start.getTimezoneOffset(),
					endOffset: -finish.getTimezoneOffset(),
					budget,
					steps: f.getAll("step").map(Number),
					bookings,
					rooms,
				});
			}}
		>
			<div className="hb-grid">
				<Field name="Nom de la journée">
					<input name="title" required maxLength={100} defaultValue={d?.title} />
				</Field>
				<Field name="Départ">
					<input
						name="start"
						type="datetime-local"
						min={first}
						max={last}
						required
						defaultValue={d ? localMinute(new Date(d.start)) : first}
					/>
				</Field>
				<Field name="Fin">
					<input
						name="finish"
						type="datetime-local"
						min={first}
						max={last}
						required
						defaultValue={d ? localMinute(new Date(d.finish)) : undefined}
					/>
				</Field>
				<Field name="Budget (€)">
					<input
						name="budget"
						inputMode="decimal"
						defaultValue={d?.budget != null ? String(d.budget / 100) : ""}
					/>
				</Field>
			</div>
			<h3>Étapes disponibles</h3>
			<div className="hb-grid">
				{ steps
					.filter(s => !other.some(x => x.steps?.includes(s.id)))
					.map(s =>
						<label key={s.id}>
							<input type="checkbox" name="step" value={s.id} defaultChecked={d?.steps?.includes(s.id)} />
							{ s.position }. { s.name || s.journey.name }
						</label>) }
			</div>
			<h3>Réservations</h3>
			{ bookings.map((b, i) =>
				<div className="hb-item" key={i}>
					<div className="hb-grid">
						<Field name="Type">
							<select value={b.kind} onChange={e => patch(i, { kind: e.currentTarget.value })}>
								{ Object.entries(kinds).map(([v, name]) =>
									<option key={v} value={v} disabled={v === "stay" && sleep && b.kind !== "stay"}>
										{ name }
									</option>) }
							</select>
						</Field>
						<Field name="Lieu">
							<input
								required
								value={b.name}
								maxLength={100}
								onInput={e => patch(i, { name: e.currentTarget.value })}
							/>
						</Field>
						<Field name="Horaire">
							<input
								type="datetime-local"
								min={first}
								max={last}
								value={b.at ? localMinute(new Date(b.at)) : ""}
								onChange={e => patch(i, { at: instant(e.currentTarget.value)?.getTime() })}
							/>
						</Field>
						<Field name="Note">
							<input
								value={b.note ?? ""}
								maxLength={500}
								onInput={e => patch(i, { note: e.currentTarget.value })}
							/>
						</Field>
					</div>
					<div className="hb-between">
						<label>
							<input
								type="checkbox"
								checked={!!b.confirmed}
								onChange={() => patch(i, { confirmed: !b.confirmed })}
							/>
							Confirmé
						</label>
						<button type="button" className="text-red" onClick={() => book(bookings.filter((_, j) => i !== j))}>
							Retirer la réservation
						</button>
					</div>
				</div>) }
			<div className="hb-row">
				<Button
					type="button"
					tone="secondary"
					disabled={bookings.length >= 32}
					onClick={() =>
						book([
							...bookings,
							{
								name: "",
								kind: "food",
							},
						])}
				>
					Ajouter une réservation
				</Button>
				{ sleep &&
					<Button
						type="button"
						tone="secondary"
						onClick={() =>
							room([
								...rooms,
								{
									name: "",
									guests: [],
								},
							])}
					>
						Ajouter une chambre
					</Button> }
			</div>
			{ rooms.map((r, i) =>
				<div className="hb-item" key={i}>
					<Field name="Chambre">
						<input
							required
							maxLength={60}
							value={r.name}
							onInput={e => assign(i, { name: e.currentTarget.value })}
						/>
					</Field>
					<div className="hb-grid">
						{ Object.entries(plan.members).map(([id, name]) =>
							<label key={id}>
								<input
									type="checkbox"
									disabled={rooms.some((other, j) => j !== i && other.guests.includes(id))}
									checked={r.guests.includes(id)}
									onChange={() =>
										assign(i, { guests: r.guests.includes(id) ? r.guests.filter(g => g !== id) : [...r.guests, id]})}
								/>
								{ name }
							</label>) }
					</div>
					<button
						type="button"
						className="text-red justify-self-start"
						onClick={() => room(rooms.filter((_, j) => j !== i))}
					>
						Retirer la chambre
					</button>
				</div>) }
			<div className="hb-row">
				<Button type="submit" loading={busy}>
					Enregistrer la journée
				</Button>
				<Button type="button" tone="secondary" disabled={busy} onClick={close}>
					Annuler
				</Button>
			</div>
		</form>
	);
}
