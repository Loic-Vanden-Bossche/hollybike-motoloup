import { useState } from "preact/hooks";
import {
	Flag, MapPin, Pencil, Plus, Route, Users,
} from "lucide-preact";
import { Button } from "../../components/Button/Button";
import { TrackMap } from "../../journey/TrackMap";
import {
	activityOf, effort, practices,
} from "../../club/activities";
import { Field } from "../../club/shared";
import { EEventStatus } from "../../types/EEventStatus";
import { distance } from "../alternative";
import { paces } from "../board";
import { useEventDecision } from "../EventDecision";
import { DepartureMap } from "./DepartureMap";
import { Meeting } from "./Meeting";
import {
	Branch, BranchInput, canChoose, crew, kinds, label, letter, localInput, nameOf, Schedule, when,
} from "./model";

export function Departures(props: Schedule) {
	const {
		coord, board, me, steps, start, send, locked,
	} = props;
	const { branches } = coord;
	const [draft, edit] = useState<{
		version: number;
		branch?: Branch
	}>();
	const [focused, select] = useState<number>();
	const [detail, inspect] = useState<number>();
	const [closing, close] = useState(false);
	const {
		ask, dialog,
	} = useEventDecision();
	const mine = branches.find(b => b.members.includes(me.id));
	const current = branches.find(b => b.id === focused) ?? mine ?? branches[0];
	const stage = steps.find(s => s.id === current?.step);
	const common = steps.find(s => s.id === coord.commonStep);
	const ready = board.group.phase === EEventStatus.Now;
	const solo = crew(board.group.members, me.id).length === 1;
	const eligible = !me.pilot && (!mine || mine.lead !== me.id && mine.sweep !== me.id && solo);
	async function choose(branch: Branch) {
		const action = branch.kind === "short" ? "Choisir la boucle courte" : branch.kind === "long" ? "Choisir la boucle longue" : "Choisir ce départ";
		const people = crew(board.group.members, me.id);
		if (await ask({
			title: `${action} ?`,
			description:
				<>
					<p>{ label(branch) } · { practices[branch.activity] }</p><p>Prochaine pause · { branch.meeting } à { when(branch.at, start) }</p>
					{ people.length > 1 && <p>Équipage · { people.map(m => m.name).join(" et ") }</p> }
					<p>Votre guidage en cours restera inchangé.</p>
				</>,
			action: "Confirmer le choix",
		})) {
			await send({
				action: "choose",
				branch: branch.id,
			});
		}
	}
	if (draft && me.organizer) {
		return <BranchForm {...props} draft={draft} cancel={() => edit(undefined)}/>;
	}
	return (
		<>
			{ dialog }
			<div className="hb-between">
				<div><span className="ride-kicker">Programme</span><h3>Départs et embranchements</h3></div>
				{ me.organizer && steps.length > 0 &&
					<Button disabled={locked} onClick={() => edit({ version: coord.version })}><Plus size={16}/>Ajouter un départ</Button> }
			</div>
			{ !branches.length &&
				<p>{ me.organizer ?
					"Préparez chaque tracé dans Itinéraire. Associez ensuite un départ à chaque étape d’approche ou créez deux boucles de longueurs différentes." :
					"Aucun départ distinct pour le moment." }
				</p> }
			{ current &&
				<>
					<DepartureMap branches={branches} steps={steps} common={coord.commonStep} active={current.id}/>
					<div className="hb-grid" role="group" aria-label="Départs et boucles">
						{ branches.map(b =>
							<button
								type="button" className="hb-item" aria-pressed={b.id === current.id} key={b.id}
								onClick={() => { select(b.id); close(false); }}
							>
								<span className="hb-between">
									<strong>{ letter(b.id) } · { b.name }</strong>
									<span className="tabular-nums text-teal font-bold">{ when(b.depart, start) }</span>
								</span>
								<span>{ kinds[b.kind] } · { practices[b.activity] }</span>
								<small>{ b.meters == null ? "Distance inconnue" : distance(b.meters) } · { b.climb == null ? "Montée inconnue" : `+${b.climb} m` } · Effort { b.effort ? effort[b.effort] : "inconnu" }</small>
								<span className="hb-row"><MapPin size={16}/>{ b.meeting } · { when(b.at, start) }</span>
								{ b.closed && <strong className="text-red">Fermé · { b.closed }</strong> }
								{ b.id === mine?.id && <span className="hb-chip"><Flag/>Mon départ</span> }
							</button>) }
					</div>
					<section className="hb-item">
						<div className="hb-between">
							<h3>{ label(current) } · { paces[current.pace] }</h3>
							{ current.lead > 0 && <span className="hb-chip"><Users/>{ current.members.length } inscrit{ current.members.length > 1 && "s" }</span> }
						</div>
						<strong className="hb-row"><Route size={16}/>{ stage?.name || stage?.journey.name || "Étape indisponible" }</strong>
						{ current.lead > 0 && <p>Ouvreur · { nameOf(board, current.lead) }{ current.sweep && ` • Serre-file · ${nameOf(board, current.sweep)}` }</p> }
						<div className="hb-row">
							{ canChoose(current, mine) && eligible && (current.activity === "moto" || solo) &&
								<Button disabled={locked} onClick={() => choose(current)}>
									{ current.kind === "short" ? "Choisir la boucle courte" : current.kind === "long" ? "Choisir la boucle longue" : "Choisir ce départ" }
								</Button> }
							{ mine && current.id !== mine.id && <Button tone="secondary" onClick={() => { select(mine.id); close(false); }}>Voir mon départ</Button> }
							{ stage?.journey.file &&
								<Button tone="secondary" onClick={() => inspect(detail === current.id ? undefined : current.id)}>
									{ detail === current.id ? "Masquer la carte" : "Voir le tracé" }
								</Button> }
							{ me.organizer &&
								<>
									<Button
										tone="secondary" disabled={locked} onClick={() => edit({
											branch: current,
											version: coord.version,
										})}
									><Pencil size={15}/>Modifier
									</Button>
									{ current.closed ?
										<Button
											tone="secondary" disabled={locked} onClick={() => send({
												action: "close",
												branch: current.id,
												text: "",
											})}
										>Rouvrir
										</Button> :
										<Button tone="danger" disabled={locked} onClick={() => close(!closing)}>Fermer ce départ</Button> }
								</> }
						</div>
						{ me.organizer && closing && !current.closed &&
							<form
								key={current.id} className="hb-list"
								onSubmit={async (e) => {
									e.preventDefault();
									const text = String(new FormData(e.currentTarget).get("reason")).trim();
									if (text && await send({
										action: "close",
										branch: current.id,
										text,
									})) { close(false); }
								}}
							>
								<Field name="Motif de la fermeture"><input name="reason" maxLength={120} required/></Field>
								<Button type="submit" tone="danger" disabled={locked}>Confirmer la fermeture</Button>
							</form> }
						{ detail === current.id && <TrackMap file={stage?.journey.file} loading={false}/> }
					</section>
					{ common && <p className="hb-row"><Flag size={16}/>Étape commune · { common.name || common.journey.name }</p> }
					{ !ready && <small>Les pointages et les transferts s’ouvriront pendant la sortie.</small> }
					<Meeting {...props}/>
				</> }
		</>
	);
}

