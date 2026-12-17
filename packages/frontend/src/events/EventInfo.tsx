import { EventStatus } from "./EventStatus.tsx";
import { useState } from "preact/hooks";
import { useNavigate } from "react-router-dom";
import { toast } from "react-toastify";
import { Button } from "../components/Button/Button.tsx";
import { ButtonDanger } from "../components/Button/ButtonDanger.tsx";
import { Card } from "../components/Card/Card.tsx";
import { api } from "../utils/useApi.ts";
import { TEvent } from "../types/TEvent.ts";
import { TEventSummary } from "../types/TEventDetail.ts";
import { EEventStatus } from "../types/EEventStatus.ts";
import {
	cents, euros, instant, localMinute,
} from "./eventValues.ts";
import { useUnsavedEvent } from "./useUnsavedEvent.ts";

interface Props {
	event: TEvent,
	steps: number,
	editable: boolean,
	organizer: boolean,
	onSaved: (event: TEvent) => void,
	doReload: () => void
}

function fields(event: TEvent) {
	return {
		name: event.name,
		description: event.description ?? "",
		start: localMinute(event.start_date_time),
		end: localMinute(event.end_date_time),
		budget: event.budget == null ? "" : (event.budget / 100).toFixed(2),
	};
}

export function EventInfo({
	event, steps, editable, organizer, onSaved, doReload,
}: Props) {
	const navigate = useNavigate();
	const [draft, setDraft] = useState<ReturnType<typeof fields>>();
	const form = draft ?? fields(event);
	const dirty = JSON.stringify(form) !== JSON.stringify(fields(event));
	const allowLeave = useUnsavedEvent(dirty);
	const [busy, setBusy] = useState(false);
	const url = `/events/${event.id}`;
	const {
		Pending, Cancelled, Scheduled, Now,
	} = EEventStatus;
	const update = (key: keyof typeof form, value: string) => setDraft({
		...form,
		[key]: value,
	});

	async function submit(action: "save" | "schedule" | "finish" | "cancel" | "delete") {
		if (busy || !editable) { return; }
		const start = instant(form.start, event.start_date_time);
		const end = instant(form.end, event.end_date_time);
		const budget = cents(form.budget);
		const publishing = action === "schedule";
		if (publishing || action === "save") {
			if (!form.name.trim() || !start || form.end && (!end || end <= start)) {
				return toast.warn("Vérifiez le nom et les dates. La fin doit suivre le départ.");
			}
			if (form.budget && budget === undefined) { return toast.warn("Saisissez un montant positif avec deux décimales au maximum."); }
			if (publishing) {
				if (start.getTime() <= Date.now()) { return toast.warn("Choisissez une date de départ future avant de publier."); }
				const recap = [
					event.status === Cancelled ? "Republier et prévenir les inscrits ?" : "Enregistrer et publier ?",
					form.name,
					start.toLocaleString("fr-FR"),
					end?.toLocaleString("fr-FR") ?? "Fin non précisée",
					steps ? `${steps} étape${steps > 1 ? "s" : ""}` : "Aucun itinéraire",
					budget == null ? "Budget non renseigné" : euros(budget),
					form.description.trim() || "Description non renseignée",
				];
				if (!window.confirm(recap.join("\n"))) { return; }
			}
		}
		setBusy(true);
		try {
			if (action === "delete") {
				if (!window.confirm("Supprimer définitivement cette sortie ?")) { return; }
				const res = await api(url, { method: "DELETE" });
				if (res.status !== 200 && res.status !== 204) { return toast.error(res.message); }
				allowLeave();
				navigate("/events");
				return;
			}
			if (action === "finish" || action === "cancel") {
				const summary = await api<TEventSummary>(`${url}/summary`);
				if (!summary.data) { return toast.error("Impossible de vérifier les participations. Réessayez."); }
				const message = action === "finish" ?
					`Terminer la sortie ? ${summary.data.openRecordings} enregistrement(s) encore ouvert(s).` :
					`Annuler la sortie et prévenir les ${summary.data.participants} inscrit(s) ?`;
				if (!window.confirm(message)) { return; }
			}
			if (action === "save" || publishing && dirty) {
				const res = await api<TEvent>(url, {
					method: "PUT",
					body: {
						name: form.name.trim(),
						description: form.description.trim() || null,
						start_date: start,
						end_date: end ?? null,
						budget: budget ?? null,
					},
				});
				if (!res.data || res.status !== 200) { return toast.error(res.message ?? "Enregistrement impossible"); }
				onSaved(res.data);
				setDraft(undefined);
				if (!publishing) {
					doReload();
					return toast.success("Modifications enregistrées");
				}
			}
			const res = await api(`${url}/${action}`, { method: "PATCH" });
			if (res.status !== 200) { return toast.error(res.message ?? "Échec du changement de statut"); }
			doReload();
			toast.success(publishing ? "Sortie publiée" : action === "cancel" ? "Sortie annulée" : "Sortie terminée");
		} catch {
			toast.error("Connexion interrompue. Vérifiez le statut de la sortie avant de réessayer.");
		} finally {
			setBusy(false);
		}
	}

	const input = "ui-control w-full min-w-0 px-3 py-2.5";
	return (
		<Card>
			<h2 className={"text-xl font-bold mb-4"}>Sortie <EventStatus status={event.status}/></h2>
			<fieldset disabled={busy || !editable} className={"grid gap-4 sm:grid-cols-2 min-w-0"}>
				<label>Nom<input className={input} value={form.name} maxLength={100} onInput={e => update("name", e.currentTarget.value)}/></label>
				<label>Budget (€)<input className={input} inputMode={"decimal"} value={form.budget} onInput={e => update("budget", e.currentTarget.value)}/></label>
				<label>Départ<input className={input} disabled={event.status === Now} type={"datetime-local"} value={form.start} onInput={e => update("start", e.currentTarget.value)}/></label>
				<label>Fin<input className={input} disabled={event.status === Now} type={"datetime-local"} value={form.end} onInput={e => update("end", e.currentTarget.value)}/></label>
				<label className={"sm:col-span-2"}>Description<textarea className={input} maxLength={1000} value={form.description} onInput={e => update("description", e.currentTarget.value)}/></label>
				{ editable &&
					<div className={"sm:col-span-2 flex flex-wrap gap-3"}>
						<Button
							tone={organizer && [
								Pending,
								Cancelled,
								Now,
							].includes(event.status) ? "secondary" : "primary"} disabled={!dirty} onClick={() => submit("save")}
						>Enregistrer
						</Button>
						{ organizer && (event.status === Pending || event.status === Cancelled) &&
							<Button onClick={() => submit("schedule")}>{ event.status === Cancelled ? "Enregistrer et republier" : "Enregistrer et publier" }</Button> }
						{ organizer && event.status === Scheduled && <ButtonDanger disabled={dirty} onClick={() => submit("cancel")}>Annuler la sortie</ButtonDanger> }
						{ organizer && event.status === Now && <Button disabled={dirty} onClick={() => submit("finish")}>Terminer la sortie</Button> }
						{ event.status !== Now && <ButtonDanger onClick={() => submit("delete")}>Supprimer</ButtonDanger> }
					</div> }
			</fieldset>
		</Card>
	);
}
