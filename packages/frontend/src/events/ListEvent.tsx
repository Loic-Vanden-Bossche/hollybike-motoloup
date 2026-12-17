/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { List } from "../components/List/List.tsx";
import {
	Link, useNavigate, useParams,
} from "react-router-dom";
import { Cell } from "../components/List/Cell.tsx";
import { TEvent } from "../types/TEvent.ts";
import { Button } from "../components/Button/Button.tsx";
import { Plus } from "lucide-preact";
import { dateTimeToFrenchString } from "../components/Calendar/InputCalendar.tsx";
import {
	useEffect, useMemo,
} from "preact/hooks";
import { useSideBar } from "../sidebar/useSideBar.tsx";
import { api } from "../utils/useApi.ts";
import { TAssociation } from "../types/TAssociation.ts";
import { useUser } from "../user/useUser.tsx";
import { EUserScope } from "../types/EUserScope.ts";
import { Card } from "../components/Card/Card.tsx";
import { EventStatus } from "./EventStatus.tsx";

const month = new Intl.DateTimeFormat("fr-FR", { month: "short" });

export function ListEvent() {
	const { id } = useParams();
	const {
		association, setAssociation,
	} = useSideBar();
	const navigate = useNavigate();
	const { user } = useUser();
	const isAssociationIdValid = useMemo(() => id === undefined || /^[0-9]+$/.test(id), [id]);

	useEffect(() => {
		if (!isAssociationIdValid) {
			navigate("/not-found", { replace: true });
			return;
		}

		if (id && (association === undefined || association.id.toString() !== id)) {
			api<TAssociation>(`/associations/${id}`).then((res) => {
				if (res.status === 200 && res.data !== undefined) {
					setAssociation(res.data);
				} else if (res.status === 404 || res.status === 400) {
					navigate("/not-found", { replace: true });
				}
			});
		}
	}, [
		id,
		setAssociation,
		association,
		isAssociationIdValid,
		navigate,
	]);

	const filter = useMemo(() => {
		if (id === undefined) {
			return "";
		} else {
			return `id_association=eq:${association?.id ?? id}`;
		}
	}, [association, id]);

	if (!isAssociationIdValid) {
		return null;
	}

	return (
		<Card>
			<List
				columns={[
					{
						name: "Nom",
						id: "name",
					},
					{
						name: "Description",
						id: "description",
					},
					{
						name: "Début",
						id: "start_date_time",
					},
					{
						name: "Fin",
						id: "end_date_time",
					},
					{
						name: "Statut",
						id: "status",
					},
					{
						name: "Créateur",
						id: "owner",
					},
					{
						name: "Création",
						id: "create_date_time",
					},
					{
						name: "Association",
						id: "association",
						visible: user?.scope === EUserScope.Root,
					},
				]} filter={filter}
				baseUrl={"/events"} line={(e: TEvent) => [
					<Cell>
						<Link className={"record-link"} to={`/events/${e.id}`}>
							<span className={"ride-date"} aria-hidden={"true"}>
								<strong>{ new Date(e.start_date_time).getDate() }</strong>
								{ month.format(new Date(e.start_date_time)).replace(".", "") }
							</span>
							{ e.name }
						</Link>
					</Cell>,
					<Cell>
						{ e.description }
					</Cell>,
					<Cell>
						{ dateTimeToFrenchString(e.start_date_time, false) }
					</Cell>,
					<Cell>
						{ e.end_date_time ? dateTimeToFrenchString(e.end_date_time, false) : "Non précisée" }
					</Cell>,
					<Cell>
						<EventStatus status={e.status}/>
					</Cell>,
					<Cell>
						<Link to={`/users/${e.owner.id}`}>
							{ e.owner.username }
						</Link>
					</Cell>,
					<Cell>
						{ dateTimeToFrenchString(e.create_date_time, false) }
					</Cell>,
					<>
						{ user?.scope === EUserScope.Root &&
                        <Cell>
                        	<Link to={`/associations/${e.association.id}`}>
                        		{ e.association.name }
                        	</Link>
                        </Cell> }
					</>,
				]}
				action={
					<Button onClick={() => navigate("/events/new")}>
						<Plus size={18}/>Créer un événement
					</Button>
				}
			/>
		</Card>
	);
}