function BranchForm({
	coord, board, steps, start, locked, send, draft, cancel,
}: Schedule & {
	draft: {
		version: number;
		branch?: Branch
	};
	cancel: () => void;
}) {
	const { branch } = draft;
	const [step, select] = useState(branch?.step ?? steps.find(s => s.id !== coord.commonStep)?.id);
	const [lead, setLead] = useState(branch?.lead ?? 0);
	const [sweep, setSweep] = useState(branch?.sweep ?? 0);
	const [error, fail] = useState("");
	const { members } = board.group;
	const taken = new Set(coord.branches.filter(b => b.id !== branch?.id).flatMap(b => b.members));
	const available = members.filter(m => !m.pilot && !taken.has(m.id) && m.id !== coord.volunteer);
	const ongoing = board.group.phase === EEventStatus.Now;
	const stale = coord.version !== draft.version;
	const route = steps.find(s => s.id === step);
	return (
		<form
			className="hb-item"
			onSubmit={async (e) => {
				e.preventDefault();
				const data = new FormData(e.currentTarget);
				const value = (key: string) => String(data.get(key) ?? "").trim();
				const depart = new Date(value("depart")).getTime();
				const at = new Date(value("at")).getTime();
				if (!value("city") || !value("meeting")) { return fail("Indiquez le départ et le lieu de jonction."); }
				if (!(at > depart)) { return fail("La jonction doit avoir lieu après le départ."); }
				if (activityOf(route?.activity) === "moto" && value("kind") === "summit") { return fail("Choisissez un tracé à vélo pour un regroupement au sommet."); }
				if (lead === sweep) { return fail("Choisissez deux responsables différents."); }
				const ids = ongoing && branch ? branch.members : data.getAll("members").map(Number);
				if (activityOf(route?.activity) !== "moto" && [
					...ids,
					lead,
					sweep,
				].some(id => crew(members, id).length > 1)) { return fail("Un équipage avec passager doit suivre une étape à moto."); }
				if (!stale && step != null && await send({
					action: "branch",
					id: branch?.id,
					name: value("city"),
					kind: value("kind") as BranchInput["kind"],
					step,
					pace: value("pace") as BranchInput["pace"],
					depart,
					meeting: value("meeting"),
					at,
					lead,
					sweep: sweep || undefined,
					members: [
						...new Set([
							...ids,
							lead,
							...sweep ? [sweep] : [],
						]),
					],
					order: Number(value("order")) - 1,
				})) { cancel(); }
			}}
		>
			<h3>{ branch ? "Modifier le départ" : "Ajouter un départ" }</h3>
			<div className="hb-grid">
				<Field name="Ville ou nom du départ"><input name="city" defaultValue={branch?.name} required maxLength={120}/></Field>
				<Field name="Embranchement">
					<select name="kind" defaultValue={branch?.kind ?? "approach"}>
						{ Object.entries(kinds).map(([v, name]) => <option key={v} value={v}>{ name }</option>) }
					</select>
				</Field>
				<Field name="Étape à suivre">
					<select required value={step} onChange={e => select(Number(e.currentTarget.value))}>
						{ steps.filter(s => s.id !== coord.commonStep).map(s =>
							<option key={s.id} value={s.id}>{ s.name || s.journey.name } · { practices[activityOf(s.activity)] }</option>) }
					</select>
				</Field>
				<Field name="Rythme">
					<select name="pace" defaultValue={branch?.pace ?? "main"}>
						{ Object.entries(paces).map(([v, name]) => <option key={v} value={v}>{ name }</option>) }
					</select>
				</Field>
				<Field name="Départ"><input name="depart" type="datetime-local" required defaultValue={localInput(branch?.depart ?? start)}/></Field>
				<Field name="Ordre d’affichage"><input name="order" type="number" min={1} required defaultValue={(branch?.order ?? coord.branches.length) + 1}/></Field>
				<Field name="Première jonction"><input name="meeting" required maxLength={120} defaultValue={branch?.meeting ?? coord.meeting ?? ""}/></Field>
				<Field name="Heure de jonction"><input name="at" type="datetime-local" required defaultValue={localInput(branch?.at ?? coord.at ?? start + 3600000)}/></Field>
				<Field name="Ouvreur">
					<select required value={lead || ""} onChange={e => setLead(Number(e.currentTarget.value))}>
						<option value="">Choisir</option>
						{ available.map(m => <option key={m.id} value={m.id} disabled={m.id === sweep}>{ m.name }</option>) }
					</select>
				</Field>
				<Field name="Serre-file">
					<select value={sweep} onChange={e => setSweep(Number(e.currentTarget.value))}>
						<option value={0}>Aucun</option>
						{ available.map(m => <option key={m.id} value={m.id} disabled={m.id === lead}>{ m.name }</option>) }
					</select>
				</Field>
			</div>
			{ route && <small>{ route.name || route.journey.name } · { route.journey.totalDistance == null ? "Distance inconnue" : distance(route.journey.totalDistance) }</small> }
			{ ongoing && branch ? <small>Pendant la sortie, utilisez Répartir pour transférer un équipage avec son accord.</small> :
				<fieldset className="hb-grid">
					<legend className="font-semibold">Équipages disponibles</legend>
					{ available.map(m =>
						<label key={m.id} className="flex items-center min-h-11">
							<input type="checkbox" name="members" value={m.id} defaultChecked={branch?.members.includes(m.id)}/>
							{ crew(members, m.id).map(p => p.name).join(" et ") }
						</label>) }
				</fieldset> }
			{ !available.length && <p role="status">Aucun ouvreur disponible. Inscrivez un pilote ou libérez un responsable dans un autre départ.</p> }
			<small>Les responsables et les passagers liés sont inclus automatiquement.</small>
			{ (error || stale) && <p role="alert" className="text-red">{ stale ? "Le groupe a changé. Revenez au programme pour vérifier sa composition." : error }</p> }
			<div className="hb-row">
				<Button type="button" tone="secondary" onClick={cancel}>Retour</Button>
				<Button type="submit" disabled={locked || stale || !lead || !route}>Enregistrer le départ</Button>
			</div>
		</form>
	);
}
