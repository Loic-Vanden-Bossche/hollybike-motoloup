import { useState } from "preact/hooks";
import { Link } from "react-router-dom";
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

const tabs = {
	agenda: "Agenda",
	mine: "Mes inscriptions",
	search: "Filtres de sorties",
	meetings: "Interclubs",
};

export default function Agenda() {
	const [tab, set] = useState<keyof typeof tabs>("agenda");
	return (
		<div className="hb-stack hb-enter w-full max-w-5xl mx-auto">
			<div className="hb-between">
				<Tabs items={tabs} current={tab} onSelect={set} />
				<div className="hb-row">
					<Link className="ui-trigger px-4 py-3" to="/voyage/solo">Préparer un voyage</Link>
					<Link className="ui-trigger px-4 py-3" to="/saison?vue=club">Séances du club</Link>
				</div>
			</div>
			{ tab === "search" ?
				<Selection /> :
				tab === "meetings" ?
					<Meetings /> :
					<>
						{ tab === "mine" && <CalendarSettings /> }
						<Rides key={tab} mine={tab === "mine"} />
					</> }
		</div>
	);
}

function Rides({ mine }: { mine: boolean }) {
	const [page, go] = useState(0);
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
					{ next.image && <img className="rounded-2xl w-full h-36 object-cover" alt="" src={next.image} /> }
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
						<Link className="ui-button ride-primary px-4 py-3 font-semibold" to={`/balades/${next.id}`}>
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
								<Link className="hb-between min-h-11" to={`/balades/${event.id}`}>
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
			{ data && data.total_page > 1 &&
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
