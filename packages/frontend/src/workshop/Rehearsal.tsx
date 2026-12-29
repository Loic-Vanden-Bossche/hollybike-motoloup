import { useState } from "preact/hooks";
import { Link } from "react-router-dom";
import { UsersRound } from "lucide-preact";
import {
	Field, dateLabel,
} from "../club/shared";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import { useCalculation } from "./calculate";
import { Part } from "./Review";
import {
	type Group, type Simulation, time, duration, corrections,
} from "./model";
import {
	euros, instant,
} from "../events/eventValues";
import { distance } from "../journey/metrics";
import { Comparison } from "./Comparison";
const fields = {
	offset: [
		"Décalage (min)",
		-1440,
		1440,
	],
	speed: [
		"Allure (km/h)",
		4,
		140,
	],
	autonomy: [
		"Autonomie (km)",
		1,
		1500,
	],
	extraPause: [
		"Pause en plus (min)",
		0,
		240,
	],
} as const;

export function Rehearsal({
	view, path,
}: Pick<Part, "view" | "path">) {
	const [groups, edit] = useState<Group[]>([]);
	const [dirty, mark] = useState(false);
	const [selected, select] = useState("");
	const {
		data, calculate, busy, error,
	} = useCalculation<Simulation>(path, view.steps.map(s => s.base).join(","));
	async function run(reset = false) {
		const result = await calculate({
			action: "simulate",
			groups: reset || !groups.length ? undefined : groups,
		});
		if (result) {
			edit(result.groups.map(g => ({
				branch: g.branch,
				name: g.name,
				offset: g.offset,
				speed: g.speed,
				autonomy: g.autonomy,
				extraPause: g.extraPause,
			})));
			mark(false);
			select("");
		}
	}
	function change(next: Group[]) {
		edit(next);
		mark(true);
	}
	const legs = data?.groups.flatMap(g => g.legs) ?? [];
	const begin = Math.min(...legs.map(l => l.start));
	const span = Math.max(60000, ...legs.map(l => (l.end ?? l.start) - begin));
	return (
		<Card className="hb-stack">
			<div className="hb-between">
				<h2 className="hb-row">
					<UsersRound size={20} className="text-teal" />
					Aperçu du programme
				</h2>
				<span className="hb-chip">Simulation privée</span>
			</div>
			<p>
				Départ prévu le { dateLabel(view.start) }. Faites varier l’heure de départ et les pauses de chaque groupe sans
				changer les invitations ni les alertes.
			</p>
			<form
				className="hb-stack"
				onSubmit={(e) => {
					e.preventDefault();
					void run();
				}}
			>
				{ groups.map((g, i) =>
					<div className="hb-item" key={i}>
						<div className="hb-between">
							<Field name={`Groupe ${i + 1}`}>
								<input
									maxLength={60}
									required
									disabled={busy}
									value={g.name}
									onInput={(e) => {
										const name = e.currentTarget.value;
										change(groups.map((group, k) => k === i ? {
											...group,
											name,
										} : group));
									}}
								/>
							</Field>
							{ groups.length > 1 &&
								<Button disabled={busy} tone="secondary" type="button" onClick={() => change(groups.filter((_, k) => k !== i))}>
									Retirer du comparatif
								</Button> }
						</div>
						<div className="grid gap-3 grid-cols-2 md:grid-cols-4">
							{ (Object.keys(fields) as (keyof typeof fields)[]).map((field) => {
								const [
									name,
									min,
									max,
								] = fields[field];
								return (
									<Field key={field} name={name}>
										<input
											type="number"
											step={1}
											disabled={busy}
											required
											min={min}
											max={max}
											value={g[field]}
											onInput={(e) => {
												const n = e.currentTarget.valueAsNumber;
												change(groups.map((group, k) => k === i ? {
													...group,
													[field]: n,
												} : group));
											}}
										/>
									</Field>
								);
							}) }
						</div>
					</div>) }
				<div className="hb-row">
					<Button type="submit" loading={busy}>
						Simuler la journée
					</Button>
					{ !!groups.length &&
						<>
							<Button
								type="button"
								tone="secondary"
								disabled={busy || groups.length >= 40}
								onClick={() => change([
									...groups,
									{
										...groups[0],
										branch: undefined,
										name: `Groupe ${groups.length + 1}`,
										offset: 0,
									},
								])}
							>
								Comparer un groupe
							</Button>
							<Button type="button" tone="secondary" disabled={busy} onClick={() => run(true)}>
								Revenir au programme
							</Button>
						</> }
				</div>
			</form>
			{ error &&
				<p role="alert" className="text-red">
					{ error }
				</p> }
			{ dirty && <p role="status">Relancez la simulation pour vérifier ces changements.</p> }
			{ data && !dirty && !!legs.length &&
				<>
					<div className="hb-between">
						<strong>{ time(begin, true) }</strong>
						<small>Échelle commune</small>
						<strong>{ time(begin + span, true) }</strong>
					</div>
					{ data.groups.map((g, i) =>
						<div className="hb-list" key={i}>
							<h3>{ g.name }</h3>
							{ g.legs.map((l) => {
								const key = `${i}-${l.step}`;
								return (
									<button key={key} className="hb-item" aria-pressed={selected === key} onClick={() => select(key)}>
										<div className="hb-between">
											<strong>{ view.steps.find(s => s.id === l.step)?.name }</strong>
											<span>
												{ time(l.start) } → { l.end ? time(l.end) : "Inconnu" } · Pause { duration(l.pause) }
											</span>
										</div>
										<div className="h-2 bg-surface-1/40 rounded-full overflow-hidden">
											<div
												className={`h-full rounded-full ${l.warning ? "bg-yellow" : "bg-teal"}`}
												style={{
													width: `${((l.end ?? l.start) - l.start) / span * 100}%`,
													marginLeft: `${(l.start - begin) / span * 100}%`,
												}}
											/>
										</div>
										{ l.warning && <span className="text-yellow font-semibold">{ l.warning }</span> }
										{ selected === key &&
											<small>
												Départ décalé de { duration(g.offset) } · { g.speed } km/h · { g.autonomy } km d’autonomie. Ajustez
												ce groupe puis relancez le calcul.
											</small> }
									</button>
								);
							}) }
						</div>) }
				</> }
		</Card>
	);
}

