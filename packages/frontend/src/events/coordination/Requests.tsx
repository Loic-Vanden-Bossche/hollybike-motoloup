import { useState } from "preact/hooks";
import {
	ArrowRight, Handshake,
} from "lucide-preact";
import { Button } from "../../components/Button/Button";
import { Field } from "../../club/shared";
import { useEventDecision } from "../EventDecision";
import {
	Branch, crew, label, localInput, nameOf, permissions, Programme, Request, situation, when,
} from "./model";

const actions = {
	relay: "Proposer la relève",
	detach: "Créer un détachement",
	transfer: "Demander le transfert",
};
export type Intent = {
	kind: Request["kind"];
	target: number;
};
export function Requests(props: Programme & { inbox?: boolean }) {
	const {
		coord, board, me, locked, send, start, inbox,
	} = props;
	const {
		ask, dialog,
	} = useEventDecision();
	const branch = (id?: number | null) => coord.branches.find(b => b.id === id);
	const people = (members: number[]) => members.map(id => nameOf(board, id)).join(", ");
	const visible = coord.requests.filter(r => !inbox || r.pending.includes(me.id));
	if (!visible.length) { return null; }
	return (
		<section className="hb-list">
			{ dialog }
			<h3 className="hb-row"><Handshake size={18}/>{ inbox ? "Votre accord est demandé" : "Suivi des équipages" }</h3>
			{ visible.map((r) => {
				const origin = branch(r.branch);
				const to = branch(r.to);
				const canManage = origin && permissions(origin, me).canManage;
				const answer = r.pending.includes(me.id);
				const title = r.kind === "detach" ? "Détachement" : r.kind === "relay" ? "Relève" : "Transfert";
				return (
					<div key={r.id} className="hb-item">
						<div className="hb-between">
							<strong>{ title } · { people(r.members) }</strong>
							<span className="hb-chip">{ r.pending.length ? "Accord en attente" : "En cours" }</span>
						</div>
						<p className="hb-row">{ origin && label(origin) }{ to && <><ArrowRight size={16}/>{ label(to) }</> }</p>
						{ to && <p>Prochain arrêt · { to.meeting } à { when(to.at, start) }</p> }
						{ r.until && <strong>Jusqu’à { when(r.until, start) }</strong> }
						{ origin && r.kind === "relay" && <Tasks {...props} branch={origin}/> }
						{ r.text && <p>{ r.text }</p> }
						{ r.meeting && <p>Retour à pointer · { r.meeting }</p> }
						{ r.pending.length > 0 && <small>Accords attendus · { people(r.pending) }</small> }
						{ answer &&
							<div className="hb-row">
								<Button
									disabled={locked} onClick={() => send({
										action: "answer",
										id: r.id,
										value: true,
									})}
								>{ r.kind === "relay" ? "Accepter la relève" : "Accepter le transfert" }
								</Button>
								<Button
									disabled={locked} tone="secondary" onClick={() => send({
										action: "answer",
										id: r.id,
										value: false,
									})}
								>Refuser
								</Button>
							</div> }
						{ r.kind === "detach" && canManage &&
							<Button
								disabled={locked} tone="secondary" onClick={async () => {
									if (await ask({
										title: "Pointer le retour ?",
										description: `Confirmez la présence de ${people(r.members)} à ${r.meeting}.`,
										action: "Confirmer le retour",
									})) {
										await send({
											action: "rejoin",
											id: r.id,
										});
									}
								}}
							>Pointer le retour
							</Button> }
						{ r.kind === "relay" && (me.organizer || origin?.lead === me.id || !r.pending.length && r.members.includes(me.id)) &&
							<Button
								tone="secondary" disabled={locked} onClick={() => send({
									action: "endRelay",
									id: r.id,
								})}
							>{ r.pending.length ? "Retirer la proposition" : "Terminer la relève" }
							</Button> }
					</div>
				);
			}) }
		</section>
	);
}

function Tasks({
	board, coord, branch,
}: Programme & { branch: Branch }) {
	const {
		help, pending, plan,
	} = situation(board, coord, branch);
	const missing = plan && branch.members.filter(id => !plan.confirmed.includes(id));
	return (
		<div className="hb-list">
			<strong>Tronçon à guider · { board.steps.find(s => s.id === branch.step)?.name ?? branch.name } → { branch.meeting }</strong>
			{ plan && <p>Plan B · version { plan.version } · { missing?.length } confirmations en attente</p> }
			<small>{ pending.length } réponse{ pending.length > 1 && "s" } en attente · { help.length } demande{ help.length > 1 && "s" } d’aide en cours</small>
		</div>
	);
}

