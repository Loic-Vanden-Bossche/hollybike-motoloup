/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { List } from "../../components/List/List.tsx";
import { TUserJourney } from "../../types/TUserJourney.ts";
import { Cell } from "../../components/List/Cell.tsx";
import {
	speed, meters, distance, elapsed,
} from "../../journey/metrics.ts";
import { Eye } from "lucide-preact";
import { useNavigate } from "react-router-dom";
import { Card } from "../../components/Card/Card.tsx";

export function ListUserJourney({ userId }: { userId: number }) {
	const navigate = useNavigate();
	return (
		<Card>
			<h2 className={"text-xl font-bold mb-4"}>Parcours enregistrés</h2>
			<List
				line={(uj: TUserJourney) => [
					<Cell>
						{ meters(uj.total_elevation_gain) }
					</Cell>,
					<Cell>
						{ meters(uj.total_elevation_loss) }
					</Cell>,
					<Cell>
						{ distance(uj.total_distance) }
					</Cell>,
					<Cell>
						{ meters(uj.min_elevation) }
					</Cell>,
					<Cell>
						{ meters(uj.max_elevation) }
					</Cell>,
					<Cell>
						{ elapsed(uj.total_time) }
					</Cell>,
					<Cell>
						{ speed(uj.max_speed) }
					</Cell>,
					<Cell>
						{ speed(uj.avg_speed) }
					</Cell>,
					<Cell>
						<button className={"icon-control"} aria-label={"Afficher le parcours"} onClick={() => navigate(`/user-journey/${uj.id}`)}><Eye/></button>
					</Cell>,
				]}
				baseUrl={`/user-journeys/user/${userId}`}
				columns={[
					{
						name: "Dénivelé positif",
						id: "total_elevation_gain",
					},
					{
						name: "Dénivelé négatif",
						id: "total_elevation_loss",
					},
					{
						name: "Distance totale",
						id: "total_distance",
					},
					{
						name: "Altitude minimale",
						id: "min_elevation",
					},
					{
						name: "Altitude maximale",
						id: "max_elevation",
					},
					{
						name: "Temps total",
						id: "total_time",
					},
					{
						name: "Vitesse max",
						id: "max_speed",
					},
					{
						name: "Vitesse moyenne",
						id: "avg_speed",
					},
				]}
			/>
		</Card>
	);
}
