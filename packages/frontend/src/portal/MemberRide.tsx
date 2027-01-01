import { EventCover } from "../theme/Picture";
import { FitDownload } from "../season/FitDownload";
import {
	Link, Navigate, useLocation, useParams,
} from "react-router-dom";
import {
	ArrowLeft, Megaphone, MapPin, RefreshCw, Wallet, ChevronDown,
} from "lucide-preact";
import {
	useState, useEffect,
} from "preact/hooks";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import {
	activityOf, practices,
} from "../club/activities";
import { CalendarLink } from "../club/ClubAgenda";
import {
	dateLabel, Feedback,
} from "../club/shared";
import { useSections } from "../club/PracticePicker";
import { EventGroup } from "../events/EventGroup";
import { EventExpense } from "../events/EventExpense";
import {
	agendaPosition, withAgenda,
} from "./model";
import { EventStatus } from "../events/EventStatus";
import { EventWaitlist } from "../events/EventWaitlist";
import { Facts } from "../events/Difficulty";
import { effectiveFinish } from "../events/eventValues";
import type { Board } from "../events/board";
import { useUser } from "../user/useUser";
import type { TEventDetail } from "../types/TEventDetail";
import { EEventRole } from "../types/EEventRole";
import { EEventStatus } from "../types/EEventStatus";
import { useApi } from "../utils/useApi";
import { useReload } from "../utils/useReload";
import { EventAccess } from "./Access";
import {
	SaddleExchange, Welcome,
} from "./BeforeDeparture";
import { Rally } from "./Rally";

export default function MemberRide() {
	const { id } = useParams();
	return id && /^\d+$/.test(id) ? <Ride key={id} id={Number(id)} /> : <Navigate replace to="/balades" />;
}

