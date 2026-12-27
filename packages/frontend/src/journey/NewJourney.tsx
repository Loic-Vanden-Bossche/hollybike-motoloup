/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { Card } from "../components/Card/Card.tsx";
import { Input } from "../components/Input/Input.tsx";
import { useState } from "preact/hooks";
import { useTargetAssociation } from "../associations/useTargetAssociation";
import { FileInput } from "../components/Input/FileInput.tsx";
import {
	api, apiRaw,
} from "../utils/useApi.ts";
import { TJourney } from "../types/TJourney.ts";
import { Button } from "../components/Button/Button.tsx";
import { useNavigate } from "react-router-dom";
import { toast } from "react-toastify";

export function NewJourney() {
	const target = useTargetAssociation();
	const navigate = useNavigate();
	const [name, setName] = useState("");
	const [journeyFile, setJourneyFile] = useState<File | null>(null);
	const [pendingId, setPendingId] = useState<number>();
	const [loading, setLoading] = useState(false);

	async function createJourney() {
		if (loading || !target.ready || !name.trim() || !journeyFile) { return; }
		setLoading(true);
		try {
			// Creation and file upload are separate requests. Reuse the journey on retry.
			let id = pendingId;
			if (id === undefined) {
				const result = await api<TJourney>("/journeys", {
					method: "POST",
					body: {
						name: name.trim(),
						association: target.association,
					},
				});
				if (result.status !== 201 || !result.data) {
					toast.error(result.message ?? "Impossible de créer le trajet.");
					return;
				}
				({ id } = result.data);
				setPendingId(id);
			}
			const body = new FormData();
			body.append("file", journeyFile);
			const upload = await apiRaw(`/journeys/${id}/file`, undefined, {
				method: "POST",
				body,
			});
			if (upload.status === 200) {
				toast.success("Trajet créé");
				navigate("/journeys");
			} else {
				if (upload.status === 404) { setPendingId(undefined); }
				toast.error(upload.message ?? "Impossible d’importer le tracé.");
			}
		} finally {
			setLoading(false);
		}
	}

	return (
		<div className={"flex flex-col gap-6"}>

			<Card className={"ride-form grid grid-cols-1 sm:grid-cols-2 items-center gap-4"}>
				<div className={"sm:col-span-2"}>
					<span className={"ride-kicker"}>Bibliothèque</span>
					<h2 className={"mt-1 text-xl font-bold"}>Importer un trajet</h2>
					<p className={"text-sm text-subtext-1 mt-1"}>Choisissez un fichier GPX ou GeoJSON pour retrouver le tracé dans vos sorties.</p>
				</div>
				<fieldset disabled={loading || pendingId !== undefined} className="contents">
					<label for="journey-name" className="text-sm font-medium text-subtext-1">Nom</label>
					<Input id="journey-name" value={name} onInput={e => setName(e.currentTarget.value)} placeholder="Nom"/>
					{ target.field }
				</fieldset>
				<fieldset disabled={loading} className="contents">
					<label for="journey-file" className="text-sm font-medium text-subtext-1">Fichier</label>
					<FileInput id="journey-file" placeholder="Choisir le tracé" accept=".geojson,.gpx" value={journeyFile} setValue={setJourneyFile}/>
				</fieldset>
				{ pendingId !== undefined && !loading &&
					<p className="sm:col-span-2 text-subtext-1 text-sm" role="status">Le trajet est créé. Vérifiez le fichier et réessayez l’import du tracé.</p> }
				<Button
					disabled={!name.trim() || !target.ready || !journeyFile}
					loading={loading}
					className={"sm:col-span-2 sm:justify-self-end"}
					onClick={createJourney}
				>
					{ pendingId === undefined ? "Créer" : "Réessayer l’import" }
				</Button>
			</Card>
		</div>
	);
}
