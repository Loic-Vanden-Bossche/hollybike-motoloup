import {
	useState, useRef, useEffect,
} from "preact/hooks";
import {
	Clock3, MapPin, Utensils,
} from "lucide-preact";
import { Button } from "../../components/Button/Button";
import { Field } from "../../club/shared";
import { practices } from "../../club/activities";
import { readLine } from "../../club/routePlan";
import { api } from "../../utils/useApi";
import { useEventDecision } from "../EventDecision";
import {
	distance, duration,
} from "../alternative";
import {
	arrival, Branch, label, localInput, permissions, Schedule, when,
} from "./model";
import {
	Candidate, compare,
} from "./comparison";

export function MealCounts({
	coord, start,
}: Pick<Schedule, "coord" | "start">) {
	return (
		<section className="hb-item">
			<span className="ride-kicker">Rendez-vous commun</span>
			<h3 className="hb-row"><Utensils size={16}/>{ coord.meeting ?? "Déjeuner" }{ coord.at && ` · ${when(coord.at, start)}` }</h3>
			<strong>{ coord.meal.reduce((n, m) => n + m.people, 0) } personnes attendues</strong>
			{ coord.meal.map(m =>
				<div key={m.activity} className="hb-between border-t border-surface-2/40 pt-2">
					<div><strong>{ practices[m.activity] }</strong><p>{ m.people } personnes · { m.vehicles } { m.activity === "moto" ? "motos" : "vélos" }</p></div>
					<div><p>{ arrival(m, start) }</p><small>{ m.late } en retard</small></div>
				</div>) }
			{ coord.mealOnly && <small>Les totaux et plages d’arrivée sont partagés pour la préparation du repas.</small> }
		</section>
	);
}

export function Meeting(props: Schedule) {
	const {
		coord, me, start, locked, send,
	} = props;
	const [editing, edit] = useState<number>();
	const open = coord.branches.filter(b => !b.closed);
	const known = open.filter(b => b.from != null && b.until != null);
	const apart = known.length > 1 && Math.max(...known.map(b => b.from!)) > Math.min(...known.map(b => b.until!));
	const [choice, setChoice] = useState<{
		version: number;
		meeting: string
	}>();
	return (
		<>
			{ open.length > 0 &&
				<section className="hb-list">
					<div className="hb-between">
						<h3 className="hb-row"><Clock3 size={16}/>Rendez-vous</h3>
						{ apart && <span className="font-semibold text-yellow">Arrivées décalées</span> }
					</div>
					{ open.map(b =>
						<div key={b.id} className="border-l-2 border-teal/60 pl-3 hb-list">
							<div className="hb-between">
								<div><strong>{ label(b) }</strong><p>{ b.meeting } · { arrival(b, start) }</p>
									{ b.source && <small>{ b.source }</small> }
								</div>
								{ permissions(b, me).canManage &&
									<Button tone="secondary" disabled={locked} onClick={() => edit(editing === b.id ? undefined : b.id)}>
										{ editing === b.id ? "Fermer" : "Déclarer une heure" }
									</Button> }
							</div>
							{ permissions(b, me).canManage && editing === b.id &&
								<form
									className="hb-list"
									onSubmit={async (e) => {
										e.preventDefault();
										const fields = new FormData(e.currentTarget);
										const from = Date.parse(String(fields.get("from")));
										const until = Date.parse(String(fields.get("until")));
										if (until < from) {
											const end = e.currentTarget.elements.namedItem("until") as HTMLInputElement;
											end.setCustomValidity("La fin doit suivre le début de la plage.");
											end.reportValidity();
											return;
										}
										if (await send({
											action: "eta",
											branch: b.id,
											from,
											until,
										})) { edit(undefined); }
									}}
									onInput={e => (e.currentTarget.elements.namedItem("until") as HTMLInputElement).setCustomValidity("")}
								>
									<div className="hb-grid">
										<Field name="Au plus tôt"><input type="datetime-local" required name="from" defaultValue={localInput(b.from ?? b.at)}/></Field>
										<Field name="Au plus tard"><input type="datetime-local" required name="until" defaultValue={localInput(b.until ?? b.at)}/></Field>
									</div>
									<Button type="submit" disabled={locked}>Transmettre l’estimation</Button>
								</form> }
						</div>) }
				</section> }
			{ coord.meal.length > 0 ? <MealCounts coord={coord} start={start}/> :
				coord.meeting && <strong>Rendez-vous commun · { coord.meeting }{ coord.at && ` · ${when(coord.at, start)}` }</strong> }
			{ me.organizer &&
				<>
					{ open.length > 1 &&
						<Comparison
							{...props} open={open} choose={meeting => setChoice({
								version: coord.version,
								meeting,
							})}
						/> }
					{ choice ?
						<CommonForm {...props} key={choice.meeting} choice={choice} cancel={() => setChoice(undefined)}/> :
						<Button
							tone="secondary" disabled={locked} onClick={() => setChoice({
								version: coord.version,
								meeting: coord.meeting ?? open[0]?.meeting ?? "",
							})}
						><MapPin size={16}/>{ coord.meeting ? "Modifier le rendez-vous commun" : "Rendez-vous commun" }
						</Button> }
				</> }
		</>
	);
}

