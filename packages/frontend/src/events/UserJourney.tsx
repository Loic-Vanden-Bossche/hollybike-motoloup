import { Debrief } from "../club/Debrief";
import { Feedback } from "../club/shared";
import {
	Navigate, useParams,
} from "react-router-dom";
import { useApi } from "../utils/useApi.ts";
import { useReload } from "../utils/useReload";
import { TUserJourney } from "../types/TUserJourney.ts";
import { TrackMap } from "../journey/TrackMap.tsx";

import {
	speed, meters, distance, elapsed,
} from "../journey/metrics.ts";

export function UserJourney() {
	const { id } = useParams();
	const valid = id !== undefined && /^\d+$/.test(id);
	const {
		reload, doReload,
	} = useReload();
	const {
		data: ride, status,
	} = useApi<TUserJourney>(`/user-journeys/${id}`, [reload], { if: valid });
	if (!valid || status === 400 || status === 404) {
		return <Navigate to="/not-found" replace/>;
	}
	if (!ride) { return <Feedback status={status} retry={doReload}/>; }
	return (
		<div className={"flex flex-col gap-5 grow"}>
			<div className={"ride-stats"}>
				<div>Distance<strong>{ distance(ride.total_distance) }</strong>
					<span>Durée · { elapsed(ride.total_time) }</span>
				</div>
				<div>Altitude max.<strong>{ meters(ride.max_elevation) }</strong><span>Min. · { meters(ride.min_elevation) }</span></div>
				<div>Dénivelé positif<strong>{ meters(ride.total_elevation_gain) }</strong><span>Négatif · { meters(ride.total_elevation_loss) }</span></div>
				<div>Vitesse moyenne<strong>{ speed(ride.avg_speed) }</strong><span>Pointe · { speed(ride.max_speed) }</span></div>
			</div>
			<TrackMap file={ride.file} loading={false}/>
			<Debrief key={id} id={ride.id}/>
		</div>
	);
}
