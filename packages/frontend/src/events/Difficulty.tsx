import { useState } from "preact/hooks";
import { useParams } from "react-router-dom";
import { toast } from "react-toastify";
import {
	Activity, activityOf, Difficulty, difficultyFrom, effort, practices, technical,
} from "../club/activities";
import { PracticePicker } from "../club/PracticePicker";
import {
	Field, Feedback, problem,
} from "../club/shared";
import { Card } from "../components/Card/Card";
import { Modal } from "../components/Modal/Modal";
import { Button } from "../components/Button/Button";
import {
	Brand, Contours,
} from "../theme/Brand";
import type { Step } from "../club/routePlan";
import {
	api, useApi,
} from "../utils/useApi";
import { distance } from "./alternative";
import { useEventDecision } from "./EventDecision";

export function Facts({
	activity, difficulty: d, anonymous = false,
}: {
	activity: Activity;
	difficulty?: Difficulty;
	anonymous?: boolean;
}) {
	const unknown = "Non renseigné";
	return (
		<div className="hb-stack">
			<div className="hb-row">
				<span className="hb-chip">{ practices[activity] }</span>
				<span>Effort · <strong>{ d?.effort ? effort[d.effort] : unknown }</strong></span>
				<span>Technique · <strong>{ d?.technical ? technical[d.technical] : "Non renseignée" }</strong></span>
			</div>
			<details>
				<summary>Comprendre la difficulté</summary>
				<p>Montée la plus longue · { d?.climbMeters == null ? "Inconnue" : distance(d.climbMeters) }</p>
				<p>Distance maximale entre deux points d’eau · { d?.waterGapMeters == null ? "Inconnue" : distance(d.waterGapMeters) }</p>
				<p>Temps de roulage · { d?.seconds == null ? "Durée inconnue" : `${Math.ceil(d.seconds / 60)} min` }</p>
				{ !anonymous && d?.note && <p>{ d.note }</p> }
				<small>Le club évalue séparément l’effort physique et la difficulté de pilotage. Vérifiez les accès avant de partir.</small>
			</details>
		</div>
	);
}

export function StepEditor({
	step, event, refresh,
}: {
	step: Step;
	event: number;
	refresh: () => void;
}) {
	const [open, show] = useState(false);
	const [busy, wait] = useState(false);
	const [activity, select] = useState(activityOf(step.activity));
	const d = step.difficulty;
	const rating = (key: "technical" | "effort", label: string) =>
		<Field name={label}>
			<select name={key} defaultValue={d?.[key] ?? ""}>
				<option value="">À vérifier</option>
				{ Object.entries(key === "technical" ? technical : effort).map(([v, name]) =>
					<option key={v} value={v}>{ name }</option>) }
			</select>
		</Field>;
	return (
		<>
			<Button
				tone="secondary" onClick={() => {
					select(activityOf(step.activity));
					show(true);
				}}
			>Pratique et difficulté
			</Button>
			{ open &&
				<Modal visible width="max-w-3xl w-full" title="Pratique et difficulté" setVisible={(v) => { if (!busy) { show(v); } }}>
					<form
						onSubmit={async (e) => {
							e.preventDefault();
							if (busy) { return; }
							const difficulty = difficultyFrom(new FormData(e.currentTarget));
							wait(true);
							const result = await api(`/events/${event}/journey-steps/${step.id}`, {
								method: "PATCH",
								body: {
									activity,
									difficulty,
								},
							});
							wait(false);
							if (result.status !== 200) { return toast.error(problem(result.status)); }
							show(false);
							refresh();
						}}
					>
						<fieldset disabled={busy} className="hb-stack">
							<PracticePicker value={activity} onSelect={select}/>
							{ activity !== activityOf(step.activity) && <p role="status">Le tracé ne sera pas recalculé. Vérifiez les accès pour cette pratique avant de publier.</p> }
							<div className="hb-grid">
								{ rating("effort", "Effort physique") }
								{ rating("technical", "Technique") }
								<Field name="Montée la plus longue (m)"><input type="number" min={0} max={1000000} name="climbMeters" defaultValue={d?.climbMeters}/></Field>
								<Field name="Distance maximale entre deux points d’eau (m)"><input type="number" min={0} max={1000000} name="waterGapMeters" defaultValue={d?.waterGapMeters}/></Field>
								<Field name="Temps de roulage (min)"><input type="number" min={0} max={10080} name="minutes" defaultValue={d?.seconds == null ? "" : Math.ceil(d.seconds / 60)}/></Field>
							</div>
							<Field name="Passages techniques et revêtements"><textarea name="note" maxLength={300} defaultValue={d?.note ?? ""}/></Field>
							<small>Laissez vides les données inconnues.</small>
							<Button type="submit" loading={busy}>Enregistrer</Button>
						</fieldset>
					</form>
				</Modal> }
		</>
	);
}

