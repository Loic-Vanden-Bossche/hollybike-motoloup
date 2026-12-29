import {
	useEffect, useState,
} from "preact/hooks";
import {
	Flag, MapPin, TriangleAlert, Users,
} from "lucide-preact";
import { Button } from "../../components/Button/Button";
import { Field } from "../../club/shared";
import { paces } from "../board";
import { useEventDecision } from "../EventDecision";
import {
	Intent, Operations, Requests,
} from "./Requests";
import { Meeting } from "./Meeting";
import {
	Branch, label, nameOf, permissions, Programme, readiness, situation, when,
} from "./model";

export function Regroupement(props: Programme & { intent?: Intent }) {
	const {
		coord, me, start, intent,
	} = props;
	const [selected, select] = useState<number>();
	const choices = coord.branches.filter(b => me.organizer || b.members.includes(me.id));
	const current = choices.find(b => b.id === selected) ??
		choices.find(b => intent && b.members.includes(intent.target)) ??
		choices.find(b => b.members.includes(me.id)) ?? choices[0];
	useEffect(() => { select(undefined); }, [intent]);
	return (
		<>
			{ choices.length > 1 &&
				<Field name="Mon groupe">
					<select value={current.id} onChange={e => select(Number(e.currentTarget.value))}>
						{ choices.map(b =>
							<option key={b.id} value={b.id}>
								{ label(b) } · { paces[b.pace] } · { readiness[b.ready] }
							</option>) }
					</select>
				</Field> }
			{ coord.branches.length > 0 && !current ?
				<p>Choisissez votre départ dans le programme pour retrouver les consignes de votre groupe.</p> :
				<Checkpoint key={current?.id} {...props} branch={current}/> }
			{ current &&
				<>
					<Requests {...props}/>
					<Operations key={`${current.id}-${intent?.kind}-${intent?.target}`} {...props} branch={current} intent={intent}/>
					{ me.organizer && choices.length > 1 &&
						<details>
							<summary>État des départs · { choices.filter(b => b.ready === "ready" || b.ready === "go").length }/{ choices.length } prêts</summary>
							<div className="hb-list">
								{ choices.map(b =>
									<button type="button" className="hb-item" key={b.id} onClick={() => select(b.id)}>
										<strong>{ label(b) }</strong>
										<span>{ readiness[b.ready] }{ b.reason && ` · ${b.reason}` }{ b.updated && ` · ${when(b.updated, start)}` }</span>
									</button>) }
							</div>
						</details> }
					<details><summary>Rendez-vous et horaires d’arrivée</summary><div className="hb-list"><Meeting {...props}/></div></details>
				</> }
		</>
	);
}

