import { Activity } from "./activities";
import { Link } from "react-router-dom";
import {
	useState, useRef, useEffect,
} from "preact/hooks";
import { toast } from "react-toastify";
import type { TEventDetail } from "../types/TEventDetail";
import { Button } from "../components/Button/Button";
import { download } from "./shared";
import {
	readLine, trackFile,
} from "./routePlan";

export function RouteActions({
	query, activity,
}: {
	query: string;
	activity?: Activity
}) {
	return (
		<div className="hb-row text-sm">
			{ Object.entries({
				replay: "Relecture 3D",
				roadbook: "Roadbook",
				weather: "Météo",
				conditions: "Conditions",
				...activity && activity !== "moto" ? { supplies: "Ravitaillement" } : { fuel: "Carburant" },
			}).map(([id, label]) =>
				<Link className="ui-trigger px-3 py-2 text-teal font-semibold" key={id} to={`/${ id }?${ query}`}>
					{ label }
				</Link>) }
		</div>
	);
}
export function DownloadStages({ detail }: { detail: TEventDetail }) {
	const [busy, wait] = useState(false);
	const ctl = useRef<AbortController | null>(null);
	useEffect(() => () => ctl.current?.abort(), []);
	const steps = detail.journey_steps;
	if (!steps.length || steps.some(s => !s.journey.file)) { return null; }
	async function save() {
		if (busy) { return; }
		wait(true);
		const controller = new AbortController();
		ctl.current = controller;
		try {
			const tracks = [];
			for (const step of steps) {
				const line = await readLine(step, controller.signal);
				tracks.push({
					name: step.name || step.journey.name,
					points: line.points,
				});
			}
			if (!controller.signal.aborted) {
				download(
					new Blob([trackFile(tracks)], { type: "application/gpx+xml" }),
					`sortie-${ detail.event.id }.gpx`,
				);
			}
		} catch {
			if (!controller.signal.aborted) { toast.error("Étape inaccessible. Export annulé pour éviter un fichier incomplet."); }
		} finally {
			if (!controller.signal.aborted) { wait(false); }
		}
	}
	return (
		<Button tone="secondary" loading={busy} onClick={save}>
			Télécharger l’itinéraire GPX
		</Button>
	);
}
