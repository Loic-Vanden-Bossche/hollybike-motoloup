import { useState } from "preact/hooks";
import { toast } from "react-toastify";
import { Button } from "../components/Button/Button.tsx";
import {
	api, useApi,
} from "../utils/useApi.ts";
import { useEventDecision } from "./EventDecision.tsx";

interface Request {
	id: number,
	name: string,
	pilot?: string,
	deadline?: number,
	position: number,
	priority: boolean
}

interface Capacity {
	manager: boolean,
	registered: number,
	motorcycles: number,
	held: number,
	heldBikes: number,
	waiting: number,
	people?: number,
	bikes?: number,
	minutes: number,
	start: number,
	version: number,
	queue: Request[]
}

export function EventWaitlist({
	id, refresh,
}: {
	id: number,
	refresh: boolean
}) {
	const path = `/events/${id}/waitlist`;
	const [tick, reload] = useState(0);
	const [busy, setBusy] = useState(false);
	const {
		ask, dialog,
	} = useEventDecision();
	const {
		data, status,
	} = useApi<Capacity>(path, [
		id,
		refresh,
		tick,
	]);
	if (!data) {
		return status === 0 ? null : <Button tone={"secondary"} onClick={() => reload(t => t + 1)}>Réessayer la liste d’attente</Button>;
	}
	if (!data.manager) { return null; }
	async function save(body: Record<string, unknown>) {
		if (busy) { return; }
		setBusy(true);
		try {
			const result = await api<Capacity>(path, {
				method: "POST",
				body,
			});
			if (result.status === 200) { toast.success("Inscriptions mises à jour"); } else { toast.error(result.message ?? "Modification impossible. Actualisez la liste."); }
		} catch { toast.error("Connexion interrompue. Vérifiez la liste avant de réessayer."); } finally {
			reload(t => t + 1);
			setBusy(false);
		}
	}
	async function remove(row: Request) {
		if (await ask({
			title: `Retirer ${row.name} de la liste ?`,
			description: "Sa place éventuelle sera proposée à la prochaine personne compatible.",
			action: "Retirer",
			danger: true,
		})) {
			await save({
				action: "remove",
				request: row.id,
			});
		}
	}
	return (
		<details className={"rounded-2xl border border-surface-2 mb-4"}>
			<summary className={"p-4 font-semibold cursor-pointer"}>
				Capacité et liste d’attente · { data.waiting } en attente
			</summary>
			<div className={"grid gap-4 px-4 pb-4"}>
				<div className={"flex items-center flex-wrap gap-3 text-teal font-semibold"}>
					<span>{ data.registered }{ data.people && ` / ${data.people}` } inscrits</span>
					<span>{ data.motorcycles }{ data.bikes && ` / ${data.bikes}` } motos</span>
					<Button tone={"secondary"} disabled={busy} onClick={() => reload(t => t + 1)}>Actualiser</Button>
				</div>
				{ data.held > 0 && <p className={"text-sm"}>En attente de confirmation · { data.held } pers. · { data.heldBikes } { data.heldBikes > 1 ? "motos" : "moto" }</p> }
				<form
					key={data.version}
					className={"grid gap-3"}
					onSubmit={(e) => {
						e.preventDefault();
						const fields = new FormData(e.currentTarget);
						void save({
							action: "limits",
							version: data.version,
							people: fields.get("people") ? Number(fields.get("people")) : null,
							bikes: fields.get("bikes") ? Number(fields.get("bikes")) : null,
							minutes: Number(fields.get("minutes")),
						});
					}}
				>
					<div className={"grid gap-3 sm:grid-cols-3"}>
						{ ([
							["people", "Personnes maximum"],
							["bikes", "Motos maximum"],
							["minutes", "Délai de réponse (min)"],
						] as const).map(([field, label]) =>
							<label key={field} className={"grid min-w-0 gap-1 text-sm font-medium"}>
								{ label }
								<input
									name={field} type={"number"} required={field === "minutes"}
									min={field === "minutes" ? 5 : 1} max={field === "minutes" ? 1440 : 10000}
									defaultValue={data[field] ?? ""} placeholder={"Sans limite"}
									className={"min-w-0 rounded-xl border border-surface-2 bg-base px-3 py-2"}
								/>
							</label>) }
					</div>
					<p className={"text-sm text-subtext-0"}>Laissez une limite vide pour la désactiver. Les passagers ne prennent aucune moto supplémentaire. Les propositions expirent au plus tard au départ, avec un rappel avant la fin du délai.</p>
					<Button className={"justify-self-start"} type={"submit"} loading={busy}>Enregistrer les limites</Button>
				</form>
				{ data.queue.length > 0 && <p className={"text-sm text-subtext-0"}>Les places vont aux premières demandes compatibles. Donner la priorité conserve les propositions en cours.</p> }
				{ data.queue.map(row =>
					<div key={row.id} className={"flex flex-wrap gap-2 items-center border-t border-surface-2 pt-3"}>
						<div className={"flex-1 min-w-36 break-words"}>
							<strong>{ row.name }</strong> · { row.pilot ? `Avec ${row.pilot}` : "Pilote" }
							<p className={"text-sm text-teal"}>{ row.deadline ? `Réservée jusqu’au ${new Date(row.deadline).toLocaleString("fr-FR", {
								dateStyle: "short",
								timeStyle: "short",
							})}` : row.priority ? "Prioritaire" : `Rang ${row.position}` }
							</p>
						</div>
						{ (row.deadline ? row.deadline < data.start : !row.priority) &&
							<Button
								tone={"secondary"} disabled={busy}
								onClick={() => save({
									action: row.deadline ? "extend" : "first",
									request: row.id,
								})}
							>{ row.deadline ? "Prolonger" : "Donner la priorité" }
							</Button> }
						<Button tone={"danger"} disabled={busy} onClick={() => remove(row)}>Retirer</Button>
					</div>) }
			</div>
			{ dialog }
		</details>
	);
}
