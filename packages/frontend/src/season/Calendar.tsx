import { useState } from "preact/hooks";
import {
	Link, useSearchParams,
} from "react-router-dom";
import {
	ArrowDown, ArrowUp, CalendarDays, ChevronLeft, ChevronRight, Link2, Plus, Trash2,
} from "lucide-preact";
import { toast } from "react-toastify";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import {
	Field, Tabs, dateLabel,
} from "../club/shared";
import { practices } from "../club/activities";
import {
	localMinute, instant,
} from "../events/eventValues";
import { useEventDecision } from "../events/EventDecision";
import {
	type Personal,
	type Session,
	type Block,
	type Outing,
	type ClubEvent,
	day,
	days,
	week,
	readyDays,
	sessionFor,
	kinds,
	units,
	swap,
	toggle,
	blockSummary,
	duration,
	length,
	shown,
} from "./model";
import {
	Practice, Bar,
} from "./Fields";
import { ActivitySamples } from "./Logbook";

function GoalForm({
	view, busy, send, close,
}: Personal & { close: () => void }) {
	const { goal } = view;
	const [available, set] = useState(goal?.days ?? [
		2,
		4,
		6,
	]);
	return (
		<Card className="hb-stack">
			<h2>Mon objectif</h2>
			<form
				className="hb-stack"
				onSubmit={async (e) => {
					e.preventDefault();
					const f = new FormData(e.currentTarget);
					const name = String(f.get("goal")).trim();
					const date = +new Date(`${f.get("date")}T12:00`);
					if (
						name &&
						available.length &&
						await send({
							action: "goal",
							goal: {
								name,
								date,
								days: available,
							},
						})
					) {
						close();
					}
				}}
			>
				<div className="hb-grid">
					<Field name="Objectif">
						<input
							required
							name="goal"
							defaultValue={goal?.name ?? ""}
							maxLength={100}
							pattern=".*\S.*"
							placeholder="Ma première cyclosportive"
						/>
					</Field>
					<Field name="Date de l’objectif">
						<input required name="date" type="date" defaultValue={goal ? day(goal.date) : ""} min="2000-01-01" max="2099-12-31" />
					</Field>
				</div>
				<fieldset className="hb-list">
					<legend className="mb-2">Jours disponibles chaque semaine</legend>
					<div className="sport-week">
						{ days.map((label, i) =>
							<button
								key={i}
								type="button"
								aria-pressed={available.includes(i + 1)}
								onClick={() => set(toggle(available, i + 1))}
							>
								{ label }
							</button>) }
					</div>
				</fieldset>
				{ !available.length && <p role="status">Choisissez au moins un jour disponible.</p> }
				<div className="hb-row">
					<Button type="submit" disabled={busy || !available.length}>
						Enregistrer mon objectif
					</Button>
					<Button type="button" tone="secondary" onClick={close}>
						Annuler
					</Button>
				</div>
			</form>
		</Card>
	);
}

function WeeklyPlan({
	view,
	busy,
	send,
	slots,
	close,
}: Personal & {
	slots: number[];
	close: () => void;
}) {
	const free = readyDays(view, slots, Date.now());
	const [selected, select] = useState(free);
	const [activity, setActivity] = useState<Session["activity"]>("road");
	const [minutes, set] = useState(45);
	const valid = selected.filter(s => free.includes(s));
	return (
		<Card className="hb-stack">
			<h2>Planifier ma semaine</h2>
			<p>
				Les jours déjà pris par une séance ou une sortie du club sont réservés. Chaque séance pourra être adaptée dans le
				calendrier.
			</p>
			{ free.length ?
				<form
					className="hb-stack"
					onSubmit={async (e) => {
						e.preventDefault();
						if (
							valid.length &&
							await send({
								action: "week",
								sessions: valid.map(start => sessionFor(start, activity, minutes)),
							})
						) {
							close();
							toast.success("Séances ajoutées à votre calendrier.");
						}
					}}
				>
					<div className="hb-grid">
						<Practice activity={activity} change={setActivity} />
						<Field name="Endurance par séance (min)">
							<input value={minutes} type="number" min={1} max={720} required onInput={e => set(+e.currentTarget.value)} />
						</Field>
					</div>
					<div className="hb-grid">
						{ free.map(start =>
							<label key={start} className="hb-item cursor-pointer" data-active={valid.includes(start)}>
								<span className="hb-row">
									<input type="checkbox" checked={valid.includes(start)} onChange={() => select(toggle(selected, start))} />
									{ dateLabel(start) }
								</span>
								<small>
									{ practices[activity] } · { minutes } min
								</small>
							</label>) }
					</div>
					<div className="hb-row">
						<Button type="submit" disabled={busy || !valid.length}>
							Ajouter les séances ({ valid.length })
						</Button>
						<Button tone="secondary" type="button" onClick={close}>
							Annuler
						</Button>
					</div>
				</form> :
				<>
					<p>
						Plus de créneau libre avant votre objectif cette semaine. Changez de semaine ou ajoutez une séance à l’horaire de
						votre choix.
					</p>
					<Button className="justify-self-start" tone="secondary" onClick={close}>
						Fermer
					</Button>
				</> }
		</Card>
	);
}

