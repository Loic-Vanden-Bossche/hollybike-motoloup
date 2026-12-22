import { RouteActions } from "../club/RouteActions";
import {
	useNavigate, useParams,
} from "react-router-dom";
import { ArrowLeft } from "lucide-preact";
import { useEffect } from "preact/hooks";
import { useApi } from "../utils/useApi.ts";
import { TJourney } from "../types/TJourney.ts";
import { Button } from "../components/Button/Button.tsx";
import { TrackMap } from "./TrackMap.tsx";

export function JourneyView() {
	const { id } = useParams();
	const valid = id !== undefined && /^[0-9]+$/.test(id);
	const journey = useApi<TJourney>(`/journeys/${id}`, undefined, { if: valid });
	const navigate = useNavigate();
	const missing = !valid || journey.status === 404 || journey.status === 400;

	useEffect(() => {
		if (missing) { navigate("/not-found", { replace: true }); }
	}, [missing, navigate]);

	if (missing) { return null; }
	return (
		<div className={"grow flex flex-col gap-4"}>
			<div className={"flex items-center flex-wrap gap-4"}>
				<Button tone={"secondary"} onClick={() => navigate(-1)}><ArrowLeft size={16}/>Retour</Button>
				<h2 className={"text-xl break-words min-w-0"}>{ journey.data?.name }</h2>
			</div>
			{ journey.data?.file && <RouteActions query={`journey=${journey.data.id}`}/> }
			<TrackMap file={journey.data?.file} loading={journey.status === 0}/>
		</div>
	);
}
