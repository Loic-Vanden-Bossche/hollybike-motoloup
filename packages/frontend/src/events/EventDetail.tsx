import {
	Camera, Route, Users, Wallet, RefreshCw,
} from "lucide-preact";
import {
	Navigate, useParams,
} from "react-router-dom";
import {
	api, useApi,
} from "../utils/useApi.ts";
import { useReload } from "../utils/useReload.ts";
import { TEvent } from "../types/TEvent.ts";
import { EEventRole } from "../types/EEventRole.ts";
import { EventStatus } from "./EventStatus.tsx";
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
	const km = (meters: number) => (meters / 1000).toLocaleString("fr-FR", { maximumFractionDigits: 1 });
	const money = stats?.finances;
	return (
		<div className={"grid gap-6 w-full min-w-0"}>
			<Card>
				{ failed && <p role={"alert"}>Actualisation impossible. Les informations affichées peuvent être anciennes.</p> }
				<div className={"flex flex-wrap gap-3 justify-between items-center mb-3"}>
					<div className={"min-w-0"}>
						<span className={"ride-kicker mr-3"}>{ finished ? "Bilan de la sortie" : "Vue d’ensemble" }</span>
						<EventStatus status={data.status}/>
						<h2 className={"text-2xl font-bold mt-2 break-words"}>{ data.name }</h2>
					</div>
					<Button tone={"secondary"} onClick={doReload}><RefreshCw size={16}/>Actualiser</Button>
				</div>
				{ stats ?
					<div className={"ride-stats"}>
						<div><Users/><strong>{ stats.participants } inscrit{ stats.participants > 1 && "s" }</strong>
							<span>{ stats.completedRiders } avec trajet terminé</span>
							{ stats.openRecordings > 0 && <span>Enregistrements ouverts · { stats.openRecordings }</span> }
						</div>
						<div><Route/><strong>{ stats.steps } étape{ stats.steps > 1 && "s" }</strong>
							<span>{ stats.plannedMeters == null ? "Distance non renseignée" : `${km(stats.plannedMeters)} km prévus` }
								{ stats.elevationGainMeters != null && ` · D+ ${Math.round(stats.elevationGainMeters)} m` }
							</span>
							{ stats.recordedMeters != null && <span>{ km(stats.recordedMeters) } km cumulés</span> }
							{ stats.recordedSeconds != null && <span>Durée cumulée · { Math.floor(stats.recordedSeconds / 3600) } h { Math.floor(stats.recordedSeconds / 60) % 60 } min { stats.recordedSeconds % 60 } s</span> }
						</div>
						<div><Camera/><strong>{ stats.photos } photo{ stats.photos > 1 && "s" }</strong><span>Galerie de la sortie</span></div>
						{ money &&
							<div><Wallet/><strong>{ euros(money.spent) }</strong><span>Dépenses{ money.budget != null && ` sur ${euros(money.budget)}` }</span>
								{ money.budget != null && <span>Solde · { euros(money.budget - money.spent) }</span> }
							</div> }
					</div> :
					<p>{ summary.status === 0 ? "Chargement…" : "Bilan indisponible. Actualisez pour réessayer." }</p> }
			</Card>
			<div className={"grid gap-6 xl:grid-cols-2 items-start"}>
				<EventInfo event={data} organizer={organizer} editable={editable} steps={detail.journey_steps.length} doReload={doReload} onSaved={setData}/>
				<EventJourney detail={detail} editable={editable && !finished && data.status !== EEventStatus.Cancelled} doReload={doReload}/>
				<EventParticipant refresh={reload} editable={organizer && !finished && data.status !== EEventStatus.Cancelled} event={data} onChange={doReload}/>
				<EventGallery key={data.id} eventId={data.id} onChange={doReload}/>
				{ detail.expenses && <EventExpense expenses={detail.expenses} eventId={data.id} doReload={doReload}/> }
			</div>
		</div>
	);
}
