import {
	agendaPosition, withAgenda,
} from "../portal/model";
import { useState } from "preact/hooks";
import {
	ArrowLeft, RefreshCw,
} from "lucide-preact";
import {
	Link, Navigate, useParams, useSearchParams,
} from "react-router-dom";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import { usePanel } from "../portal/usePanel";
import {
	dateLabel, Feedback, Field, Tabs,
} from "../club/shared";
import { practices } from "../club/activities";
import { useUser } from "../user/useUser";
import { EUserScope } from "../types/EUserScope";
import { Review } from "./Review";
import { Observations } from "./Observations";
import {
	Rehearsal, Report,
} from "./Rehearsal";
import { Slots } from "./Slots";
import {
	View, Send, Route, timedStops,
} from "./model";

export default function Workshop() {
	const { id } = useParams();
	const { user } = useUser();
	return id && /^\d+$/.test(id) ?
		<EventWorkshop key={`${id}-${user?.id}`} id={Number(id)} /> :
		<Navigate replace to="/balades" />;
}
type Tab = "review" | "notes" | "weather" | "rehearsal" | "report";
function EventWorkshop({ id }: { id: number }) {
	const { user } = useUser();
	const [params, change] = useSearchParams();
	const selected = Number(params.get("step"));
	const [selection, select] = useState("");
	const path = `/events/${id}/workshop`;
	const {
		data: view, send, busy, status, refresh,
	} = usePanel<View>(path);
	const tab = (params.get("tab") as Tab) ?? "review";
	const [conflict, alert] = useState(false);
	const write: Send = async (body) => {
		const result = await send(body, (code) => {
			alert(code === 409);
			return code === 409;
		});
		if (result) { alert(false); }
		return result;
	};
	const office = user?.scope !== EUserScope.User && params.get("origine") !== "membre";
	const base = office ? `/events/${id}` : withAgenda(`/balades/${id}`, agendaPosition(params));
	const step = view?.steps.find(s => s.id === selected) ?? view?.steps[0];
	if (!view || !step) {
		return (
			<div className="hb-stack">
				<Link to={base} className="text-teal">
					Retour à la sortie
				</Link>
				{ view ? <p>Ajoutez d’abord une étape au programme.</p> : <Feedback status={status} retry={refresh} /> }
			</div>
		);
	}
	const published = view.phase === "Pending" || view.phase === "Scheduled";
	const tabs = {
		review: "Contributions",
		notes: "Observations",
		weather: "Créneaux météo",
		...view.manager && published ? { rehearsal: "Aperçu du programme" } : {},
		...view.report ? { report: "Prévu et réalisé" } : {},
	};
	const active = Object.prototype.hasOwnProperty.call(tabs, tab) ? tab : "review";
	const part = {
		view,
		step,
		path,
		send: write,
		busy,
	};
	const chosen = step.proposals.find(p => `p${p.id}` === selection);
	const candidates = [
		step.current,
		chosen?.route,
		...step.proposals
			.filter(p => p.id !== chosen?.id && ["pending", "approved"].includes(p.state))
			.map(p => p.route),
	];
	const routes = candidates
		.filter((r): r is Route => !!r && r.lines.length === 1 && r.lines[0].length > 1 && !!r.minutes)
		.slice(0, 3)
		.map(r => ({
			name: r.name,
			shape: r.lines[0],
			seconds: r.minutes! * 60,
			stops: timedStops(r),
			pause: r.pauses.reduce((sum, n) => sum + n, 0),
		}));
	function focus(step: number, tab: string) {
		const next = new URLSearchParams(params);
		next.set("step", String(step));
		next.set("tab", tab);
		change(next, { replace: true });
	}
	function selectStep(next: number) {
		focus(next, active);
		select("");
	}
	return (
		<div className="hb-stack hb-enter">
			<div className="hb-between">
				<Link className="hb-row text-teal font-semibold" to={base}>
					<ArrowLeft size={17} />
					{ view.name }
				</Link>
				<Button tone="secondary" disabled={busy} onClick={refresh}>
					<RefreshCw size={16} />
					Actualiser
				</Button>
			</div>
			<div className="hb-between">
				<div>
					<h1 className="text-xl sm:text-2xl font-bold">L’atelier de parcours</h1>
					<small>
						{ dateLabel(view.start) } · { view.manager ? "Responsable" : "Participant" }
					</small>
				</div>
				{ active !== "rehearsal" && active !== "report" &&
					<Field name="Étape du programme">
						<select value={step.id} disabled={busy} onChange={e => selectStep(+e.currentTarget.value)}>
							{ view.steps.map((s, i) =>
								<option key={s.id} value={s.id}>
									{ i + 1 }. { s.name } · { practices[s.activity] }
								</option>) }
						</select>
					</Field> }
			</div>
			<Tabs
				items={tabs as Record<string, string>}
				current={active}
				onSelect={(v) => {
					if (!busy && active !== v) { focus(step.id, v); }
				}}
			/>
			{ conflict &&
				<div role="alert" className="hb-item text-yellow">
					<strong>Cette étape a changé depuis votre dernière lecture.</strong>
					<p>
						Comparez les versions actualisées avant de décider. Votre action n’a pas remplacé le travail d’un autre
						membre.
					</p>
				</div> }
			{ active === "review" && <Review key={step.id} {...part} selection={selection} select={select} /> }
			{ active === "notes" && <Observations key={step.id} {...part} /> }
			{ active === "rehearsal" && view.manager && <Rehearsal path={path} view={view} /> }
			{ active === "report" && view.report && <Report {...part} choose={selectStep} /> }
			{ active === "weather" &&
				<Card className="hb-stack">
					{ routes.length ?
						<Slots key={step.id} routes={routes} start={view.start} /> :
						<p>Le calcul demande un tracé continu et une durée de route connue.</p> }
					<small>
						Jusqu’à trois tracés continus de cette étape. Si un horaire de pause manque, le temps de pause est
						réparti sur le trajet.
					</small>
				</Card> }
		</div>
	);
}
