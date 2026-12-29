import { Rally } from "../portal/Rally";
import { EventAccess } from "../portal/Access";
import {
	Welcome, SaddleExchange,
} from "../portal/BeforeDeparture";
import { activityOf } from "../club/activities";
import { effectiveFinish } from "./eventValues";
import type { Step } from "../club/routePlan";
import { useUser } from "../user/useUser";
/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { EventGroup } from "./EventGroup.tsx";
import { EventWaitlist } from "./EventWaitlist.tsx";
import { EEventStatus } from "../types/EEventStatus.ts";
import { List } from "../components/List/List.tsx";
import { TEventParticipation } from "../types/TEventParticipation.ts";
import { Cell } from "../components/List/Cell.tsx";
import { dateTimeToFrenchString } from "../components/Calendar/InputCalendar.tsx";
import {
	ArrowDown, ArrowUp, Trash2, ExternalLink, Star,
} from "lucide-preact";
import { Button } from "../components/Button/Button.tsx";
import { TEvent } from "../types/TEvent.ts";
import { EEventRole } from "../types/EEventRole.ts";
import {
	useCallback, useState,
} from "preact/hooks";
import { api } from "../utils/useApi.ts";
import { toast } from "react-toastify";
import { DoReload } from "../utils/useReload.ts";
import { ModalAddParticipants } from "./ModalAddParticipants.tsx";
import { Link } from "react-router-dom";
import { Card } from "../components/Card/Card.tsx";

interface EventParticipantsProps {
	departures: number,
	steps: Step[],
	event: TEvent,
	joined: boolean,
	sameClub: boolean,
	editable: boolean,
	manageAccess: boolean,
	onChange: () => void,
	refresh: boolean
}