function Ride({ id }: { id: number }) {
	const { user } = useUser();
	const {
		hash, search,
	} = useLocation();
	const position = agendaPosition(new URLSearchParams(search));
	const [accounts, showAccounts] = useState(false);
	const back =
		<Link className="hb-row min-h-11" to={withAgenda("/balades", position)}>
			<ArrowLeft size={17} />
			Mes balades
		</Link>;
	const {
		reload, doReload,
	} = useReload();
	const {
		data, status,
	} = useApi<TEventDetail>(`/events/${id}/details`, [reload]);
	const { data: sections } = useSections(!!data?.event.sectionId);
	const event = data?.event;
	const scheduled = event?.status === EEventStatus.Scheduled;
	const active = scheduled || event?.status === EEventStatus.Now;
	const joined = !!data?.callerParticipation;
	const board = useApi<Board>(`/events/${id}/group/board`, [reload], {
		if: joined && active,
		parseDates: false,
	});
	const last = board.data?.posts.slice().sort((a, b) => b.at - a.at)[0];
	const key = `hollybike:visit:${user?.association.id}:${user?.id}:${id}`;
	const [previous] = useState(() => {
		try {
			return Number(localStorage.getItem(key));
		} catch {
			return 0;
		}
	});
	useEffect(() => {
		if (event?.update_date_time) {
			try {
				localStorage.setItem(key, String(+event.update_date_time));
			} catch {
				/* Optional visit history. */
			}
		}
	}, [event, key]);
	const loaded = !!data;
	useEffect(() => {
		if (loaded && hash) {
			const target = document.getElementById(hash.slice(1));
			target?.scrollIntoView({ block: "start" });
		}
	}, [loaded, hash]);
	if (!data || !event) {
		return <div className="hb-stack">{ back }<Feedback status={status} retry={doReload} /></div>;
	}
	const { journey_steps: steps } = data;
	const local = user?.association.id === event.association.id;
	const activity = activityOf(event.activity);
	const start = +event.start_date_time;
	const departure = steps[0]?.journey.start;
	const place = departure?.place_name || departure?.city_name;
	const section = sections?.sections.find(s => s.id === event.sectionId);
	return (
		<div className="hb-stack hb-enter w-full max-w-3xl mx-auto">
			<div className="hb-between">
				{ back }
				<Button tone="secondary" onClick={doReload}>
					<RefreshCw size={16} />
					Actualiser
				</Button>
			</div>
			<Card className="hb-stack">
				<EventCover event={event} className="rounded-2xl w-full h-36 object-cover"/>
				<div className="hb-between">
					<span className="hb-chip">
						{ practices[activity] } · { event.association.name }
					</span>
					<EventStatus status={event.status} />
				</div>
				<div className="hb-list">
					<strong className="text-xl">{ event.name }</strong>
					<strong>
						{ dateLabel(start) }
						{ event.end_date_time && ` → ${dateLabel(+event.end_date_time)}` }
					</strong>
					{ place &&
						<p className="hb-row">
							<MapPin size={16} />
							{ place }
						</p> }
					{ previous > 0 && +event.update_date_time > previous &&
						<span className="text-yellow">
							Sortie modifiée depuis votre dernière visite · { dateLabel(+event.update_date_time) }
						</span> }
					{ event.description && <p className="whitespace-pre-line">{ event.description }</p> }
				</div>
				{ scheduled && local &&
					<div id="registration">
						<EventWaitlist
							id={id}
							scheduled
							owner={user?.id === event.owner.id}
							refresh={reload}
							onChange={doReload}
							participantView
							moto={activity === "moto"}
						/>
					</div> }
				{ joined && last &&
					<div className="hb-item" data-active>
						<strong className="hb-row">
							<Megaphone size={18} />
							Dernier message du groupe
						</strong>
						<small>
							{ last.name } · { dateLabel(last.at) }
						</small>
						<p className="whitespace-pre-line">{ last.text }</p>
						{ last.required && !last.confirmed.includes(board.data!.group.self) &&
							<small>Confirmez la lecture dans Groupe → Messages.</small> }
					</div> }
				<div className="hb-row member-actions">
					{ joined && local && event.status !== EEventStatus.Cancelled && <Link className="ui-trigger px-4 py-3" to={withAgenda(`/saison?vue=club&sortie=${id}&origine=membre`, position)}>Séances du club</Link> }
					{ local && event.end_date_time && event.start_date_time.toDateString() !== event.end_date_time.toDateString() &&
					<Link className="ui-trigger px-4 py-3" to={withAgenda(`/voyage/${id}`, position)}>
						{ joined ? "Ouvrir mon voyage" : "Aperçu de l’itinéraire" }
					</Link> }
					{ joined && local &&
					<button type="button" className="ui-trigger px-4 py-3 inline-flex gap-2 items-center text-teal font-semibold" aria-expanded={accounts} onClick={() => showAccounts(!accounts)}>
						<Wallet size={16} aria-hidden="true" />
						Mes remboursements
						<ChevronDown size={16} aria-hidden="true" className={accounts ? "rotate-180" : ""} />
					</button> }
					{ joined && <CalendarLink event={event} /> }
				</div>
				{ joined && local && accounts && <EventExpense inlineSummary eventId={id} reload={reload} doReload={doReload} /> }
				{ section?.equipment && <p>Matériel conseillé · { section.equipment }</p> }
			</Card>
			{ active && local &&
				<Card className="hb-stack">
					{ scheduled && joined &&
						<div id="welcome">
							<Welcome event={id} start={start} />
						</div> }
					{ scheduled && activity === "moto" &&
						<div id="saddles">
							<SaddleExchange event={id} reload={doReload} initial={hash === "#saddles"} />
						</div> }
					{ joined &&
						<>
							<Rally event={id} start={start} end={+effectiveFinish(event.start_date_time, event.end_date_time)} />
							<EventGroup id={id} refresh={reload} onChange={doReload} start={start} steps={steps} departures={0} />
						</> }
				</Card> }
			{ data.callerParticipation?.role === EEventRole.Organizer &&
				<Card className="hb-stack">
					<h2>Participants</h2>
					<EventAccess event={event} reload={doReload} />
				</Card> }
			{ !!steps.length &&
				<Card className="hb-stack">
					<h2>Programme</h2>
					{ steps.map((s, i) =>
						<div className="hb-item" key={s.id}>
							<strong>
								{ i + 1 }. { s.name || s.journey.name }
							</strong>
							<Facts activity={activityOf(s.activity ?? event.activity)} difficulty={s.difficulty} />
							{ joined && local && s.journey.file && <FitDownload course={s.journey.id}/> }
							{ joined && local && <Link className="hb-row min-h-11" to={withAgenda(`/atelier/${id}?step=${s.id}&origine=membre`, position)}>Contributions et observations</Link> }
						</div>) }
				</Card> }
		</div>
	);
}
