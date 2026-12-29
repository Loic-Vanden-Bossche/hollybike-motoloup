import {
	ArrowLeft,
	ChevronRight,
	RefreshCw,
	CalendarDays,
	Luggage,
	MapPin,
	Wallet,
	Clock3,
	Share2,
	Route,
	Users,
} from "lucide-preact";
import {
	Link, Navigate, useParams, useSearchParams,
} from "react-router-dom";
import { toast } from "react-toastify";
import { useUser } from "../user/useUser";
import { useApi } from "../utils/useApi";
import { useReload } from "../utils/useReload";
import { usePanel } from "../portal/usePanel";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import { Trip } from "../club/Trip";
import {
	Feedback, Field,
} from "../club/shared";
import { EventExpense } from "../events/EventExpense";
import type { TEventDetail } from "../types/TEventDetail";
import { distance } from "../journey/metrics";
import { Comparison } from "../workshop/Comparison";
import {
	calendar, clock, ordered, kinds, statuses, duration, type Kind, type View, type Context,
} from "./model";
import { Gear } from "./Gear";
import { Autonomy } from "./Autonomy";
import { Family } from "./Family";
import {
	Timetable, Reuse,
} from "./Simulate";
import { Planner } from "./Planner";
import { Reservations } from "./Reservations";
import {
	ServiceRow, Participation,
} from "./Participation";
import "./voyage.css";