function BlockEditor({
	block,
	number,
	change,
	up,
	down,
	remove,
}: {
	block: Block;
	number: number;
	change: (b: Block) => void;
	up?: () => void;
	down?: () => void;
	remove?: () => void;
}) {
	return (
		<div className="hb-item">
			<div className="hb-between">
				<strong>Bloc { number }</strong>
				<div className="hb-row">
					<button type="button" className="ui-trigger p-3" aria-label="Monter ce bloc" disabled={!up} onClick={up}>
						<ArrowUp size={16} />
					</button>
					<button type="button" className="ui-trigger p-3" aria-label="Descendre ce bloc" disabled={!down} onClick={down}>
						<ArrowDown size={16} />
					</button>
					<button
						type="button"
						className="ui-trigger p-3 text-red"
						aria-label="Supprimer ce bloc"
						disabled={!remove}
						onClick={remove}
					>
						<Trash2 size={16} />
					</button>
				</div>
			</div>
			<div className="grid gap-3 md:grid-cols-2">
				<Field name="Nom du bloc">
					<input
						required
						maxLength={60}
						value={block.name}
						onInput={e =>
							change({
								...block,
								name: e.currentTarget.value,
							})}
					/>
				</Field>
				<Field name="Repère">
					<select
						value={block.unit}
						onChange={e =>
							change({
								...block,
								unit: e.currentTarget.value as Block["unit"],
							})}
					>
						<option value="seconds">Temps</option>
						<option value="meters">Distance</option>
					</select>
				</Field>
				<Field name={block.unit === "seconds" ? "Durée (secondes)" : "Distance (m)"}>
					<input
						type="number"
						value={block.target || ""}
						required
						min={1}
						max={block.unit === "seconds" ? 604800 : 5000000}
						onInput={e =>
							change({
								...block,
								target: +e.currentTarget.value,
							})}
					/>
				</Field>
				<Field name="Répétitions">
					<input
						type="number"
						required
						min={1}
						max={20}
						value={block.repeat || ""}
						onInput={e =>
							change({
								...block,
								repeat: +e.currentTarget.value,
							})}
					/>
				</Field>
			</div>
		</div>
	);
}