function Checkpoint(props: Programme & { branch?: Branch }) {
	const {
		coord, board, me, start, branch,
	} = props;
	const [missing, filter] = useState(false);
	const {
		active, counts, away, detached, pending, paused, help, plan, latest,
	} = situation(board, coord, branch);
	const manager = branch ? permissions(branch, me).canManage : me.organizer || me.duty !== "rider";
	const received = counts.rows.find(row => row.member.id === me.id);
	const at = (value: number) => when(value, start);
	const expected = branch?.depart;
	const route = board.steps.find(s => s.id === (branch?.step ?? active?.step));
	const bike = (branch?.activity ?? route?.activity ?? "moto") !== "moto";
	const place = active?.name || branch?.meeting || "Prochain regroupement";
	return (
		<section className="hb-item">
			{ branch && <span className="ride-kicker">{ label(branch) } · { paces[branch.pace] }</span> }
			<h3 className="hb-row"><MapPin size={16}/>{ place }{ expected && ` · Départ ${at(expected)}` }</h3>
			{ branch && <p>Jonction · { branch.meeting } à { at(branch.at) }</p> }
			{ branch?.closed && <strong role="alert" className="text-red">Départ fermé · { branch.closed }</strong> }
			{ coord.briefing && <p className="whitespace-pre-line">{ coord.briefing }</p> }
			{ latest && <p>Consigne · { latest.text } <small>{ at(latest.at) }</small></p> }
			{ plan ?
				<p className="font-semibold">Plan B · version { plan.version } · { plan.meeting } · { plan.confirmed.includes(me.id) ? "Mon choix confirmé" : "À confirmer" }</p> :
				route && <p>Itinéraire · { route.name }</p> }
			<div className="hb-row tabular-nums">
				<span className="hb-chip"><Users/>{ counts.present } sur { counts.expected } personnes</span>
				<span className="hb-chip">{ counts.bikesHere } sur { counts.bikes } { bike ? "vélos" : "motos" }</span>
			</div>
			{ received && <p>Ma présence · { received.state === "here" ? "Reçue" : received.state === "left" ? "Parti de mon côté" : received.state === "meet" ? "Prochain arrêt" : paused.has(me.id) ? "En pause" : "Pas de réponse" }</p> }
			{ help.length > 0 &&
				<strong className="hb-row text-red"><TriangleAlert size={16}/>{ help.length } demande{ help.length > 1 && "s" } d’aide en cours · Assistance</strong> }
			{ away.map(r => <p key={r.id} className="text-yellow">{ r.members.length } personnes rejoignent à { r.meeting }</p>) }
			{ detached.has(me.id) && <p>Votre retour reste à pointer.</p> }
			{ manager && paused.size > 0 && <p>En pause · { [...paused].map(id => nameOf(board, id)).join(", ") }</p> }
			{ manager && pending.length > 0 &&
				<>
					<Button tone="secondary" onClick={() => filter(!missing)}>
						{ missing ? "Masquer les réponses manquantes" : "Voir les réponses manquantes" } · { pending.length }
					</Button>
					{ missing && <ul className="list-disc pl-5">{ pending.map(m => <li key={m.id}>{ m.name }</li>) }</ul> }
				</> }
			<div className="hb-between border-t border-surface-2/50 pt-2">
				<small>Fin prévue · { at(board.finish) }{ board.finish > board.originalFinish && " (prolongée)" }</small>
				<small>Mon partage GPS · limite à { at(board.sharingUntil) }</small>
			</div>
			{ branch && !branch.closed && <GreenLight {...props} branch={branch} away={detached.size}/> }
		</section>
	);
}

function GreenLight({
	branch, board, me, start, send, locked, away,
}: Programme & {
	branch: Branch;
	away: number;
}) {
	const [blocking, block] = useState(false);
	const {
		ask, dialog,
	} = useEventDecision();
	const {
		lead, sweep,
	} = permissions(branch, me);
	return (
		<div className="hb-list">
			{ dialog }
			<strong className={branch.ready === "ready" || branch.ready === "go" ? "text-teal" : "text-yellow"}>
				{ readiness[branch.ready] }{ branch.reason && ` · ${branch.reason}` }{ branch.updated && ` · ${when(branch.updated, start)}` }
			</strong>
			{ (sweep || !branch.sweep && me.organizer) &&
				<>
					<div className="hb-row">
						<Button
							disabled={locked || away > 0 || branch.ready === "ready"} onClick={() => send({
								action: "ready",
								branch: branch.id,
								state: "ready",
							})}
						>Mon groupe est prêt
						</Button>
						<Button disabled={locked} tone="secondary" onClick={() => block(!blocking)}>Signaler un blocage</Button>
					</div>
					{ blocking &&
						<form
							className="hb-list" onSubmit={async (e) => {
								e.preventDefault();
								const text = String(new FormData(e.currentTarget).get("reason") ?? "").trim();
								if (text && await send({
									action: "ready",
									branch: branch.id,
									state: "blocked",
									text,
								})) { block(false); }
							}}
						>
							<Field name="Ce qui manque"><input name="reason" maxLength={120} required/></Field>
							<Button type="submit" disabled={locked}>Prévenir l’ouvreur</Button>
						</form> }
				</> }
			{ lead && branch.ready === "ready" &&
				<Button
					disabled={locked || away > 0}
					onClick={async () => {
						if (await ask({
							title: "Donner le départ ?",
							description: `${label(branch)} · Les membres recevront votre décision. Prochaine jonction à ${branch.meeting}.`,
							action: "Donner le départ",
						})) {
							await send({
								action: "go",
								branch: branch.id,
							});
						}
					}}
				><Flag size={16}/>Donner le départ
				</Button> }
			<small>Ouvreur · { nameOf(board, branch.lead) }{ branch.sweep && ` • Serre-file · ${nameOf(board, branch.sweep)}` }</small>
		</div>
	);
}
