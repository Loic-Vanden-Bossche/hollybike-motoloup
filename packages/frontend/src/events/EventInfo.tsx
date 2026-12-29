import {
	activityOf, practices,
} from "../club/activities";
import { EventPractice } from "../club/PracticePicker";
import { EventStatus } from "./EventStatus.tsx";
import { useState } from "preact/hooks";
import { useNavigate } from "react-router-dom";
import { toast } from "react-toastify";
import { Button } from "../components/Button/Button.tsx";
import { ButtonDanger } from "../components/Button/ButtonDanger.tsx";
import { Card } from "../components/Card/Card.tsx";
import { api } from "../utils/useApi.ts";
import { TEvent } from "../types/TEvent.ts";
import { useEventDecision } from "./EventDecision.tsx";
import {
	EventSchedule, Pauses, schedule, useStages,
} from "./EventSchedule.tsx";
import {
	TEventDetail, TEventSummary,
} from "../types/TEventDetail.ts";
import { EEventStatus } from "../types/EEventStatus.ts";
import {
	cents, euros, instant, localMinute, mergeEventFields, effectiveFinish,
} from "./eventValues.ts";
import { useUnsavedEvent } from "./useUnsavedEvent.ts";

interface Props {
	event: TEvent,
	steps: TEventDetail["journey_steps"],
	participants: number,
	editable: boolean,
	organizer: boolean,
	onSaved: (event: TEvent) => void,
	onClosing: (closing: boolean) => void,
	doReload: () => void
}

function fields(event: TEvent) {
	return {
		name: event.name,
		activity: activityOf(event.activity),
		sectionId: String(event.sectionId ?? 0),
		description: event.description ?? "",
		start: localMinute(event.start_date_time),
		end: localMinute(event.end_date_time),
		budget: event.budget == null ? "" : (event.budget / 100).toFixed(2),
	};
}

