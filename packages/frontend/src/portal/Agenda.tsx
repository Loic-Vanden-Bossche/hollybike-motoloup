import { EventCover } from "../theme/Picture";
import { useState } from "preact/hooks";
import {
	Link, useSearchParams, useNavigate,
} from "react-router-dom";
import {
	agendaTabs, agendaPosition, withAgenda,
} from "./model";
import {
	CalendarDays, ChevronRight, RefreshCw,
} from "lucide-preact";
import {
	practices, activityOf,
} from "../club/activities";
import {
	dateLabel, Feedback, Tabs,
} from "../club/shared";
import { CalendarLink } from "../club/ClubAgenda";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import { EEventStatus } from "../types/EEventStatus";
import type { TEvent } from "../types/TEvent";
import type { TList } from "../types/TList";
import { useApi } from "../utils/useApi";
import { EventStatus } from "../events/EventStatus";
import { Selection } from "./Selection";
import { Meetings } from "./Access";

import { CalendarSettings } from "./Calendar";

type Ride = TEvent & {
	caller_registration?: "waiting" | "offered" | "joined";
	offer_deadline?: number;
};

export default function Agenda() {
	const [params] = useSearchParams();
	const navigate = useNavigate();
	const position = agendaPosition(params);
	const {
		tab, page,
	} = position;
	function move(next: typeof tab, page = 1) {
		const url = withAgenda("/balades", {
			tab: next,
			page,
		});
		navigate(url, { replace: true });
	}
	return (
		<div className="hb-stack hb-enter w-full max-w-5xl mx-auto">
			<div className="hb-between">
				<Tabs items={agendaTabs} current={tab} onSelect={(next) => { if (next !== tab) { move(next); } }} />
				<div className="hb-row">
					<Link className="ui-trigger px-4 py-3" to={withAgenda("/voyage/solo", position)}>Préparer un voyage</Link>
					<Link className="ui-trigger px-4 py-3" to={withAgenda("/saison?vue=club", position)}>Séances du club</Link>
				</div>
			</div>
			{ tab === "filtres" ?
				<Selection /> :
				tab === "interclubs" ?
					<Meetings /> :
					<>
						{ tab === "inscriptions" && <CalendarSettings /> }
						<Rides key={tab} mine={tab === "inscriptions"} page={page - 1} go={i => move(tab, i + 1)} />
					</> }
		</div>
	);
}

function Rides({
	mine, page, go,
}: {
	mine: boolean;
	page: number;
	go: (next: number) => void
}) {
	const ride = (id: number) => withAgenda(`/balades/${id}`, {
		tab: mine ? "inscriptions" : "agenda",
		page: page + 1,
	});
	const [tick, retry] = useState(0);
	const refresh = () => retry(t => t + 1);
	const {
		data, status,
	} = useApi<TList<Ride>>(
		`/events/${mine ? "participating" : "future"}?per_page=12&page=${page}&sort=start_date_time.asc&include_waitlist=${mine}`,
		[tick],
	);
	const joined = useApi<TList<Ride>>("/events/participating?per_page=5&page=0", [tick], { if: !mine && page === 0 });
	const upcoming = (r: TEvent) => [EEventStatus.Now, EEventStatus.Scheduled].includes(r.status);
	const next = !mine && !page ? joined.data?.data.find(upcoming) ?? data?.data.find(upcoming) : undefined;
	const rows = data?.data.filter(r => r.id !== next?.id && r.status !== EEventStatus.Pending) ?? [];
	return (
		<section className="hb-stack">
			{ next &&
				<Card className="hb-stack">
					<EventCover event={next} className="rounded-2xl w-full h-36 object-cover"/>
					<div className="hb-between">
						<div className="hb-list">
							<span className="hb-chip">
								<CalendarDays />
								{ joined.data?.data.some(e => e.id === next.id) ? "Ma prochaine balade" : "Prochaine sortie du club" }
							</span>
							<strong className="text-xl">{ next.name }</strong>
							<p>
								{ dateLabel(+next.start_date_time) } · { practices[activityOf(next.activity)] }
							</p>
						</div>
						<Link className="ui-button ride-primary px-4 py-3 font-semibold" to={ride(next.id)}>
							Ouvrir la sortie
						</Link>
					</div>
				</Card> }
			<div className="hb-between">
				<h2>{ mine ? "Mes inscriptions" : "Sorties du club" }</h2>
				<Button tone="secondary" onClick={refresh}>
					<RefreshCw size={16} />
					Actualiser
				</Button>
			</div>
			{ !data ?
				<Feedback status={status} retry={refresh} /> :
				page > 0 && page >= data.total_page ?
					<Card className="hb-list">
						Cette page n’est plus disponible.
						<Button tone="secondary" onClick={() => go(0)}>Revenir à la première page</Button>
					</Card> :
					!rows.length ?
						<Card>
							{ next ?
								"Aucune autre sortie annoncée pour le moment." :
								mine ?
									"Vous n’avez aucune inscription." :
									"Aucune sortie à venir. Consultez les sondages du club." }
						</Card> :
						<div className="grid gap-3 xl:grid-cols-2">
							{ rows.map(event =>
								<Card key={event.id} className="hb-list">
									<div className="hb-between">
										<span className="hb-chip">{ practices[activityOf(event.activity)] }</span>
										<EventStatus status={event.status} />
									</div>
									<Link className="hb-between min-h-11" to={ride(event.id)}>
										{ event.name }
										<ChevronRight size={17} />
									</Link>
									<p>{ dateLabel(+event.start_date_time) }</p>
									{ event.caller_registration === "offered" && event.offer_deadline ?
										<strong className="text-teal">Place à confirmer avant le { dateLabel(event.offer_deadline) }</strong> :
										event.caller_registration === "waiting" ? <small>Sur liste d’attente</small> :
											mine && <CalendarLink event={event} /> }
								</Card>) }
						</div> }
			{ data && data.total_page > 1 && page < data.total_page &&
				<div className="hb-between">
					<Button tone="secondary" disabled={!page} onClick={() => go(page - 1)}>
						Précédent
					</Button>
					<small>
						{ page + 1 } / { data.total_page }
					</small>
					<Button tone="secondary" disabled={page + 1 >= data.total_page} onClick={() => go(page + 1)}>
						Suivant
					</Button>
				</div> }
		</section>
	);
}