function Comparison({
	coord, open, steps, locked, choose,
}: Schedule & {
	open: Branch[];
	choose: (value: string) => void;
}) {
	const [results, setResults] = useState<Candidate[]>();
	const [pending, wait] = useState(false);
	const ctl = useRef<AbortController | null>(null);
	const [first, setFirst] = useState(open[0].id);
	const [second, setSecond] = useState(open[1].id);
	const [expanded, show] = useState(false);
	const [error, fail] = useState(false);
	useEffect(() => {
		setResults(undefined);
		wait(false);
		fail(false);
		return () => ctl.current?.abort();
	}, [
		first,
		second,
		coord.version,
		expanded,
	]);
	async function calculate() {
		if (pending || locked) { return; }
		wait(true);
		fail(false);
		ctl.current = new AbortController();
		const { signal } = ctl.current;
		try {
			const costs = await compare(open, [first, second], async (id) => {
				const step = steps.find(s => s.id === id);
				if (!step) { return; }
				try {
					const { points } = await readLine(step, signal);
					return points[points.length - 1].slice(0, 2);
				} catch { return; }
			}, body => api("/roadbooks/leg", {
				method: "POST",
				body,
				signal,
			}), signal);
			if (!signal.aborted) { setResults(costs); }
		} catch { if (!signal.aborted) { fail(true); } } finally { if (!signal.aborted) { wait(false); } }
	}
	return (
		<details onToggle={e => show(e.currentTarget.open)}>
			<summary>Comparer les lieux</summary>
			<div className="hb-list">
				<small>Le calcul part de la fin de chaque tracé. Vérifiez sur la carte que les lieux correspondent aux jonctions. Aucune position personnelle n’est utilisée.</small>
				<div className="hb-grid">
					{ [first, second].map((id, i) =>
						<Field key={i} name={i ? "Second lieu" : "Premier lieu"}>
							<select value={id} onChange={e => (i ? setSecond : setFirst)(Number(e.currentTarget.value))}>
								{ open.map(b => <option key={b.id} value={b.id}>{ b.meeting } · { b.name }</option>) }
							</select>
						</Field>) }
				</div>
				<Button tone="secondary" loading={pending} disabled={locked || first === second || !open.some(b => b.id === first) || !open.some(b => b.id === second)} onClick={calculate}>
					Calculer les détours
				</Button>
				{ error && <p role="alert" className="text-red">Calcul impossible. Vérifiez votre connexion.</p> }
				<div className="hb-grid">
					{ results?.map((result, index) =>
						<section key={index} className="hb-item">
							<h3>{ result.name }</h3>
							{ open.map((b) => {
								const cost = result.costs.get(b.id);
								return (
									<div key={b.id}>
										<strong>{ label(b) }</strong>
										{ cost && ("error" in cost ? <p className="text-yellow">{ cost.error }</p> :
											<p>{ cost.meters ? `+${distance(cost.meters)} · +${duration(cost.seconds)}` : "Sur le tracé" }</p>) }
									</div>
								);
							}) }
							<Button tone="secondary" disabled={locked || [...result.costs.values()].some(c => "error" in c)} onClick={() => choose(result.name)}>Retenir ce lieu</Button>
						</section>) }
				</div>
			</div>
		</details>
	);
}

function CommonForm({
	board, coord, steps, start, locked, send, choice, cancel,
}: Schedule & {
	choice: {
		version: number;
		meeting: string
	};
	cancel: () => void;
}) {
	const {
		ask, dialog,
	} = useEventDecision();
	const stale = choice.version !== coord.version;
	return (
		<>
			{ dialog }
			<form
				className="hb-item" onSubmit={async (e) => {
					e.preventDefault();
					const data = new FormData(e.currentTarget);
					const meeting = String(data.get("meeting")).trim();
					const at = Date.parse(String(data.get("at")));
					if (!stale && meeting && await ask({
						title: "Envoyer la nouvelle consigne ?",
						description: `Les groupes se retrouveront à ${meeting} à ${when(at, start)}. Chaque groupe conserve son parcours.`,
						action: "Confirmer le rendez-vous",
					}) && await send({
						action: "meeting",
						meeting,
						at,
						commonStep: Number(data.get("step")) || undefined,
						volunteer: Number(data.get("volunteer")) || undefined,
					})) { cancel(); }
				}}
			>
				<h3>Rendez-vous commun</h3>
				<div className="hb-grid">
					<Field name="Lieu"><input name="meeting" defaultValue={choice.meeting} required maxLength={120}/></Field>
					<Field name="Horaire"><input name="at" defaultValue={localInput(coord.at ?? coord.branches[0]?.at ?? start)} type="datetime-local" required/></Field>
					<Field name="Étape après la jonction">
						<select name="step" defaultValue={coord.commonStep ?? ""}>
							<option value="">Aucune étape commune</option>
							{ steps.filter(s => !coord.branches.some(b => b.step === s.id)).map(s =>
								<option key={s.id} value={s.id}>{ s.name || s.journey.name }</option>) }
						</select>
					</Field>
					<Field name="Bénévole du repas">
						<select name="volunteer" defaultValue={coord.volunteer ?? ""}>
							<option value="">Aucun</option>
							{ board.group.members.filter(m => !m.organizer && !coord.branches.some(b => b.members.includes(m.id))).map(m =>
								<option key={m.id} value={m.id}>{ m.name }</option>) }
						</select>
					</Field>
				</div>
				<small>Choisissez un inscrit sans départ. Il reçoit uniquement les effectifs et les horaires du repas.</small>
				{ stale && <p role="alert" className="text-red">Le programme a changé. Vérifiez les départs avant de reprendre.</p> }
				<div className="hb-row">
					<Button type="button" tone="secondary" onClick={cancel}>Retour</Button>
					<Button type="submit" disabled={locked || stale}>Envoyer la consigne</Button>
				</div>
			</form>
		</>
	);
}
