import {
	useEffect, useRef, useState,
} from "preact/hooks";
import { useNavigate } from "react-router-dom";
import { toast } from "react-toastify";
import {
	CalendarRange, Ship, TrainFront,
} from "lucide-preact";
import { Button } from "../components/Button/Button";
import {
	Field, problem,
} from "../club/shared";
import { practices } from "../club/activities";
import { api } from "../utils/useApi";
import { localMinute } from "../events/eventValues";
import {
	civil, zone, epoch, duration, clock, kinds, type Context, type Template, type Timing,
} from "./model";

export function useSimulation<T>(ctx?: Context) {
	const [result, set] = useState<T>();
	const [busy, wait] = useState(false);
	const pending = useRef<AbortController | null>(null);
	function clear() {
		pending.current?.abort();
		wait(false);
		set(undefined);
	}
	useEffect(() => () => pending.current?.abort(), []);
	async function simulate(body: object) {
		clear();
		const task = new AbortController();
		pending.current = task;
		wait(true);
		const response = await api<T>(ctx ? `/events/${ctx.view.event}/voyage` : "/voyage/split", {
			method: "POST",
			body: ctx ? {
				...body,
				revision: ctx.view.revision,
			} : body,
			parseDates: false,
			signal: task.signal,
		});
		if (task.signal.aborted) { return; }
		wait(false);
		if (!response.data) {
			toast.error(problem(response.status));
			if (response.status === 409) { ctx?.refresh(); }
			return;
		}
		set(response.data);
		return response.data;
	}
	return {
		result,
		busy,
		simulate,
		clear,
	};
}

export function Timetable({ ctx }: { ctx: Context }) {
	const options = ctx.slots.filter(s => s.kind === "train" || s.kind === "ferry");
	const [id, choose] = useState<number>();
	const service = options.find(s => s.id === id) ?? options[0];
	const {
		result, busy, simulate, clear,
	} = useSimulation<{ plans: Timing[] }>(ctx);
	if (!service) { return <p>Pour calculer l’heure de départ au plus tard, prévoyez un train ou un bac dans Réservations.</p>; }
	const Icon = service.kind === "train" ? TrainFront : Ship;
	return (
		<div className="hb-stack">
			<h2 className="hb-row">
				<Icon size={20} />
				Horaires · Calcul à rebours
			</h2>
			<p>
				Comparez les départs possibles sans modifier les rendez-vous ni les billets. Seuls les autres{ " " }
				{ service.kind === "train" ? "trains" : "bacs" } vers le même point de reprise sont proposés.
			</p>
			<form
				className="hb-item"
				onInput={clear}
				onSubmit={(e) => {
					e.preventDefault();
					const f = new FormData(e.currentTarget);
					const limit = epoch(String(f.get("limit")), service.offset);
					void simulate({
						action: "clock",
						id: service.id,
						limit,
						margin: Number(f.get("margin")),
					});
				}}
			>
				<div className="hb-grid">
					<Field name="Correspondance">
						<select
							value={service.id}
							onChange={(e) => {
								choose(+e.currentTarget.value);
								clear();
							}}
						>
							{ options.map(s =>
								<option key={s.id} value={s.id}>
									{ s.name } · { clock(s.start, s.offset) }
								</option>) }
						</select>
					</Field>
					<Field name={`Heure limite (${zone(service.offset)})`}>
						<input
							key={service.id}
							type="datetime-local"
							name="limit"
							defaultValue={civil(service.start, service.offset)}
							required
						/>
					</Field>
					<Field name="Sécurité (minutes)">
						<input name="margin" type="number" defaultValue="20" required min="0" max="1440" />
					</Field>
				</div>
				<Button type="submit" className="justify-self-start" loading={busy}>
					Fixer une heure limite
				</Button>
			</form>
			{ result &&
				<>
					{ result.plans.length === 1 && <p>Aucune autre liaison compatible n’est renseignée.</p> }
					<div className="hb-grid">
						{ result.plans.map((p, i) =>
							<div key={p.id} className="hb-item" data-active={i === 0}>
								<small>{ i === 0 ? "Choix simulé" : `Alternative ${i}` }</small>
								<h3>{ p.name }</h3>
								<span>Départ au plus tard</span>
								<strong className="text-teal">
									{ clock(p.start, p.steps[0]?.offset ?? ctx.day.offset, true) }
								</strong>
								<strong className={p.margin < 0 ? "text-red" : "text-teal"}>
									{ p.margin < 0 ? "Retard" : "Marge" } · { duration(Math.abs(p.margin)) }
								</strong>
								{ p.steps.map((s, k) =>
									<div key={k} className="hb-between border-t border-surface-1 pt-2">
										<strong>
											{ clock(s.start, s.offset) } · { s.name }
										</strong>
										<small>
											{ duration(s.minutes) } · pause { duration(s.pause) }
										</small>
									</div>) }
								<p>Limite · { clock(p.limit, p.offset, true) }</p>
								<p>Arrivée · { clock(p.arrival, p.endOffset, true) }</p>
								{ p.affected.length > 0 && <p className="text-yellow">À revoir · { p.affected.join(", ") }</p> }
							</div>) }
					</div>
				</> }
		</div>
	);
}

export function Reuse({ ctx }: { ctx: Context }) {
	const {
		busy, simulate, result,
	} = useSimulation<Template>(ctx);
	const navigate = useNavigate();
	const tomorrow = new Date();
	tomorrow.setDate(tomorrow.getDate() + 1);
	return (
		<div className="hb-stack">
			<h2 className="hb-row">
				<CalendarRange size={19} />
				Réutiliser le voyage
			</h2>
			<p>
				Le brouillon reprend les étapes, les horaires relatifs, les prestataires et les notes de terrain anonymisées à vérifier. Les participants,
				affectations, notes privées, documents, réservations, liens de suivi et règlements sont exclus.
			</p>
			{ !result ?
				<Button className="justify-self-start" loading={busy} onClick={() => simulate({ action: "template" })}>
					Créer un modèle de voyage
				</Button> :
				<>
					<div className="hb-grid">
						{ result.days.map(d =>
							<div className="hb-item" key={d.number}>
								<h3>
									Jour { d.number } · { d.steps } étape{ d.steps > 1 ? "s" : "" }
								</h3>
								{ d.services.map((s, i) =>
									<div key={i}>
										<strong>
											{ duration(s.minutes) } · { kinds[s.kind] }
										</strong>
										<p>
											{ practices[s.activity] } · { duration(s.duration) }
										</p>
									</div>) }
								{ !!d.checks && <p>Notes de terrain à vérifier · { d.checks }</p> }
								{ d.providers.length > 0 &&
									<p className="text-yellow">Prestataires à vérifier · { d.providers.join(", ") }</p> }
							</div>) }
					</div>
					<form
						className="hb-row"
						onSubmit={async (e) => {
							e.preventDefault();
							const view = await ctx.send({
								action: "reuse",
								date: new FormData(e.currentTarget).get("date"),
							});
							if (view?.created) { navigate(`/voyage/${view.created}`); }
						}}
					>
						<Field name="Premier jour du nouveau voyage">
							<input type="date" name="date" min={localMinute(tomorrow).slice(0, 10)} required />
						</Field>
						<Button type="submit" loading={ctx.busy}>
							Ouvrir un brouillon privé
						</Button>
					</form>
				</> }
		</div>
	);
}