export function DifficultyLink({ id }: { id: number }) {
	const [busy, wait] = useState(false);
	const [link, set] = useState<{
		url: string;
		expires: number
	}>();
	const {
		ask, dialog,
	} = useEventDecision();
	async function request(remove: boolean) {
		if (busy || !await ask({
			title: remove ? "Révoquer le lien ?" : "Créer un lien de difficulté ?",
			description: remove ? "Les personnes qui ont reçu le lien ne pourront plus consulter cette fiche." :
				"Toute personne disposant du lien verra les pratiques, niveaux et distances renseignés. Les lieux, noms, notes et tracés restent privés.",
			action: remove ? "Révoquer" : "Créer le lien",
			danger: remove,
		})) { return; }
		wait(true);
		const result = await api<{
			token: string;
			expires: number
		}>(`/events/${id}/difficulty-link`, { method: remove ? "DELETE" : "POST" });
		wait(false);
		if (remove && result.status >= 200 && result.status < 300) {
			set(undefined);
			return toast.success("Lien révoqué");
		}
		if (!result.data?.token) { return toast.error(problem(result.status)); }
		set({
			url: `${location.origin}/difficulty/${encodeURIComponent(result.data.token)}`,
			expires: result.data.expires,
		});
	}
	return (
		<details className="hb-stack">
			{ dialog }
			<summary>Partager la difficulté sans compte</summary>
			<div className="hb-row">
				{ link ?
					<>
						<Field name={`Lien valable jusqu’au ${new Date(link.expires).toLocaleString("fr-FR")}`}>
							<input readOnly value={link.url} onFocus={e => e.currentTarget.select()}/>
						</Field>
						<Button
							onClick={async () => {
								try {
									await navigator.clipboard.writeText(link.url);
									toast.success("Lien copié");
								} catch { toast.info("Sélectionnez le lien pour le copier."); }
							}}
						>Copier le lien
						</Button>
					</> : <Button disabled={busy} onClick={() => request(false)}>Créer un lien</Button> }
				<Button tone="danger" disabled={busy} onClick={() => request(true)}>Révoquer le lien</Button>
			</div>
		</details>
	);
}

export function PublicDifficulty() {
	const { token } = useParams();
	const [tick, reload] = useState(0);
	const {
		data, status,
	} = useApi<{
		activity: Activity;
		steps: {
			position: number;
			activity: Activity;
			difficulty?: Difficulty
		}[];
	}>(`/difficulty/${encodeURIComponent(token ?? "")}`, [tick], { retryIfUnauthorized: false });
	return (
		<div className="ride-canvas h-dvh overflow-y-auto p-4">
			<Contours/>
			<div className="max-w-2xl mx-auto hb-stack py-6">
				<Brand/>
				<Card className="hb-stack">
					<h1 className="text-2xl">Difficulté de la sortie</h1>
					{ data ?
						<>
							<p>{ practices[activityOf(data.activity)] } · Cette fiche ne vaut pas inscription.</p>
							{ !data.steps.length && <p>Aucune étape renseignée.</p> }
							{ data.steps.map(s =>
								<section className="hb-item" key={s.position}>
									<h2>Étape { s.position }</h2>
									<Facts activity={activityOf(s.activity)} difficulty={s.difficulty} anonymous/>
								</section>) }
						</> : status >= 400 && status < 500 ? <p role="alert">Ce lien est invalide, expiré ou révoqué.</p> :
							<Feedback status={status} retry={() => reload(n => n + 1)}/> }
				</Card>
			</div>
		</div>
	);
}
