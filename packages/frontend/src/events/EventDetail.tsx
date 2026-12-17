import {
	Navigate, useParams,
} from "react-router-dom";
import {
	api, useApi,
} from "../utils/useApi.ts";
import { useReload } from "../utils/useReload.ts";
import { TEvent } from "../types/TEvent.ts";
import { EEventRole } from "../types/EEventRole.ts";
import { EEventStatus } from "../types/EEventStatus.ts";
import {
	TEventDetail, TEventSummary,
} from "../types/TEventDetail.ts";
import { EventInfo } from "./EventInfo.tsx";
import { EventJourney } from "./EventJourney.tsx";
import { EventParticipant } from "./EventParticipants.tsx";
import { EventGallery } from "./EventGallery.tsx";
import { EventExpense } from "./EventExpense.tsx";
import { Card } from "../components/Card/Card.tsx";
import { Button } from "../components/Button/Button.tsx";
import { euros } from "./eventValues.ts";
import {
	useState, useEffect,
} from "preact/hooks";
import { useUser } from "../user/useUser.tsx";
import { EUserScope } from "../types/EUserScope.ts";

export function EventDetail() {
	const { id } = useParams();
	return id && /^\d+$/.test(id) ? <EventPage key={id} id={id}/> : <Navigate to={"/not-found"} replace/>;
}

function EventPage({ id }: { id: string }) {
	const {
		reload, doReload,
	} = useReload();
	const { user } = useUser();
	const base = `/events/${id}`;
	const [data, setData] = useState<TEvent>();
	const [detail, setDetail] = useState<TEventDetail>();
	const [failed, setFailed] = useState(false);
	const [missing, setMissing] = useState(false);
	const summary = useApi<TEventSummary>(`${base}/summary`, [reload]);
	useEffect(() => {
		let active = true;
		Promise.all([api<TEvent>(base), api<TEventDetail>(`${base}/details`)]).then(([event, details]) => {
			if (!active) { return; }
			const unavailable = (code: number) => code === 400 || code === 403 || code === 404;
			if (unavailable(event.status) || unavailable(details.status)) {
				setMissing(true);
			} else if (event.data && details.data) {
				setData(event.data);
				setDetail(details.data);
				setFailed(false);
			} else {
				setFailed(true);
			}
		}).catch(() => { if (active) { setFailed(true); } });
		return () => { active = false; };
	}, [base, reload]);
	if (missing) { return <Navigate to={"/not-found"} replace/>; }
	if (!data || !detail) {
		return failed ? <Button onClick={doReload}>Réessayer</Button> : <p>Chargement…</p>;
	}
	const organizer = detail.callerParticipation?.role === EEventRole.Organizer;
	const editable = organizer || user?.scope === EUserScope.Root;
	const finished = data.status === EEventStatus.Finished;
	const stats = summary.data;
	const money = stats?.finances;
	return (
		<div className={"grid gap-6 w-full min-w-0"}>
			<Card>
				{ failed && <p role={"alert"}>Actualisation impossible. Les informations affichées peuvent être anciennes.</p> }
				<div className={"flex flex-wrap gap-3 justify-between items-center mb-3"}>
					<h2 className={"text-xl font-bold"}>{ finished ? "Bilan de la sortie" : "Vue d’ensemble" }</h2>
					<Button onClick={doReload}>Actualiser</Button>
				</div>
				{ stats ?
					<div className={"grid gap-3 sm:grid-cols-2 lg:grid-cols-3"}>
						<p>{ stats.participants } inscrit(s) · { stats.completedRiders } avec trajet terminé</p>
						<p>{ stats.steps } étape(s) · { stats.plannedMeters == null ? "Distance non renseignée" : `${(stats.plannedMeters / 1000).toFixed(1) } km prévus` }
							{ stats.elevationGainMeters != null && ` · D+ ${Math.round(stats.elevationGainMeters)} m` }
						</p>
						<p>{ stats.photos } photo(s)</p>
						{ stats.openRecordings > 0 && <p>{ stats.openRecordings } enregistrement(s) ouvert(s)</p> }
						{ stats.recordedMeters != null && <p>{ (stats.recordedMeters / 1000).toFixed(1) } km cumulés</p> }
						{ stats.recordedSeconds != null && <p>Durée cumulée · { Math.floor(stats.recordedSeconds / 3600) } h { Math.floor(stats.recordedSeconds / 60) % 60 } min { stats.recordedSeconds % 60 } s</p> }
						{ money &&
							<p>Dépenses · { euros(money.spent) }
								{ money.budget != null && ` / ${euros(money.budget)} · Solde ${euros(money.budget - money.spent)}` }
							</p> }
					</div> :
					<p>{ summary.status === 0 ? "Chargement…" : "Bilan indisponible. Actualisez pour réessayer." }</p> }
			</Card>
			<div className={"grid gap-6 xl:grid-cols-2 items-start"}>
				<EventInfo event={data} organizer={organizer} editable={editable} steps={detail.journey_steps.length} doReload={doReload} onSaved={setData}/>
				<EventJourney detail={detail} editable={editable && !finished && data.status !== EEventStatus.Cancelled} doReload={doReload}/>
				<EventParticipant refresh={reload} editable={organizer && !finished && data.status !== EEventStatus.Cancelled} event={data} onChange={doReload}/>
				<EventGallery eventId={data.id} onChange={doReload}/>
				{ detail.expenses && <EventExpense expenses={detail.expenses} eventId={data.id} doReload={doReload}/> }
			</div>
		</div>
	);
}