function SessionEditor({
	view,
	busy,
	send,
	initial,
	close,
}: Personal & {
	initial: Session;
	close: (when?: number) => void;
}) {
	const [draft, set] = useState(initial);
	const [time, date] = useState(localMinute(new Date(draft.start)));
	const [warning, warn] = useState("");
	const { blocks } = draft;
	const outings = view.outings.filter(o => !view.sessions.some(s => s.id !== draft.id && s.event === o.id));
	const linked = outings.find(o => o.id === draft.event);
	const other = outings.find(o => day(o.start) === time.slice(0, 10) && o.activity === draft.activity);
	const count = blocks.reduce((sum, b) => sum + b.repeat, 0);
	const move = (b: Block[]) =>
		set({
			...draft,
			blocks: b,
		});
	function associate(o?: Outing) {
		set({
			...draft,
			event: o?.id ?? null,
			activity: o?.activity ?? draft.activity,
		});
		if (o) {
			date(localMinute(new Date(o.start)));
		}
	}
	return (
		<Card className="hb-stack">
			<div className="hb-between">
				<h2>{ draft.id ? "Modifier la séance" : "Nouvelle séance" }</h2>
				<Button tone="secondary" onClick={() => close()}>
					Annuler
				</Button>
			</div>
			<form
				className="hb-stack"
				onSubmit={async (e) => {
					e.preventDefault();
					const start = linked?.start ?? instant(time, new Date(initial.start))?.getTime();
					if (start == null) {
						warn("Vérifiez votre horaire.");
						return;
					}
					if (!draft.name.trim() || blocks.some(b => !b.name.trim())) {
						warn("Donnez un nom à la séance et à chacun de ses blocs.");
						return;
					}
					const session = {
						id: draft.id,
						name: draft.name.trim(),
						activity: draft.activity,
						start,
						event: linked?.id,
						kind: draft.kind,
						target: draft.target,
						blocks: blocks.map(b => ({
							...b,
							name: b.name.trim(),
						})),
					};
					if (
						await send({
							action: "session",
							session,
						})
					) {
						close(start);
						toast.success("Séance enregistrée.");
					}
				}}
			>
				<Field name="Nom de la séance">
					<input
						required
						maxLength={100}
						value={draft.name}
						onInput={e =>
							set({
								...draft,
								name: e.currentTarget.value,
							})}
					/>
				</Field>
				<div className="hb-grid">
					<Field name="Départ">
						<input
							type="datetime-local"
							value={time}
							required
							min="2000-01-01T00:00"
							max="2099-12-31T23:59"
							disabled={!!linked}
							onInput={e => date(e.currentTarget.value)}
						/>
					</Field>
					<Practice
						activity={draft.activity}
						change={activity =>
							set({
								...draft,
								activity,
							})}
					/>
					<Field name="Travail prévu">
						<select
							value={draft.kind}
							onChange={e =>
								set({
									...draft,
									kind: e.currentTarget.value as Session["kind"],
									target: null,
								})}
						>
							{ Object.entries(kinds).map(([k, v]) =>
								<option key={k} value={k}>
									{ v }
								</option>) }
						</select>
					</Field>
					<Field name={`Cible (${units[draft.kind]}) · facultative`}>
						<input
							type="number"
							min={1}
							max={5000000}
							value={draft.target ?? ""}
							onInput={e =>
								set({
									...draft,
									target: e.currentTarget.value ? +e.currentTarget.value : null,
								})}
						/>
					</Field>
				</div>
				<Field name="Sortie du club associée">
					<select value={linked?.id ?? ""} onChange={e => associate(outings.find(o => o.id === +e.currentTarget.value))}>
						<option value="">Aucune</option>
						{ outings.map(o =>
							<option key={o.id} value={o.id}>
								{ o.name } · { dateLabel(o.start) }
							</option>) }
					</select>
				</Field>
				{ linked ?
					<small>Le départ suit l’horaire de la sortie. Dissociez-la pour déplacer votre séance.</small> :
					other &&
						<div className="hb-item">
							<strong>{ other.name } est prévue le même jour.</strong>
							<p>Associez les deux pour conserver un seul créneau dans le calendrier.</p>
							<Button className="justify-self-start" type="button" tone="secondary" onClick={() => associate(other)}>
								Associer à la sortie
							</Button>
						</div> }
				{ draft.event && !linked &&
					<p className="text-yellow">Cette sortie n’est plus disponible. Votre séance sera enregistrée seule.</p> }
				<h3>Déroulé · { count } passage{ count > 1 ? "s" : "" } sur 120</h3>
				{ blocks.map((block, i) =>
					<BlockEditor
						key={i}
						block={block}
						number={i + 1}
						change={next => move(blocks.map((b, j) => j === i ? next : b))}
						up={i ? () => move(swap(blocks, i, -1)) : undefined}
						down={i < blocks.length - 1 ? () => move(swap(blocks, i, 1)) : undefined}
						remove={blocks.length > 1 ? () => move(blocks.filter((_, j) => j !== i)) : undefined}
					/>) }
				<div className="hb-row">
					{ [
						"Échauffement",
						"Effort",
						"Récupération",
					].map((name, i) =>
						<Button
							key={name}
							tone="secondary"
							type="button"
							disabled={blocks.length >= 24}
							onClick={() =>
								move([
									...blocks,
									{
										name,
										unit: "seconds",
										target: [
											600,
											180,
											120,
										][i],
										repeat: 1,
									},
								])}
						>
							<Plus size={15} />
							{ name }
						</Button>) }
				</div>
				{ warning &&
					<p role="alert" className="text-yellow">
						{ warning }
					</p> }
				<Button type="submit" disabled={busy || count > 120}>
					Enregistrer la séance
				</Button>
			</form>
		</Card>
	);
}
function SessionReport({
	session,
	send,
	busy,
	view,
	close,
}: Personal & {
	session: Session;
	close: () => void;
}) {
	const result = session.result!;
	const rows = blockSummary(session);
	const done = rows.filter(b => b.lap?.state === "done").length;
	const [feeling, set] = useState(session.feeling ?? "");
	const ride = view.records.find(r => r.session === session.id && r.selected) ??
		view.records.find(r => r.key === `t:${session.id}`);
	return (
		<Card className="hb-stack">
			<div className="hb-between">
				<h2>Bilan · { session.name }</h2>
				<Button tone="secondary" onClick={close}>
					Fermer le bilan
				</Button>
			</div>
			<div className="hb-list">
				<div className="hb-between">
					<strong>
						{ done } bloc{ done > 1 ? "s" : "" } sur { rows.length }
					</strong>
					<span className="hb-chip">{ done < rows.length ? "Incomplète" : "Terminée" }</span>
				</div>
				<Bar done={done} target={rows.length} label="Blocs terminés" />
				<p>
					{ dateLabel(result.start) } · { duration(result.seconds) } ·{ " " }
					{ result.indoor ? "En intérieur" : practices[session.activity] }
				</p>
				<small>
					{ length(result.meters) }
					{ result.declared && " · Déclaré" } ·{ " " }
					{ view.bikes.find(b => b.key === result.bike)?.name ?? "Monture non renseignée" }
				</small>
			</div>
			<div className="overflow-auto">
				<table className="sport-table">
					<thead>
						<tr>
							<th>Bloc</th>
							<th>Prévu</th>
							<th>Réalisé</th>
							<th>Écart</th>
						</tr>
					</thead>
					<tbody>
						{ rows.map(({
							block, rep, lap, delta, attempts,
						}, i) => {
							const format = block.unit === "seconds" ? duration : length;
							return (
								<tr key={i}>
									<td>
										{ block.name } { block.repeat > 1 && rep + 1 }
										<br />
										<small>
											{ lap ?
												{
													partial: "Interrompu",
													skip: "Passé",
													done: "Terminé",
												}[lap.state] :
												"Non effectué" }
											{ attempts > 1 && ` · ${attempts} essais` }
										</small>
									</td>
									<td>{ format(block.target) }</td>
									<td>{ !lap || lap.state === "skip" ? "Non mesuré" : format(lap[block.unit]) }</td>
									<td>{ shown(delta, block.unit === "seconds" ? "s" : "m", true) }</td>
								</tr>
							);
						}) }
					</tbody>
				</table>
			</div>
			<Field name="Mon ressenti · privé">
				<textarea rows={3} value={feeling} maxLength={600} onInput={e => set(e.currentTarget.value)} />
			</Field>
			<div className="hb-row">
				<Button
					disabled={busy}
					onClick={async () => {
						if (
							await send({
								action: "feeling",
								id: session.id,
								feeling: feeling.trim(),
							})
						) {
							toast.success("Ressenti privé enregistré.");
						}
					}}
				>
					Enregistrer mon ressenti
				</Button>
				<Button tone="secondary" onClick={close}>
					Retour au calendrier
				</Button>
			</div>
			{ ride?.source === "fit" && <p>Les courbes utilisent le fichier FIT retenu pour cette séance.</p> }
			{ ride && <ActivitySamples ride={ride} /> }
		</Card>
	);
}