export function Operations(props: Programme & {
	branch: Branch;
	intent?: Intent;
}) {
	const {
		branch, me, coord, board, start, locked, send, intent,
	} = props;
	const [draft, edit] = useState<Request["kind"] | undefined>(intent?.kind);
	const [target, setTarget] = useState(intent?.target ?? 0);
	const [other, setOther] = useState(0);
	const {
		ask, dialog,
	} = useEventDecision();
	const {
		canManage, lead,
	} = permissions(branch, me);
	if (!canManage) { return null; }
	const { members } = board.group;
	const occupied = new Set(coord.requests.flatMap(r => r.members));
	const available = members.filter(m => branch.members.includes(m.id) && !occupied.has(m.id) &&
		(draft === "detach" || !m.pilot && m.id !== branch.lead && m.id !== branch.sweep));
	const pilot = members.find(m => m.id === target)?.pilot ?? target;
	const person = draft === "detach" ? target : pilot;
	const selected = person && draft === "transfer" ? available.find(m => m.id === person) : available.find(m => m.id === person) ?? available[0];
	const people = selected && crew(members, selected.id).map(m => m.name).join(" et ");
	const branches = coord.branches.filter(b => b.id !== branch.id && !b.closed && b.activity === "moto" === (branch.activity === "moto"));
	const to = other ? branches.find(b => b.id === other) : branches[0];
	const mayRelay = (lead || me.organizer) && !branch.closed && !coord.requests.some(r => r.kind === "relay" && r.branch === branch.id);
	return (
		<div className="hb-list">
			{ dialog }
			<div className="hb-row">
				{ (Object.keys(actions) as Request["kind"][]).map(k =>
					(k === "relay" ? mayRelay : k === "transfer" ? branches.length > 0 : !branch.closed) &&
					<Button key={k} disabled={locked} tone="secondary" onClick={() => edit(k === draft ? undefined : k)}>{ actions[k] }</Button>) }
			</div>
			{ draft &&
				<form
					className="hb-item" key={draft} onSubmit={async (e) => {
						e.preventDefault();
						if (!selected || locked || draft === "transfer" && !to) { return; }
						const form = new FormData(e.currentTarget);
						const action = actions[draft];
						const until = Date.parse(String(form.get("until")));
						const meeting = String(form.get("meeting") ?? "").trim();
						const text = String(form.get("text") ?? "").trim();
						const companion = Number(form.get("companion"));
						const description = draft === "relay" ? `${selected.name} guidera ${branch.name} jusqu’à ${when(until, start)} après acceptation.` :
							draft === "transfer" ? `${people} rejoindra ${label(to!)} après tous les accords. Prochain arrêt · ${to!.meeting}.` :
								`${people} avec ${nameOf(board, companion)}. Retour à pointer à ${meeting}.`;
						if (!await ask({
							title: `${action} ?`,
							description,
							action,
						})) { return; }
						const ids = {
							branch: branch.id,
							target: selected.id,
						};
						if (await send(draft === "relay" ? {
							...ids,
							action: "relay",
							until,
						} : draft === "transfer" ? {
							...ids,
							action: "transfer",
							to: to!.id,
						} : {
							...ids,
							action: "detach",
							companion,
							text,
							meeting,
						})) { edit(undefined); }
					}}
				>
					<h3>{ actions[draft] }</h3>
					{ !selected || draft === "transfer" && !to ? <p>Cet équipage ou cette destination n’est plus disponible. Vérifiez le départ actuel et les accords en attente.</p> :
						<>
							<Field name={draft === "relay" ? "Remplaçant" : "Équipage"}>
								<select required value={selected.id} onChange={e => setTarget(Number(e.currentTarget.value))}>
									{ available.map(m => <option value={m.id} key={m.id}>{ m.name }</option>) }
								</select>
							</Field>
							{ draft === "transfer" && to &&
											<>
												<strong>{ people }</strong>
												<Field name="Destination">
													<select value={to.id} onChange={e => setOther(Number(e.currentTarget.value))}>
														{ branches.map(b => <option key={b.id} value={b.id}>{ label(b) }</option>) }
													</select>
												</Field>
												<div className="hb-grid">
													{ [branch, to].map(b =>
														<div key={b.id} className="border-l-2 border-teal pl-3">
															<strong>{ label(b) }</strong><p>{ b.meeting } · { when(b.at, start) }</p>
														</div>) }
												</div>
												<small>Les équipiers et l’ouvreur d’arrivée doivent donner leur accord dans Messages.</small>
											</> }
							{ draft === "relay" &&
											<>
												<p>Ouvreur actuel · { nameOf(board, branch.lead) }</p>
												<Tasks {...props}/>
												<Field name="Fin de la relève">
													<input type="datetime-local" name="until" min={localInput(board.group.now + 60000)} max={localInput(board.finish)} defaultValue={localInput(Math.min(board.finish, board.group.now + 3600000))} required/>
												</Field>
												<small>Les commandes temporaires seront accessibles après acceptation, jusqu’à cette heure.</small>
											</> }
							{ draft === "detach" &&
											<>
												<Field name="Accompagnant">
													<select name="companion" required defaultValue="">
														<option value="">Choisir</option>
														{ available.filter(m => m.id !== selected.id).map(m => <option key={m.id} value={m.id}>{ m.name }</option>) }
													</select>
												</Field>
												<Field name="Motif"><input name="text" maxLength={120} required/></Field>
												<Field name="Point de retour"><input name="meeting" defaultValue={branch.meeting} maxLength={120} required/></Field>
												<small>Les équipages restent ensemble. Clôturer une demande d’aide ne pointe pas leur retour.</small>
											</> }
						</> }
					<div className="hb-row">
						<Button type="button" tone="secondary" onClick={() => { edit(undefined); setTarget(0); setOther(0); }}>Retour</Button>
						<Button type="submit" disabled={locked || !selected || draft === "transfer" && !to || draft === "relay" && !mayRelay}>{ actions[draft] }</Button>
					</div>
				</form> }
		</div>
	);
}