const sections = {
	jour: ["Ma journée", CalendarDays],
	choix: ["Ma participation", Users],
	reservations: ["Réservations", MapPin],
	etapes: ["Préparer les journées", Route],
	bagages: ["Matériel commun", Luggage],
	autonomie: ["Autonomie", MapPin],
	horaires: ["Horaires", Clock3],
	proche: ["Prévenir un proche", Share2],
	comptes: ["Mes remboursements", Wallet],
	modele: ["Réutiliser", CalendarDays],
} as const;
type Page = keyof typeof sections;
export default function Voyage() {
	const { id } = useParams();
	const { user } = useUser();
	if (id === "solo") {
		return (
			<div className="hb-stack">
				<Link className="hb-row" to="/balades">
					<ArrowLeft size={17} />
					Mes balades
				</Link>
				<Card className="hb-stack">
					<Planner key={user?.id} steps={[]} />
				</Card>
			</div>
		);
	}
	return id && /^\d+$/.test(id) ?
		<TripScreen key={`${user?.id}-${id}`} id={+id} /> :
		<Navigate to="/balades" replace />;
}
function TripScreen({ id }: { id: number }) {
	const {
		reload, doReload,
	} = useReload();
	const detail = useApi<TEventDetail>(`/events/${id}/details`, [reload]);
	const [params, navigate] = useSearchParams();
	const joined = !!detail.data?.callerParticipation;
	const panel = usePanel<View>(`/events/${id}/voyage`, joined);
	function refresh() {
		doReload();
		void panel.refresh();
	}
	const view = panel.data;
	const bureau = params.get("origine") === "bureau";
	const link =
		<Link className="hb-row font-semibold" to={`/${bureau ? "events" : "balades"}/${id}`}>
			<ArrowLeft size={17} />
			{ detail.data?.event.name ?? "Retour à la sortie" }
		</Link>;
	if (!detail.data) {
		return (
			<div className="hb-stack">
				{ link }
				<Feedback status={detail.status} retry={refresh} />
			</div>
		);
	}
	const { journey_steps: steps } = detail.data;
	if (!joined) {
		return (
			<div className="hb-stack">
				{ link }
				<Card className="hb-stack">
					<h2>Aperçu de l’itinéraire</h2>
					<p>
						Les inscriptions et réservations sont réservées aux participants. Cette simulation reste personnelle.
					</p>
					{ steps.length ? <Planner steps={steps} /> : <p>Aucun parcours disponible.</p> }
				</Card>
			</div>
		);
	}
	if (!view) {
		return (
			<div className="hb-stack">
				{ link }
				<Feedback status={panel.status} retry={refresh} />
			</div>
		);
	}
	const day =
		view.days.find(d => d.id === Number(params.get("jour"))) ??
		view.days.find(d => d.finish > Date.now()) ??
		view.days[0];
	const active = !["Finished", "Cancelled"].includes(view.phase);
	const pages = (Object.keys(sections) as Page[]).filter(k =>
		k === "modele" ? view.manager && view.phase === "Finished" : true);
	const page = pages.find(k => k === params.get("vue")) ?? "jour";
	const editable = view.manager && active;
	function select(next: Page, dayId = day.id) {
		const url = new URLSearchParams(params);
		url.set("jour", String(dayId));
		url.set("vue", next);
		navigate(url, { replace: true });
	}
	const ctx: Context = {
		view,
		day,
		editable,
		slots: ordered(view.services.filter(s => s.day === day?.id)),
		busy: panel.busy,
		refresh,
		send: async (action) => {
			const result = await panel.send({
				...action,
				revision: view.revision,
			}, (status) => {
				if (status === 409) {
					toast.warn("Le voyage a changé. Vérifiez le programme avant de réessayer.");
					return true;
				}
				return false;
			});
			if (result) {
				toast.success("Voyage mis à jour.");
			}
			return result;
		},
	};
	return (
		<div className="hb-stack hb-enter w-full min-w-0">
			<div className="hb-between">
				{ link }
				<Button tone="secondary" disabled={panel.busy} onClick={refresh}>
					<RefreshCw size={16} />
					Actualiser
				</Button>
			</div>
			{ !day ?
				<Trip detail={detail.data} onChange={refresh} /> :
				<>
					<div className="hb-between">
						<div>
							<small>
								{ view.manager ? "Organisateur" : "Participant" } · { view.days.length } journée{ view.days.length > 1 ? "s" : "" }
							</small>
							<h1 className="text-xl sm:text-2xl font-bold">{ day.title }</h1>
							<p>
								{ clock(day.start, day.offset) } → { clock(day.finish, day.endOffset) } · { day.members } { day.members > 1 ? "personnes attendues" : "personne attendue" }
							</p>
						</div>
						<Field name="Journée sélectionnée">
							<select value={day.id} disabled={panel.busy} onChange={e => select(page, +e.currentTarget.value)}>
								{ view.days.map(d =>
									<option key={d.id} value={d.id}>
										{ calendar(d.date) } · { d.title }
									</option>) }
							</select>
						</Field>
					</div>
					<div className="voyage-grid">
						<nav aria-label="Voyage" className="voyage-menu">
							{ pages.map((k) => {
								const [label, Icon] = sections[k];
								return (
									<button
										key={k}
										type="button"
										aria-current={page === k ? "page" : undefined}
										disabled={panel.busy}
										onClick={() => select(k)}
									>
										<Icon size={16} />
										{ label }
									</button>
								);
							}) }
						</nav>
						<div id="voyage-panel" className="min-w-0 hb-list">
							{ page === "comptes" ?
								<EventExpense
									key={view.revision}
									expenses={detail.data.expenses ?? undefined}
									eventId={id}
									day={day.id}
									reload={reload}
									doReload={doReload}
								/> :
								<Card className="hb-stack" key={`${day.id}-${page}-${view.revision}`}>
									{ page === "jour" && <DayView ctx={ctx} select={select} /> }
									{ page === "choix" && <Participation ctx={ctx} /> }
									{ page === "reservations" && <Reservations ctx={ctx} /> }
									{ page === "etapes" && <Planner ctx={ctx} steps={steps} /> }
									{ page === "bagages" && <Gear ctx={ctx} /> }
									{ page === "autonomie" && <Autonomy ctx={ctx} /> }
									{ page === "horaires" && <Timetable ctx={ctx} /> }
									{ page === "proche" && <Family ctx={ctx} /> }
									{ page === "modele" && <Reuse ctx={ctx} /> }
								</Card> }
							{ page === "etapes" &&
								<details>
									<summary>Journées, chambres et réservations du séjour</summary>
									<Trip detail={detail.data} onChange={refresh} />
								</details> }
						</div>
					</div>
				</> }
		</div>
	);
}
function DayView({
	ctx, select,
}: {
	ctx: Context;
	select: (page: Page) => void
}) {
	const {
		day, view, slots,
	} = ctx;
	const stage = view.stages.find(s => s.day === day.id);
	const selected = slots.filter(s => s.mine);
	const options = slots.filter(s => s.mine === "offered");
	const totals = Object.entries(day.totals).filter(([, n]) => n > 0);
	return (
		<>
			<div className="hb-between">
				<h2>Ma journée · { calendar(day.date) }</h2>
				<Button onClick={() => select("choix")}>
					{ view.participation ? "Modifier ma participation" : "Choisir mes étapes" }
				</Button>
			</div>
			{ options.length > 0 &&
				<button className="hb-item text-yellow" onClick={() => select("choix")}>
					Place proposée · { options.map(o => o.name).join(", ") } · Répondre
				</button> }
			<div className="hb-grid">
				{ stage && <Comparison current={[stage.line]} still title={`Parcours · ${distance(stage.meters)} · ${duration(stage.minutes)}`}/> }
				<div className="hb-list">
					<h3>Trajets de la journée</h3>
					{ totals.length===0&&<small>Distances à compléter</small> }
					{ totals.map(([key, n]) => <div key={key} className="hb-between border-b border-surface-1 pb-2"><span>{ key==="ride"?"Distance roulée":kinds[key as Kind] }</span><strong>{ distance(n) }</strong></div>) }
					{ selected.length > 0 &&
						<div className="hb-item" data-active>
							<strong>Je rejoins le groupe à { clock(selected[0].start, selected[0].offset) }</strong>
							<span>{ selected[0].name } · { statuses[selected[0].mine!] }</span>
						</div> }
				</div>
			</div>
			{ !selected.length && <p>Votre programme personnel est vide pour cette journée.</p> }
			{ selected.map(s =>
				<div key={s.id} className="hb-item">
					<ServiceRow s={s} />
					<b className={s.mine === "confirmed" ? "text-teal" : "text-yellow"}>{ statuses[s.mine!] }</b>
				</div>) }
			{ view.manager &&
				<div className="hb-item">
					<h3>Effectifs du jour</h3>
					{ slots.map(s =>
						<div className="hb-between" key={s.id}>
							<span>
								{ clock(s.start, s.offset) } · { s.name }
							</span>
							<b>
								{ s.confirmed }
								{ s.capacity != null ? ` sur ${s.capacity}` : s.confirmed>1?" confirmés":" confirmé" } · { s.waiting } en attente
							</b>
						</div>) }
					<Button className="justify-self-start" tone="secondary" onClick={() => select("reservations")}>
						Vérifier les réservations
					</Button>
				</div> }
			<div className="hb-between">
				<button className="hb-row text-teal font-semibold" onClick={() => select("proche")}>
					Prévenir un proche
					<ChevronRight size={16} />
				</button>
				<button className="hb-row text-teal font-semibold" onClick={() => select("comptes")}>
					Mes remboursements
					<ChevronRight size={16} />
				</button>
			</div>
		</>
	);
}
