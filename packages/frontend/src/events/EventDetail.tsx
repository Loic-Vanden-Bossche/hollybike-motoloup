import { CalendarLink } from "../club/ClubAgenda";
import { RideSession } from "../club/Live";
import { Film } from "../club/Film";
import { Trip } from "../club/Trip";
import {
	Camera, Route, Users, Wallet, RefreshCw,
} from "lucide-preact";
import {
	Link, Navigate, useParams,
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
import { useEventDecision } from "./EventDecision.tsx";
import { useNavigate } from "react-router-dom";
import { toast } from "react-toastify";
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
	const {
		ask, dialog,
	} = useEventDecision();
	const navigate = useNavigate();
	const [copying, setCopying] = useState(false);
	const base = `/events/${id}`;
	const [data, setData] = useState<TEvent>();
	const [detail, setDetail] = useState<TEventDetail>();
	const [departures, showDepartures] = useState(0);
	const [participantRefresh, setParticipantRefresh] = useState(false);
	const [closing, setClosing] = useState(false);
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
				if (event.data.status === EEventStatus.Cancelled || event.data.status === EEventStatus.Finished) {
					setClosing(false);
				}
				// Group access depends on the new status and the caller's participation.
				setParticipantRefresh(previous => !previous);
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
	async function reuse() {
		if (!finished || !editable || !data || copying) { return; }
		if (!await ask({
			title: "Reprendre cet itinéraire ?",
			action: "Créer le brouillon",
			description: "Seuls les tracés, les noms des étapes et les pauses seront repris dans ce club. Choisissez le départ avant de publier.",
		})) { return; }
		setCopying(true);
		try {
			const departure = new Date();
			departure.setDate(departure.getDate()+7);
			departure.setHours(9, 0, 0, 0);
			const res = await api<TEvent>("/events", {
				method: "POST",
				body: {
					reuseRoute: data.id,
					name: data.name,
					association: data.association.id,
					start_date: departure.toISOString(),
				},
			});
			if (res.status !== 201 || !res.data) { return toast.error(res.message ?? "Copie impossible"); }
			toast.success("Brouillon créé. Vérifiez le départ proposé.");
			navigate(`/events/${res.data.id}`);
		} catch { toast.error("Connexion interrompue. Vérifiez les brouillons avant de réessayer."); } finally { setCopying(false); }
	}
	const cover = data.image || user?.association.id === data.association.id && user.association.brand?.images?.eventCover;
	return (
		<div className={"grid gap-6 w-full min-w-0"}>
			{ dialog }
			<Card>
				{ cover && <img className="w-full h-44 object-cover rounded-xl mb-4" src={cover} alt=""/> }
				{ failed && <p role={"alert"}>Actualisation impossible. Les informations affichées peuvent être anciennes.</p> }
				<div className={"flex flex-wrap gap-3 justify-between items-center mb-3"}>
					<div className={"min-w-0"}>
						<span className={"ride-kicker mr-3"}>{ finished ? "Bilan de la sortie" : "Vue d’ensemble" }</span>
						<EventStatus status={data.status}/>
						<h2 className={"text-2xl font-bold mt-2 break-words"}>{ data.name }</h2>
					</div>
					{ organizer && data.status !== EEventStatus.Cancelled && <Link className="ui-trigger px-3 py-2 text-teal font-semibold" to={`/saison?vue=club&sortie=${data.id}&origine=bureau`}>Séances du club</Link> }
					<CalendarLink event={data}/>
					{ finished && organizer && detail.journey_steps.length > 0 &&
						<Link className="ui-trigger px-3 py-2 text-teal font-semibold" to={`/atelier/${data.id}?tab=report`}>Prévu et réalisé</Link> }
					{ finished && editable && detail.journey_steps.length > 0 &&
						<Button onClick={reuse} loading={copying}>Réutiliser l’itinéraire</Button> }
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
			{ detail.callerParticipation && <RideSession detail={detail} onChange={doReload}/> }
			{ detail.callerParticipation && data.end_date_time && data.start_date_time.toDateString() !== data.end_date_time.toDateString() && <Trip detail={detail}/> }
			{ finished && detail.callerParticipation && <Film key={`${data.id}-${detail.callerParticipation.isImagesPublic}`} id={data.id}/> }
			<div className={"grid gap-6 xl:grid-cols-2 items-start"}>
				<EventInfo event={data} organizer={organizer} editable={editable} steps={detail.journey_steps} participants={stats?.participants ?? detail.previewParticipantsCount} doReload={doReload} onSaved={setData} onClosing={setClosing}/>
				<EventJourney detail={detail} openDepartures={() => showDepartures(n => n + 1)} editable={editable && !finished && data.status !== EEventStatus.Cancelled} doReload={doReload}/>
				<EventParticipant manageAccess={organizer || user?.association.id===data.association.id && user?.scope===EUserScope.Admin || user?.scope===EUserScope.Root} departures={departures} steps={detail.journey_steps} sameClub={user?.association.id === data.association.id} joined={!closing && !!detail.callerParticipation} refresh={participantRefresh} editable={organizer && !finished && data.status !== EEventStatus.Cancelled} event={data} onChange={doReload}/>
				<EventGallery participation={detail.callerParticipation} key={data.id} eventId={data.id} onChange={doReload}/>
				{ (detail.expenses || detail.callerParticipation) &&
					<EventExpense key={data.id} expenses={detail.expenses ?? undefined} eventId={data.id} doReload={doReload} reload={reload}/> }
			</div>
		</div>
	);
}
