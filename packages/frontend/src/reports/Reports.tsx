import { useState } from "preact/hooks";
import { Link } from "react-router-dom";
import { toast } from "react-toastify";
import { Card } from "../components/Card/Card.tsx";
import { Button } from "../components/Button/Button.tsx";
import { ButtonDanger } from "../components/Button/ButtonDanger.tsx";
import {
	api, useApi,
} from "../utils/useApi.ts";

const reasons = {
	harassment: "Harcèlement ou intimidation",
	inappropriate: "Contenu violent, haineux ou sexuel",
	privacy: "Atteinte à la vie privée",
	spam: "Spam ou fraude",
	other: "Autre abus",
};

interface Report {
	id: number,
	kind: "user" | "event" | "photo",
	target: number,
	reason: keyof typeof reasons,
	preview?: string
}

export function Reports() {
	const [reload, setReload] = useState(0);
	const [pending, setPending] = useState<number>();
	const reports = useApi<Report[]>("/reports", [reload]);

	async function resolve(id: number, removePhoto = false) {
		if (removePhoto && !confirm("Supprimer définitivement la photo et clôturer les signalements associés ?")) {
			return;
		}
		setPending(id);
		const result = await api(`/reports/${id}${removePhoto ? "/photo" : ""}`, { method: "DELETE" });
		setPending(undefined);
		if (result.status !== 204) {
			toast.error("Impossible de traiter le signalement.");
		}
		setReload(value => value + 1);
	}

	return (
		<div className="space-y-4">
			<h1 className="text-xl font-semibold">Signalements de mon association</h1>
			<Button onClick={() => setReload(value => value + 1)}>Actualiser</Button>
			{ reports.status === 0 && <p>Chargement…</p> }
			{ reports.status !== 0 && reports.status !== 200 && <p>Impossible de charger les signalements.</p> }
			{ reports.data?.length === 0 && <p>Aucun signalement en attente.</p> }
			{ reports.data?.map(item =>
				<Card key={item.id} className="space-y-3">
					<h2 className="font-semibold">{ reasons[item.reason] }</h2>
					{ item.kind === "photo" ?
						<p>{ item.preview ? <a href={item.preview} target="_blank" rel="noreferrer" className="text-blue underline">Voir la photo signalée</a> : "Photo déjà supprimée" }</p> :
						<Link to={`/${item.kind === "user" ? "users" : "events"}/${item.target}`} className="text-blue underline">
							{ item.kind === "user" ? "Examiner le profil" : "Examiner l’événement" }
						</Link> }
					<div className="flex flex-wrap gap-3">
						<Button onClick={() => resolve(item.id)} disabled={pending !== undefined}>Clôturer</Button>
						{ item.preview && <ButtonDanger onClick={() => resolve(item.id, true)} disabled={pending !== undefined}>Supprimer la photo</ButtonDanger> }
					</div>
				</Card>) }
		</div>
	);
}
