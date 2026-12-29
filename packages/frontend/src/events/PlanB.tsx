import {
	useEffect, useState,
} from "preact/hooks";
import {
	Download, MapPin,
} from "lucide-preact";
import {
	activityOf, practices,
} from "../club/activities";
import { toast } from "react-toastify";
import type { BoardProps } from "./board";
import { useEventDecision } from "./EventDecision";
import { Button } from "../components/Button/Button";
import { useApi } from "../utils/useApi";
import {
	download, Feedback, Field,
} from "../club/shared";
import {
	readLine, trackFile,
} from "../club/routePlan";
import { TrackMap } from "../journey/TrackMap";
import type { TEventDetail } from "../types/TEventDetail";
import type { TJourney } from "../types/TJourney";
import type { TList } from "../types/TList";
import {
	compareTracks, distance, duration, Plan, planStates, PlanTrack, roadbookTrack, validTrack,
} from "./alternative";

type Props = BoardProps & { event: number };

export function PlanB(props: Props) {
	const [step, select] = useState<number>();
	const {
		steps, plans,
	} = props.data;
	if (!steps.length) { return <p>Aucune étape prévue pour cette sortie.</p>; }
	const target = steps.find(s => s.id === step) ??
		steps.find(s => plans.some(p => p.step === s.id && p.state === "published")) ??
		steps.find(s => plans.some(p => p.step === s.id && p.state === "prepared")) ?? steps[0];
	const plan = plans.find(p => p.step === target.id);
	return (
		<>
			<Field name="Étape concernée">
				<select value={target.id} onChange={e => select(Number(e.currentTarget.value))}>
					{ steps.map((s, i) => {
						const p = plans.find(item => item.step === s.id);
						return <option key={s.id} value={s.id}>{ i + 1 }. { s.name }{ p && ` · ${planStates[p.state]}` }</option>;
					}) }
				</select>
			</Field>
			<PlanVersion key={`${target.id}-${plan?.version ?? 0}-${plan?.state}`} {...props} step={target.id} plan={plan}/>
		</>
	);
}

