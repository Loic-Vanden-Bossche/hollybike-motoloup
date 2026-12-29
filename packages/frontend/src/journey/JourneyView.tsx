import { FitDownload } from "../season/FitDownload";
import { RouteActions } from "../club/RouteActions";
import { Feedback } from "../club/shared";
import {
	Navigate, useNavigate, useParams,
} from "react-router-dom";
import { ArrowLeft } from "lucide-preact";
import { useReload } from "../utils/useReload";
import { useApi } from "../utils/useApi.ts";
import { TJourney } from "../types/TJourney.ts";
import { Button } from "../components/Button/Button.tsx";
import { TrackMap } from "./TrackMap.tsx";

export function JourneyView() {
	const { id } = useParams();
	const valid = id !== undefined && /^[0-9]+$/.test(id);
	const {
		reload, doReload,
	} = useReload();
	const journey = useApi<TJourney>(`/journeys/${id}`, [reload], { if: valid });
	const navigate = useNavigate();

	if (!valid || journey.status === 404 || journey.status === 400) {
		return <Navigate to="/not-found" replace/>;
	}
	return (
		<div className={"grow flex flex-col gap-4"}>
			<div className={"flex items-center flex-wrap gap-4"}>
				<Button tone={"secondary"} onClick={() => window.history.state?.idx > 0 ? navigate(-1) : navigate("/journeys", { replace: true })}>
					<ArrowLeft size={16}/>Retour
				</Button>
				<h2 className={"text-xl break-words min-w-0"}>{ journey.data?.name }</h2>
			</div>
			{ journey.data?.file && <div className="hb-row"><FitDownload course={journey.data.id}/><small>Copiez le fichier sur votre compteur ou ouvrez-le dans son application.</small></div> }
			{ journey.data?.file && <RouteActions query={`journey=${journey.data.id}`}/> }
			{ journey.data ?
				<TrackMap file={journey.data.file} loading={false}/> :
				<Feedback status={journey.status} retry={doReload}/> }
		</div>
	);
}