export function Calendar(props: Personal) {
	const {
		view, busy, send,
	} = props;
	const [params, change] = useSearchParams();
	const {
		goal, sessions, outings,
	} = view;
	const [goalForm, showGoal] = useState(false);
	const [planning, plan] = useState(false);
	const [anchor, focus] = useState(Date.now);
	const [filter, selectDay] = useState("");
	const [mode, setMode] = useState<"week" | "list">("week");
	const [editing, edit] = useState<Session>();
	const [report, open] = useState<number>();
	const {
		ask, dialog,
	} = useEventDecision();
	const now = Date.now();
	const slots = week(anchor);
	const [next] = [...sessions].filter(s => !s.result && s.start >= now).sort((a, b) => a.start - b.start);
	const shownReport = sessions.find(s => s.id === report && s.result);
	const linked = outings.find(e => e.id === +String(params.get("sortie")));
	const date = filter || day(slots.find(start => start > now) ?? slots[0]);
	const entries = [
		...sessions.map(session => ({
			session,
			outing: undefined,
			start: session.start,
		})),
		...outings
			.filter(o => !sessions.some(s => s.event === o.id))
			.map(outing => ({
				outing,
				session: undefined,
				start: outing.start,
			})),
	].sort((a, b) => a.start - b.start);
	const visible = entries.filter(e => mode === "list" || (filter ? day(e.start) === filter : slots.some(t => day(t) === day(e.start))));
	function move(t: number) {
		focus(t);
		selectDay("");
		setMode("week");
	}
	function dismiss(time?: number) {
		if (params.has("sortie")) {
			change({});
		}
		if (time != null) {
			move(time);
		}
		edit(undefined);
	}
	if (editing || linked) {
		const variant = params.get("pratique");
		const minutes = Number(params.get("minutes"));
		const initial =
			editing ??
			sessions.find(s => s.event === linked!.id) ??
			sessionFor(
				linked!.start,
				variant && Object.prototype.hasOwnProperty.call(practices, variant) && variant !== "moto" ?
					(variant as ClubEvent["activity"]) :
					linked!.activity,
				minutes > 0 && minutes <= 720 ? minutes : 45,
				(params.get("nom") || linked!.name).slice(0, 100),
				linked!.id,
			);
		if (initial.result) {
			return <SessionReport {...props} session={initial} close={() => dismiss()} />;
		}
		return <SessionEditor {...props} key={initial.id} initial={initial} close={dismiss} />;
	}
	if (shownReport) {
		return (
			<SessionReport
				key={shownReport.id}
				{...props}
				session={shownReport}
				close={() => {
					open(undefined);
					move(next?.start ?? Date.now());
				}}
			/>
		);
	}
	if (goalForm) {
		return <GoalForm {...props} close={() => showGoal(false)} />;
	}
	if (planning) {
		return <WeeklyPlan {...props} slots={slots} close={() => plan(false)} />;
	}
	return (
		<>
			{ dialog }
			{ params.has("sortie") && !linked && <p role="status">Sortie non disponible dans votre calendrier vélo.</p> }
			<div className="sport-split">
				<Card className="hb-list">
					<div className="hb-between">
						<div className="sport-kicker">Mon objectif</div>
						<button className="text-teal font-semibold py-1" onClick={() => showGoal(true)}>
							{ goal ? "Modifier l’objectif" : "Fixer mon objectif" }
						</button>
					</div>
					<strong className="sport-metric">{ goal?.name ?? "Préparer une nouvelle saison" }</strong>
					{ goal ?
						<small>
							{ dateLabel(goal.date, false) } · { days.filter((_, i) => goal.days.includes(i + 1)).join(" · ") }
						</small> :
						<small>Choisissez votre objectif, sa date et vos jours disponibles.</small> }
				</Card>
				<Card className="hb-list">
					<div className="hb-between">
						<div className="sport-kicker">Prochaine séance</div>
						<Link className="text-teal font-semibold py-1" to="/saison?vue=club">
							Séances du club →
						</Link>
					</div>
					<strong className="sport-metric">{ next?.name ?? "Aucune séance à venir" }</strong>
					{ next ?
						<button className="text-left text-teal" onClick={() => move(next.start)}>
							{ dateLabel(next.start) } · { practices[next.activity] } →
						</button> :
						<small>Planifiez vos sorties ou préparez un entraînement en intérieur.</small> }
				</Card>
			</div>
			<Card className="hb-stack">
				<div className="hb-between">
					<Tabs
						items={{
							week: "Semaine",
							list: "Liste",
						}}
						current={mode}
						onSelect={setMode}
					/>
					<div className="hb-row">
						<Button tone="secondary" onClick={() => edit(sessionFor(+new Date(`${date}T09:00`)))}>
							<Plus size={16} />
							Ajouter une séance
						</Button>
						<Button onClick={() => goal ? plan(true) : showGoal(true)}>
							<CalendarDays size={16} />
							Planifier ma semaine
						</Button>
					</div>
				</div>
				{ mode === "week" &&
					<>
						<div className="hb-between">
							<div className="hb-row">
								<button
									type="button"
									aria-label="Semaine précédente"
									className="ui-trigger p-3"
									onClick={() => move(week(anchor, -1)[0])}
								>
									<ChevronLeft size={16} />
								</button>
								<strong>
									{ dateLabel(slots[0], false) } – { dateLabel(slots[6], false) }
								</strong>
								<button
									type="button"
									aria-label="Semaine suivante"
									className="ui-trigger p-3"
									onClick={() => move(week(anchor, 1)[0])}
								>
									<ChevronRight size={16} />
								</button>
							</div>
							<button className="text-teal font-semibold" onClick={() => move(now)}>
								Cette semaine
							</button>
						</div>
						<div className="sport-week">
							{ slots.map((start, index) => {
								const events = entries.filter(e => day(e.start) === day(start));
								return (
									<button
										type="button"
										key={start}
										aria-pressed={day(start) === filter}
										aria-current={day(start) === day(now) ? "date" : undefined}
										aria-label={`${dateLabel(start, false)} · ${events.length} créneaux`}
										onClick={() => selectDay(day(start) === filter ? "" : day(start))}
									>
										<span>{ days[index] }</span>
										<strong className="sport-metric">{ new Date(start).getDate() }</strong>
										<span className="flex items-center justify-center min-h-3 gap-1">
											{ events.slice(0, 3).map((e, i) =>
												<span
													key={i}
													className={`sport-dot ${e.session?.result ? "bg-teal" : e.outing || e.session?.event ? "bg-sapphire" : "bg-peach"}`}
												/>) }
										</span>
									</button>
								);
							}) }
						</div>
						<small className="hb-row">
							<span className="sport-dot bg-peach" />
							Prévue <span className="sport-dot bg-sapphire" />
							Club <span className="sport-dot bg-teal" />
							Réalisée{ " " }
							{ filter &&
								<button className="ml-auto text-teal" onClick={() => selectDay("")}>
									Voir toute la semaine
								</button> }
						</small>
					</> }
				{ !visible.length && <p>Aucun créneau sur cette période. Ajoutez une séance ou changez de semaine.</p> }
				{ visible.map(({
					session: s, outing: o,
				}) =>
					o ?
						<div className="hb-item" key={`club${o.id}`}>
							<div className="hb-between">
								<div>
									<span className="hb-chip">Club</span>
									<h3 className="my-1">{ o.name }</h3>
									<small>
										{ dateLabel(o.start) } · { practices[o.activity] }
									</small>
								</div>
								<Button
									tone="secondary"
									onClick={() => edit(sessionFor(o.start, o.activity, 45, o.name.slice(0, 100), o.id))}
								>
									<Link2 size={16} />
									Associer une séance
								</Button>
							</div>
						</div> :
						<div className="hb-item" key={s.id}>
							<div className="hb-between">
								<div className="hb-list">
									<div className="hb-row">
										<strong>{ s.name }</strong>
										<span className="hb-chip">
											{ s.result ?
												s.result.indoor ?
													"En intérieur" :
													"Réalisée" :
												s.start < now ?
													"À reprogrammer" :
													"Prévue" }
										</span>
										{ s.event &&
											<Link className="text-sapphire" to={`/balades/${s.event}`}>
												Sortie du club →
											</Link> }
									</div>
									<small>
										{ dateLabel(s.start) } · { practices[s.activity] } · { kinds[s.kind] }{ " " }
										{ s.target && shown(s.target, units[s.kind]) }
									</small>
									<small>
										{ s.blocks
											.map(b => `${b.repeat} × ${b.unit === "seconds" ? duration(b.target) : length(b.target)}`)
											.join(" · ") }
									</small>
								</div>
								<div className="hb-row">
									{ s.result ?
										<Button tone="secondary" onClick={() => open(s.id)}>
											Bilan
										</Button> :
										<>
											<Button tone="secondary" onClick={() => edit(s)}>
												Modifier ou déplacer
											</Button>
											<button
												type="button"
												className="text-red ui-trigger p-3"
												disabled={busy}
												aria-label="Supprimer la séance"
												onClick={async () => {
													if (
														await ask({
															title: "Supprimer cette séance ?",
															description: s.name,
															action: "Supprimer",
															danger: true,
														})
													) {
														await send({
															action: "removeSession",
															id: s.id,
														});
													}
												}}
											>
												<Trash2 size={16} />
											</button>
										</> }
								</div>
							</div>
						</div>) }
				<small>Sur Android, ouvrez la fiche de la séance pour la suivre à vélo ou en intérieur.</small>
			</Card>
		</>
	);
}