function PlanVersion(props: Props & {
	step: number;
	plan?: Plan;
}) {
	const {
		event, step, plan, data, me, busy, send,
	} = props;
	const [attempt, retry] = useState(0);
	const [preparing, prepare] = useState(false);
	const [stopped, setStopped] = useState(false);
	const {
		ask, dialog,
	} = useEventDecision();
	const available = !!plan && plan.state !== "withdrawn";
	const {
		data: track, status,
	} = useApi<PlanTrack>(`/events/${event}/group/board/plan/${step}/${plan?.version}`, [attempt], {
		if: available,
		parseDates: false,
	});
	const ready = track && validTrack(track);
	useEffect(() => {
		const reset = () => { if (document.hidden) { setStopped(false); } };
		document.addEventListener("visibilitychange", reset);
		return () => document.removeEventListener("visibilitychange", reset);
	}, []);
	const waiting = data.group.members.filter(m => !plan?.confirmed.includes(m.id));
	const update = async (action: "publishPlan" | "withdrawPlan" | "confirmPlan") => {
		if (!stopped || !plan) { return; }
		const question = {
			publishPlan: {
				title: "Publier le plan B ?",
				description: "Les inscrits pourront choisir cette variante à l’arrêt. Le tracé d’origine reste disponible.",
				action: "Publier",
			},
			withdrawPlan: {
				title: "Retirer le plan B ?",
				description: "Cette variante et ses confirmations seront retirées. Les copies GPX déjà téléchargées resteront sur les appareils.",
				action: "Retirer",
				danger: true,
			},
			confirmPlan: {
				title: `Choisir la version ${plan.version} ?`,
				description: `Votre choix sera visible par le groupe. Rendez-vous · ${plan.meeting}. Le guidage sur votre téléphone ne changera pas automatiquement.`,
				action: "Confirmer mon choix",
			},
		};
		if (await ask(question[action]) && await send({
			action,
			step,
			version: plan.version,
		})) { toast.success("Plan B mis à jour"); }
	};
	return (
		<>
			{ dialog }
			{ available ?
				<div className="hb-list">
					<div className="hb-between">
						<span className="hb-chip">{ planStates[plan.state] } · Version { plan.version }</span>
						<strong><MapPin size={16} className="inline"/> { plan.meeting }</strong>
					</div>
					<Comparison {...plan}/>
					{ ready ?
						<>
							<Route track={track}/>
							<Button
								tone="secondary"
								onClick={() => download(
									new Blob([
										trackFile([
											{
												name: `Plan B · ${plan.meeting}`,
												points: track.points,
											},
										]),
									], { type: "application/gpx+xml" }),
									`plan-b-${event}-${step}-v${plan.version}.gpx`,
								)}
							>
								<Download size={16}/>Télécharger le GPX
							</Button>
						</> :
						<Feedback status={status} retry={() => retry(n => n + 1)}/> }
				</div> :
				<p>{ plan ? "Cette variante a été retirée. Suivez le parcours initial." : "Aucun plan B pour cette étape." }</p> }
			{ plan?.state === "published" &&
				<details>
					<summary>Choix confirmés · { data.group.members.length - waiting.length }/{ data.group.members.length }</summary>
					{ data.group.members.map(m =>
						<p key={m.id}>{ m.name } · { plan.confirmed.includes(m.id) ? `Version ${plan.version}` : "Sans réponse" }</p>) }
				</details> }
			{ (me.organizer || plan?.state === "published" && !plan.confirmed.includes(me.id)) &&
				<label className="flex items-center min-h-11 font-semibold">
					<input type="checkbox" checked={stopped} onChange={() => setStopped(!stopped)}/>Je suis à l’arrêt
				</label> }
			<div className="hb-row">
				{ plan?.state === "published" && (plan.confirmed.includes(me.id) ?
					<strong className="text-teal">Version { plan.version } confirmée</strong> :
					<Button disabled={!stopped || !ready || busy} onClick={() => update("confirmPlan")}>Choisir ce plan B</Button>) }
				{ me.organizer && plan?.state === "prepared" &&
					<Button disabled={!stopped || !ready || busy} onClick={() => update("publishPlan")}>Publier le plan B</Button> }
				{ me.organizer && available &&
					<Button disabled={!stopped || busy} tone="secondary" onClick={() => update("withdrawPlan")}>Retirer le plan B</Button> }
				{ me.organizer && !preparing &&
					<Button disabled={!stopped || busy} tone="secondary" onClick={() => prepare(true)}>Préparer une variante</Button> }
			</div>
			{ preparing && me.organizer &&
				<Prepare {...props} stopped={stopped} close={() => prepare(false)}/> }
		</>
	);
}

function Comparison({
	extraMeters, extraSeconds, pauses,
}: Pick<Plan, "extraMeters" | "extraSeconds" | "pauses">) {
	return (
		<p className="tabular-nums">
			Écart avec l’étape initiale · { extraMeters > 0 && "+" }{ distance(extraMeters) } · { extraSeconds > 0 && "+" }
			{ duration(extraSeconds) } · { pauses } pause{ pauses > 1 && "s" } sur la variante
		</p>
	);
}

function Route({ track }: { track: PlanTrack }) {
	const [file, show] = useState<string>();
	useEffect(() => {
		const url = URL.createObjectURL(new Blob([
			JSON.stringify({
				type: "LineString",
				coordinates: track.points.map(([lon, lat]) => [lon, lat]),
			}),
		], { type: "application/geo+json" }));
		show(url);
		return () => URL.revokeObjectURL(url);
	}, [track]);
	const end = track.schedule[track.schedule.length - 1];
	return (
		<>
			<TrackMap file={file} loading={!file}/>
			<strong>{ distance(track.points[track.points.length - 1][2]) }{ end && ` · ${duration(end.departure)} avec les pauses` }</strong>
			{ end &&
				<details>
					<summary>Parcours et pauses</summary>
					{ track.schedule.map((stop, i) =>
						<p key={i}>
							{ distance(stop.meters) } · { stop.name || `Passage ${i+1}` }{ stop.pause > 0 && ` · Pause ${stop.pause} min` }
						</p>) }
				</details> }
		</>
	);
}