export function EventInfo({
	event, steps, participants, editable, organizer, onSaved, onClosing, doReload,
}: Props) {
	const navigate = useNavigate();
	const [draft, setDraft] = useState<{
		original: ReturnType<typeof fields>;
		values: ReturnType<typeof fields>
	}>();
	const latest = fields(event);
	const {
		form, conflicts,
	} = draft ? mergeEventFields(draft.original, draft.values, latest) : {
		form: latest,
		conflicts: [],
	};
	const {
		ask, dialog,
	} = useEventDecision();
	const stages = useStages(steps);
	const [pauses, setPauses] = useState<Pauses>({});
	const [pauseRevision, setPauseRevision] = useState<number>();
	const stalePauses = pauseRevision != null && pauseRevision !== event.update_date_time.getTime();
	const conflict = stalePauses || conflicts.length > 0;
	const dirty = Object.keys(pauses).length > 0 || JSON.stringify(form) !== JSON.stringify(latest);
	const {
		allowLeave, leaveDialog,
	} = useUnsavedEvent(dirty);
	const departure = instant(form.start, event.start_date_time);
	const validPauses = Object.values(pauses).flat().every(v => Number.isInteger(v) && v >= 0 && v <= 360);
	const rows = departure && stages ? schedule(stages, departure, pauses) : [];
	const delta = departure ? Math.round((departure.getTime() - event.start_date_time.getTime()) / 60000) : 0;
	const count = (n: number) => n + (n > 1 ? " inscrits" : " inscrit");
	const date = (d: Date) => d.toLocaleString("fr-FR", {
		dateStyle: "medium",
		timeStyle: "short",
	});
	const shift = delta ? `${(delta > 0 ? "+" : "−") + Math.abs(delta) } min · ${count(participants)}` : "";
	const [busy, setBusy] = useState(false);
	const url = `/events/${event.id}`;
	const {
		Pending, Cancelled, Scheduled, Now,
	} = EEventStatus;
	const update = (key: keyof typeof form, value: string) => {
		setDraft({
			original: draft?.original ?? latest,
			values: {
				...draft?.values ?? latest,
				[key]: value,
			},
		});
	};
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
			if (!validPauses) { return toast.warn("Chaque pause doit durer de 0 à 360 minutes."); }
			if (publishing && start.getTime() <= Date.now()) { return toast.warn("Choisissez une date de départ future avant de publier."); }
			if (publishing || delta !== 0 || Object.keys(pauses).length) {
				if (!await ask({
					title: publishing ? "Publier cette sortie ?" : "Confirmer le programme ?",
					action: publishing ? "Confirmer la publication" : "Confirmer le programme",
					description:
						<>
							<span className={"ride-kicker"}>Aperçu participant</span>
							<h3 className={"text-xl font-bold"}>{ form.name }</h3>
							<p>{ date(start) } → { date(effectiveFinish(start, end)) }{ !end && " · 4 h par défaut" }</p>
							{ shift && <p className={"text-teal font-semibold"}>{ shift }</p> }
							<p>{ practices[form.activity] } · { form.description.trim() }</p>
							{ steps.length ? <EventSchedule rows={rows}/> : <p>Aucun itinéraire</p> }
							<hr/>
							<p className={"text-sm"}>Organisation · { count(participants) } · { budget == null ? "Budget non renseigné" : euros(budget) }</p>
						</>,
				})) { return; }
			}
		}
		setBusy(true);
		try {
			if (action === "delete") {
				if (!await ask({
					title: "Supprimer définitivement cette sortie ?",
					action: "Supprimer la sortie",
					danger: true,
					description: event.name,
				})) { return; }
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
					`Annuler la sortie et prévenir les ${count(summary.data.participants)} ?`;
				if (!await ask({
					title: action === "finish" ? "Clôturer la sortie pour tous ?" : "Annuler la sortie ?",
					action: action === "finish" ? "Clôturer pour tous" : "Confirmer l’annulation",
					description: message,
					danger: true,
				})) { return; }
			}
			if (action === "save" || publishing) {
				const res = await api<TEvent>(url, {
					method: "PUT",
					body: {
						publish: publishing,
						activity: form.activity,
						sectionId: Number(form.sectionId),
						revision: event.update_date_time.getTime(),
						pauses,
						name: form.name.trim(),
						description: form.description.trim() || null,
						start_date: start,
						end_date: end ?? null,
						budget: budget ?? null,
					},
				});
				if (!res.data || res.status !== 200) {
					if (res.status === 400 || res.status === 409) { doReload(); }
					return toast.error(res.message ?? "Enregistrement impossible");
				}
				onSaved(res.data);
				setDraft(undefined);
				setPauses({});
				setPauseRevision(undefined);
				doReload();
				return toast.success(publishing ? "Sortie publiée" : "Modifications enregistrées");
			}
			// Stop in-flight group reads before the server revokes access.
			onClosing(true);
			const res = await api(`${url}/${action}`, { method: "PATCH" });
			if (res.status !== 200) {
				onClosing(false);
				return toast.error(res.message ?? "Échec du changement de statut");
			}
			doReload();
			toast.success(action === "cancel" ? "Sortie annulée" : "Sortie terminée");
		} catch {
			onClosing(false);
			toast.error("Connexion interrompue. Vérifiez le statut de la sortie avant de réessayer.");
		} finally {
			setBusy(false);
		}
	}

	const input = "ui-control w-full min-w-0 px-3 py-2.5";
	return (
		<Card>
			{ dialog }
			{ leaveDialog }
			<h2 className={"text-xl font-bold mb-4"}>Sortie <EventStatus status={event.status}/></h2>
			{ conflict &&
				<div className="hb-stack mb-4" role="alert">
					<p>La sortie a changé depuis votre saisie.</p>
					{ conflicts.map(key =>
						<p key={key}>Valeur enregistrée · {{
							name: "Nom",
							activity: "Pratique",
							sectionId: "Section",
							description: "Description",
							budget: "Budget",
							start: "Départ",
							end: "Fin",
						}[key]} · { latest[key] || "Non renseigné" }
						</p>) }
					{ stalePauses && <p>Vérifiez à nouveau les pauses du programme actualisé.</p> }
					<div className="hb-row">
						<Button
							tone="secondary" onClick={() => {
								setDraft(undefined); setPauses({}); setPauseRevision(undefined);
							}}
						>Reprendre la version enregistrée
						</Button>
						<Button
							onClick={() => {
								if (stalePauses) { setPauses({}); setPauseRevision(undefined); }
								setDraft({
									original: latest,
									values: form,
								});
							}}
						>{ stalePauses ? "Garder ma saisie et réinitialiser les pauses" : "Garder ma saisie" }
						</Button>
					</div>
				</div> }
			<fieldset disabled={busy || !editable} className={"grid gap-4 sm:grid-cols-2 min-w-0"}>
				<EventPractice
					club={event.association.id} activity={form.activity} sectionId={Number(form.sectionId)} onChange={choice => setDraft({
						original: draft?.original ?? latest,
						values: {
							...form,
							activity: choice.activity,
							sectionId: String(choice.sectionId),
						},
					})}
				/>
				<label>Nom<input className={input} value={form.name} maxLength={100} onInput={e => update("name", e.currentTarget.value)}/></label>
				<label>Budget (€)<input className={input} inputMode={"decimal"} value={form.budget} onInput={e => update("budget", e.currentTarget.value)}/></label>
				<label>Départ<input className={input} disabled={event.status === Now} type={"datetime-local"} value={form.start} onInput={e => update("start", e.currentTarget.value)}/></label>
				<label>Fin<input className={input} disabled={event.status === Now} type={"datetime-local"} value={form.end} onInput={e => update("end", e.currentTarget.value)}/></label>
				{ departure && !form.end && event.status !== EEventStatus.Finished &&
					<p className="sm:col-span-2 text-sm text-subtext-0" role="status">
						Fin prévue le { date(effectiveFinish(departure)) } · 4 h après le départ par défaut.
					</p> }
				{ organizer && event.status === Now &&
					<p className="sm:col-span-2 text-sm text-subtext-0">Pour prolonger la sortie, ouvrez Groupe puis Horaires dans Participants.</p> }
				<label className={"sm:col-span-2"}>Description<textarea className={input} maxLength={1000} value={form.description} onInput={e => update("description", e.currentTarget.value)}/></label>
				{ steps.length > 0 &&
					<div className={"sm:col-span-2 grid gap-2 min-w-0"}>
						<h3 className={"font-semibold"}>Programme de la sortie</h3>
						{ shift && <p role={"status"} className={"text-sm text-teal"}>Départ { shift } · pauses conservées</p> }
						{ !stages && <p role={"status"}>Lecture du parcours…</p> }
						{ !validPauses && <p role={"alert"}>Indiquez une durée de 0 à 360 minutes.</p> }
						<EventSchedule
							rows={rows} change={editable && event.status !== Now && event.status !== EEventStatus.Finished ?
								(id, values) => {
									setPauseRevision(old => old ?? event.update_date_time.getTime()); setPauses(old => ({
										...old,
										[id]: values,
									}));
								} : undefined}
						/>
					</div> }
				{ editable &&
					<div className={"sm:col-span-2 flex flex-wrap gap-3"}>
						<Button
							tone={organizer && [
								Pending,
								Cancelled,
								Now,
							].includes(event.status) ? "secondary" : "primary"} disabled={!dirty || conflict || !validPauses || !stages} onClick={() => submit("save")}
						>Enregistrer
						</Button>
						{ organizer && (event.status === Pending || event.status === Cancelled) &&
							<Button disabled={conflict || !validPauses || !stages} onClick={() => submit("schedule")}>{ event.status === Cancelled ? "Enregistrer et republier" : "Enregistrer et publier" }</Button> }
						{ organizer && event.status === Scheduled && <ButtonDanger disabled={dirty} onClick={() => submit("cancel")}>Annuler la sortie</ButtonDanger> }
						{ organizer && event.status === Now && <Button disabled={dirty} onClick={() => submit("finish")}>Clôturer la sortie pour tous</Button> }
						{ event.status !== Now && <ButtonDanger onClick={() => submit("delete")}>Supprimer</ButtonDanger> }
					</div> }
			</fieldset>
		</Card>
	);
}