export function EventParticipant(props: EventParticipantsProps) {
	const { user } = useUser();
	const moto=activityOf(props.event.activity)==="moto";
	const scheduled = props.event.status === EEventStatus.Scheduled;
	const manageDraft = props.editable && props.event.status === EEventStatus.Pending;
	const doReload = () => { props.onChange(); };
	const [visible, setVisible] = useState(false);
	const removeParticipant = useCallback((userId: number) => {
		api(`/events/${props.event.id}/participations/${userId}`, { method: "DELETE" }).then((res) => {
			if (res.status === 200) {
				toast("Participant supprimé", { type: "success" });
				doReload();
			} else {
				toast(res.message, { type: "error" });
			}
		});
	}, [
		props.event.id,
		toast,
		doReload,
	]);
	return (
		<Card>
			<h2 className={"text-xl font-bold mb-4"}>Participants</h2>
			{ (props.sameClub && scheduled || manageDraft) &&
				<EventWaitlist
					moto={moto}
					owner={user?.id === props.event.owner.id}
					scheduled={scheduled}
					onChange={doReload}
					key={props.event.id}
					id={props.event.id}
					refresh={props.refresh}
				/> }
			{ props.manageAccess && <EventAccess event={props.event} reload={doReload}/> }
			{ scheduled && props.joined && <Welcome event={props.event.id} start={+props.event.start_date_time}/> }
			{ scheduled && moto && props.sameClub && <SaddleExchange event={props.event.id} reload={doReload}/> }
			{ props.joined && (scheduled || props.event.status === EEventStatus.Now) && <Rally event={props.event.id} start={+props.event.start_date_time} end={+effectiveFinish(props.event.start_date_time, props.event.end_date_time)}/> }
			{ props.joined && [
				EEventStatus.Pending,
				EEventStatus.Scheduled,
				EEventStatus.Now,
			].includes(props.event.status) && <EventGroup start={props.event.start_date_time.getTime()} steps={props.steps} departures={props.departures} id={props.event.id} refresh={props.refresh} onChange={doReload}/> }
			<List
				action={props.editable && <Button onClick={() => setVisible(true)}>Ajouter des participants</Button>}
				if={props.event.id !== -1}
				columns={[
					{
						name: "",
						id: "",
					},
					{
						name: "Nom d'utilisateur",
						id: "username",
					},
					{
						name: "Rôle",
						id: "role",
					},
					{
						name: "Rejoint le",
						id: "joined_date_time",
					},
					{
						name: "Image",
						id: "is_image_public",
					},
					{
						name: "Trajet",
						id: "journey",
					},
					{
						name: "",
						id: "",
					},
				]}
				reload={props.refresh}
				baseUrl={`/events/${props.event.id}/participations`}
				line={(p: TEventParticipation) =>
					[
						<Cell>{ p.user.id === props.event.owner.id ? <Star size={16} className={"text-yellow"} /> : undefined }</Cell>,
						<Cell>{ p.user.username }</Cell>,
						<Cell>{ props.editable ? <EventRole role={p.role} eventId={props.event.id} userId={p.user.id} doReload={doReload}/> : p.role === EEventRole.Member ? "Membre" : "Organisateur" }</Cell>,
						<Cell>{ dateTimeToFrenchString(p.joinedDateTime, false) }</Cell>,
						<Cell>{ p.isImagesPublic ? "Association" : "Inscrits" }</Cell>,
						<Cell>
							{ p.stepJourneys?.some(s => s.hasRecordedPositions) && <p>Enregistrement ouvert</p> }
							{ p.stepJourneys?.some(s => s.journey) ?
								p.stepJourneys.map(s => s.journey &&
									<Link key={s.stepId} className={"flex items-center gap-1"} to={`/user-journey/${s.journey.id}`}>Étape terminée <ExternalLink size={16}/></Link>) :
								p.journey ? <Link to={`/user-journey/${p.journey.id}`}>Terminé <ExternalLink size={16}/></Link> : "Inscrit" }
						</Cell>,
						<Cell>
							{ props.editable && p.user.id !== props.event.owner.id ?
								<button
									type={"button"} className={"icon-control text-red"} aria-label={`Retirer ${p.user.username}`}
									onClick={() => { if (confirm(`Retirer ${p.user.username} de la sortie ?`)) { removeParticipant(p.user.id); } }}
								><Trash2 size={16}/>
								</button> :
								undefined }
						</Cell>,
					]}
			/>
			{ visible && <ModalAddParticipants visible={visible} setVisible={setVisible} eventId={props.event.id} doReload={doReload}/> }
		</Card>
	);
}

interface EventRoleProps {
	role: EEventRole,
	eventId: number,
	userId: number,
	doReload: DoReload
}

function EventRole(props: EventRoleProps) {
	const demote = useCallback(() => {
		api(`/events/${props.eventId}/participations/${props.userId}/demote`, { method: "PATCH" }).then((res) => {
			if (res.status === 200) {
				toast("Participation mise à jour", { type: "success" });
				props.doReload();
			} else if (res.status === 403 && res.message === "Vous ne pouvez pas vous rétrograder") {
				toast(res.message, { type: "warning" });
			} else {
				toast(res.message, { type: "error" });
			}
		});
	}, [
		props.doReload,
		props.eventId,
		props.userId,
	]);

	const promote = useCallback(() => {
		api(`/events/${props.eventId}/participations/${props.userId}/promote`, { method: "PATCH" }).then((res) => {
			if (res.status === 200) {
				toast("Participation mise à jour", { type: "success" });
				props.doReload();
			} else {
				toast(res.message, { type: "error" });
			}
		});
	}, [
		props.doReload,
		props.eventId,
		props.userId,
	]);

	if (props.role === EEventRole.Member) {
		return (
			<button className={"flex items-center min-h-11 gap-1.5 hover:text-blue transition-colors"} aria-label={"Nommer organisateur"} onClick={promote}>
				Membre
				<ArrowUp size={14} />
			</button>
		);
	} else {
		return (
			<button className={"flex items-center min-h-11 gap-1.5 hover:text-blue transition-colors"} aria-label={"Passer au rôle de membre"} onClick={demote}>
				Organisateur
				<ArrowDown size={14} />
			</button>
		);
	}
}