function Prepare({
	event, step, plan, send, close, busy, stopped,
}: Props & {
	step: number;
	plan?: Plan;
	close: () => void;
	stopped: boolean;
}) {
	const [attempt, retry] = useState(0);
	const [meeting, enter] = useState("");
	const [journey, select] = useState<number>();
	const [size, increase] = useState(50);
	const [draft, setDraft] = useState<ReturnType<typeof compareTracks>>();
	const [error, fail] = useState(false);
	const {
		ask, dialog,
	} = useEventDecision();
	const details = useApi<TEventDetail>(`/events/${event}/details`, [attempt]);
	const original = details.data?.journey_steps.find(s => s.id === step);
	const club = details.data?.event.association.id;
	const library = useApi<TList<TJourney>>(`/journeys?id_association=eq:${club}&per_page=${size}`, [attempt], { if: !!club });
	const available = library.data?.data.filter(j => j.file && j.id !== original?.journey_id) ?? [];
	const candidate = available.find(j => j.id === journey);
	useEffect(() => {
		setDraft(undefined);
		fail(false);
		if (!original || !candidate) { return; }
		const controller = new AbortController();
		const { signal } = controller;
		const timeout = setTimeout(() => controller.abort(), 20000);
		let active = true;
		Promise.all([
			readLine(original, signal),
			readLine({
				...original,
				journey: candidate,
			}, signal),
		]).then(([source, alternative]) => {
			if (!active) { return; }
			const initial = roadbookTrack(source, original.pauses);
			if (initial.activity !== activityOf(original.activity)) { throw new Error("Pratique différente"); }
			setDraft(compareTracks(initial, roadbookTrack(alternative)));
		}).catch(() => { if (active) { fail(true); } }).finally(() => clearTimeout(timeout));
		return () => {
			active = false;
			clearTimeout(timeout);
			controller.abort();
		};
	}, [original, candidate]);

	async function prepare() {
		if (!stopped || !draft || !meeting.trim()) { return; }
		if (plan && plan.state !== "withdrawn" && !await ask({
			title: "Remplacer cette variante ?",
			description: "Le nouveau brouillon remplacera la version actuelle et effacera ses confirmations. Pensez à le publier.",
			action: "Remplacer",
		})) { return; }
		await send({
			action: "preparePlan",
			step,
			version: plan?.version ?? 0,
			meeting: meeting.trim(),
			...draft,
		});
	}
	return (
		<div className="hb-item">
			{ dialog }
			<h3>Nouvelle variante</h3>
			<small>Utilisez deux roadbooks avec des horaires pour la même pratique ({ practices[activityOf(original?.activity)] }). Vérifiez le départ, les pauses et l’arrivée avant publication.</small>
			{ !details.data || !library.data ?
				<Feedback status={!details.data ? details.status : library.status} retry={() => retry(n => n+1)}/> :
				<>
					<Field name="Roadbook de la bibliothèque">
						<select
							value={journey ?? ""} disabled={busy}
							onChange={(e) => {
								setDraft(undefined);
								select(Number(e.currentTarget.value) || undefined);
							}}
						>
							<option value="">Choisir un roadbook</option>
							{ available.map(j => <option key={j.id} value={j.id}>{ j.name }</option>) }
						</select>
					</Field>
					{ library.data.total_data > size &&
						<Button tone="secondary" onClick={() => increase(n => n+50)}>Charger plus de trajets</Button> }
					{ !available.length && <small>Aucun autre trajet disponible dans cette liste.</small> }
				</> }
			{ error ?
				<div role="alert" className="hb-list">
					<p>Calcul impossible. Vérifiez que les deux roadbooks ont la même pratique et des horaires complets.</p>
					<Button tone="secondary" onClick={() => retry(n => n + 1)}>Réessayer</Button>
				</div> :
				candidate && !draft && <p role="status">Comparaison des parcours…</p> }
			{ draft &&
				<>
					<Comparison {...draft} pauses={draft.track.schedule.filter(s => s.pause > 0).length}/>
					<Route track={draft.track}/>
				</> }
			<Field name="Lieu de regroupement">
				<input value={meeting} onInput={e => enter(e.currentTarget.value)} maxLength={140} disabled={busy}/>
			</Field>
			<div className="hb-row">
				<Button disabled={!stopped || !draft || !meeting.trim()} loading={busy} onClick={prepare}>Enregistrer le plan B</Button>
				<Button tone="secondary" disabled={busy} onClick={close}>Annuler</Button>
			</div>
		</div>
	);
}