export function Report({
	view, step, send, busy, choose,
}: { choose: (id: number) => void } & Part) {
	const report = view.report!;
	const [when, set] = useState("");
	const [useBudget, budget] = useState(false);
	const [useDuration, adjust] = useState(false);
	const [usePauses, pauses] = useState(false);
	const allowed = corrections(view.steps, report.steps, usePauses);
	const [pin, focus] = useState<number[]>();
	const start = instant(when);
	const recorded = report.steps.find(r => r.step === step.id);
	const stops = step.current.stops?.filter(s => s.pause > 0) ?? [];
	const total = (minutes: number[]) => minutes.reduce((sum, n) => sum + n, 0);
	const last = step.current.lines[step.current.lines.length - 1];
	const planned = view.steps
		.slice(0, view.steps.indexOf(step))
		.reduce<number | null>(
			(t, s) =>
				s.current.minutes == null || t == null ? null : t + (s.current.minutes + total(s.current.pauses)) * 60000,
			view.start,
		);
	const end =
		planned != null && step.current.minutes != null ?
			planned + (step.current.minutes + total(step.current.pauses)) * 60000 :
			null;
	const rows = [
		[
			"Départ",
			planned,
			recorded?.start,
			"date",
		],
		[
			"Arrivée",
			end,
			recorded?.end,
			"date",
		],
		[
			"Distance",
			step.current.meters,
			recorded?.meters,
			"meters",
		],
		[
			"Roulage",
			step.current.minutes,
			recorded?.minutes,
			"time",
		],
		[
			"Pauses",
			total(step.current.pauses),
			recorded?.pause,
			"time",
		],
		[
			"Budget de la sortie",
			report.budget,
			report.spent,
			"money",
		],
	] as const;
	return (
		<div className="hb-stack">
			<Card className="hb-stack">
				<div className="hb-between">
					<h2>Prévu et réalisé</h2>
					<span className="hb-chip">
						{ report.covered }/{ report.total } étapes couvertes
					</span>
				</div>
				<div className="hb-tabs">
					{ view.steps.map(s =>
						<button
							key={s.id}
							aria-pressed={s.id === step.id}
							onClick={() => {
								choose(s.id);
								focus(undefined);
							}}
						>
							{ s.name }
						</button>) }
				</div>
				<Comparison
					title="Itinéraire prévu"
					current={step.current.lines}
					others={recorded?.lines}
					alternate="Mon trajet"
					focus={pin}
					places={stops.map(s => s.point)}
				/>
				{ stops.length > 0 &&
					<div className="hb-row">
						{ stops.map((s, i) =>
							<button key={i} className="hb-chip" onClick={() => focus(s.point)}>
								{ s.name } · { duration(s.pause) } prévues{ " " }
								{ stops.length === 1 &&
									recorded?.pause != null &&
									` · écart ${recorded.pause > s.pause ? "+" : ""}${duration(recorded.pause - s.pause)}` }
							</button>) }
					</div> }
				<small>
					{ recorded?.count ?? 0 } relevé{ (recorded?.count ?? 0) > 1 ? "s" : "" } pour cette étape. Seul votre propre tracé peut apparaître en pointillés.
				</small>
				<div className="overflow-x-auto">
					<table className="w-full text-left min-w-96">
						<thead>
							<tr>
								{ [
									"Mesure",
									"Prévu",
									"Réalisé",
									"Écart",
								].map(h =>
									<th key={h} className="py-2">
										{ h }
									</th>) }
							</tr>
						</thead>
						<tbody>
							{ rows.map(([
								name,
								a,
								b,
								type,
							]) => {
								const format = (n: number | null | undefined) =>
									n == null ?
										"—" :
										type === "date" ?
											time(n, true) :
											type === "meters" ?
												distance(n) :
												type === "money" ?
													euros(n) :
													duration(n);
								const delta = a == null || b == null ? null : b - a;
								const point =
									name === "Départ" ?
										step.current.lines[0]?.[0] :
										name === "Arrivée" ?
											last?.[last.length - 1] :
											undefined;
								return (
									<tr key={name}>
										<th className="py-2">
											{ point ?
												<button className="text-teal" onClick={() => focus(point)}>
													{ name }
												</button> :
												name }
										</th>
										<td>{ format(a) }</td>
										<td>{ format(b) }</td>
										<td className="font-semibold">
											{ delta == null ?
												"—" :
												`${delta > 0 ? "+" : delta < 0 ? "−" : ""}${type === "date" ? duration(Math.abs(delta) / 60000) : format(Math.abs(delta))}` }
										</td>
									</tr>
								);
							}) }
						</tbody>
					</table>
				</div>
			</Card>
			<Card className="hb-stack">
				<h2>Préparer la prochaine édition</h2>
				{ view.draft ?
					<Link className="text-teal font-bold" to={`/events/${view.draft}`}>
						Ouvrir le nouveau brouillon
					</Link> :
					<>
						<p>
							Seuls les parcours et les corrections retenues seront repris. Les noms des participants, les traces
							individuelles, les confirmations et les soldes restent dans cette sortie.
						</p>
						<Field name="Nouveau départ">
							<input type="datetime-local" value={when} onInput={e => set(e.currentTarget.value)} />
						</Field>
						<label>
							<input type="checkbox" checked={useBudget} onChange={e => budget(e.currentTarget.checked)} />
							Utiliser les dépenses comme budget · { euros(report.spent) }
						</label>
						<label>
							<input
								type="checkbox"
								disabled={!allowed.pauses}
								checked={allowed.pauses && usePauses}
								onChange={e => pauses(e.currentTarget.checked)}
							/>
							Reprendre les temps de pause mesurés
						</label>
						<label>
							<input
								type="checkbox"
								disabled={!allowed.duration}
								checked={allowed.duration && useDuration}
								onChange={e => adjust(e.currentTarget.checked)}
							/>
							Adapter la durée aux relevés disponibles
						</label>
						{ !allowed.duration && <small>Il faut une durée mesurée par étape et un total positif pour adapter la durée de la sortie.</small> }
						{ when && (!start || +start <= Date.now()) && <p role="alert">Choisissez une date à venir.</p> }
						<div>
							<Button
								disabled={!start || +start <= Date.now()}
								loading={busy}
								onClick={() => send({
									action: "next",
									start: start?.getTime(),
									usePauses: allowed.pauses && usePauses,
									useBudget,
									useDuration: allowed.duration && useDuration,
								})}
							>
								Créer le brouillon
							</Button>
						</div>
					</> }
			</Card>
		</div>
	);
}
