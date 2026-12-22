import { Debrief } from "../club/Debrief";
import { useParams } from "react-router-dom";
import { useApi } from "../utils/useApi.ts";
import { TUserJourney } from "../types/TUserJourney.ts";
import { TrackMap } from "../journey/TrackMap.tsx";

import {
	speed, meters, distance, elapsed,
} from "../journey/metrics.ts";

export function UserJourney() {
	const { id } = useParams();
	const journey = useApi<TUserJourney>(`/user-journeys/${id}`);
	const ride = journey.data;
	const duration = ride?.total_time;
	return (
		<div className={"flex flex-col gap-5 grow"}>
			{ ride &&
				<div className={"ride-stats"}>
					<div>Distance<strong>{ distance(ride.total_distance) }</strong>
						<span>Durée · { elapsed(duration) }</span>
					</div>
					<div>Altitude max.<strong>{ meters(ride.max_elevation) }</strong><span>Min. · { meters(ride.min_elevation) }</span></div>
					<div>Dénivelé positif<strong>{ meters(ride.total_elevation_gain) }</strong><span>Négatif · { meters(ride.total_elevation_loss) }</span></div>
					<div>Vitesse moyenne<strong>{ speed(ride.avg_speed) }</strong><span>Pointe · { speed(ride.max_speed) }</span></div>
				</div> }
			<TrackMap file={ride?.file} loading={journey.status === 0}/>
			{ ride&&<Debrief key={id} id={Number(id)}/> }
		</div>
	);
}
