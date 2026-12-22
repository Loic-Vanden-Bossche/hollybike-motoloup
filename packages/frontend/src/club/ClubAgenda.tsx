import { Link } from "react-router-dom";
import {
	useEffect, useState,
} from "preact/hooks";
import { Card } from "../components/Card/Card";
import { Button } from "../components/Button/Button";
import { EEventStatus } from "../types/EEventStatus";
import type { TList } from "../types/TList";
import type { TEvent } from "../types/TEvent";
import { useUser } from "../user/useUser";
import { useApi } from "../utils/useApi";
import {
	dateLabel, download,
} from "./shared";
import { calendar } from "./calendar";

export function CalendarLink({ event }: { event: TEvent }) {
	if (event.status !== EEventStatus.Scheduled) { return null; }
	return (
		<Button
			tone="secondary"
			onClick={() =>
				download(
					new Blob([calendar(event, location.origin)], { type: "text/calendar;charset=utf-8" }),
					`hollybike-${ event.id }.ics`,
				)}
		>
			Ajouter au calendrier
		</Button>
	);
}
export function ClubAgenda() {
	const [tick, refresh] = useState(0);
	useEffect(() => {
		const id = setInterval(() => {
			if (!document.hidden) { refresh(t => t + 1); }
		}, 120000);
		return () => clearInterval(id);
	}, []);
	const mine = useApi<TList<TEvent>>("/events/participating?per_page=5&page=0", [tick]);
	const events = mine.data?.data ?? [];
	const live = events.find(e => e.status === EEventStatus.Now);
	const next = events.find(e => e.status === EEventStatus.Scheduled);
	const explore = useApi<TList<TEvent>>("/events/future?per_page=3&page=0&sort=start_date_time.asc", [tick], { if: !!mine.data && !live && !next });
	const suggested = explore.data?.data?.find(e => e.status === EEventStatus.Scheduled);
	const last = events.find(e => e.status === EEventStatus.Finished);
	const item = live ?? next ?? suggested ?? last;
	const club = useUser().user?.association;
	const cover = item?.image || item && club?.id === item.association.id && club.brand?.images?.eventCover;
	return (
		<div className="hb-stack">
			<Card className="hb-stack">
				{ cover && <img className="w-full h-36 object-cover rounded-xl" src={cover} alt=""/> }
				<div className="hb-between">
					{ item ?
						<div className="hb-list">
							<div>
								<span className="hb-chip">
									{ live ?
										"En route" :
										next ?
											"Ma prochaine balade" :
											suggested ?
												"À découvrir" :
												"Ma dernière sortie" }
								</span>
							</div>
							<h2>{ item.name }</h2>
							<small>
								{ dateLabel(+item.start_date_time) } · { item.association.name }
							</small>
						</div> :
						<h2>Organiser une balade</h2> }
					<div className="hb-row">
						{ item &&
							<Link className="ui-trigger px-3 py-2" to={`/events/${ item.id}`}>
								{ live ? "Suivre le groupe" : item === last ? "Bilan et souvenirs" : "Ouvrir la sortie" }
							</Link> }
						<Link className="ui-trigger px-3 py-2" to="/polls/new">
							Sonder le club
						</Link>
						<Link className="ui-trigger px-3 py-2" to="/roadbook">
							Tracer un parcours
						</Link>
					</div>
				</div>
				{ mine.status !== 0 && !mine.data &&
					<button className="text-teal" onClick={() => refresh(t => t + 1)}>
						Recharger mes sorties
					</button> }
			</Card>
		</div>
	);
}
