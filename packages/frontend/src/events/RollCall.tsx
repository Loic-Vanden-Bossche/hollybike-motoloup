import {
	useState, useEffect,
} from "preact/hooks";
import {
	Users, Bike,
} from "lucide-preact";
import { toast } from "react-toastify";
import {
	dateLabel, Field,
} from "../club/shared";
import { Button } from "../components/Button/Button";
import { useEventDecision } from "./EventDecision";
import {
	BoardProps, duties, paces, Pace,
} from "./board";
import {
	attendance, canMark, Stop, StopState, stopStates,
} from "./stopAttendance";

export function RollCall(props: BoardProps) {
	const {
		me, busy, data, send,
	} = props;
	const [name, rename] = useState("");
	const [step, select] = useState("");
	const [stopped, setStopped] = useState(false);
	const [history, show] = useState<number>();
	const active = data.stops.find(s => !s.closed);
	useEffect(() => {
		const reset = () => { if (document.hidden) { setStopped(false); } };
		document.addEventListener("visibilitychange", reset);
		return () => document.removeEventListener("visibilitychange", reset);
	}, []);
	useEffect(() => {
		if (!active) { setStopped(false); }
	}, [active?.id]);
	const past = data.stops.filter(s => s.closed);
	const previous = past.find(s => s.id === history);
	return (
		<>
			<small>Comptez les membres à chaque pause, indépendamment du partage GPS et du pointage au départ.</small>
			{ (me.organizer || active) &&
				<label className="flex items-center min-h-11 font-semibold">
					<input type="checkbox" checked={stopped} onChange={() => setStopped(!stopped)}/>Je suis à l’arrêt
				</label> }
			{ active ?
				<Checkpoint key={active.id} stop={active} stopped={stopped} {...props}/> :
				<>
					<p>Aucun appel en cours.</p>
					{ me.organizer &&
						<form
							className="hb-item"
							onSubmit={async (e) => {
								e.preventDefault();
								if (!stopped || !name.trim()) { return; }
								if (await send({
									action: "startStop",
									text: name.trim(),
									step: step ? Number(step) : undefined,
								})) {
									rename("");
									select("");
								}
							}}
						>
							<Field name="Nom de la pause">
								<input required maxLength={100} disabled={busy} value={name} onInput={e => rename(e.currentTarget.value)} placeholder="Ex. Belvédère de La Grave"/>
							</Field>
							{ data.steps.length > 0 &&
								<Field name="Étape">
									<select disabled={busy} value={step} onChange={e => select(e.currentTarget.value)}>
										<option value="">Sans étape</option>
										{ data.steps.map(s => <option key={s.id} value={s.id}>{ s.name }</option>) }
									</select>
								</Field> }
							<Button type="submit" disabled={!stopped || !name.trim()} loading={busy}>Ouvrir l’appel</Button>
						</form> }
				</> }
			{ past.length > 0 &&
				<Field name="Appels clôturés">
					<select value={history ?? ""} onChange={e => show(Number(e.currentTarget.value) || undefined)}>
						<option value="">Choisir une pause</option>
						{ past.map(s => <option key={s.id} value={s.id}>{ s.name } · { dateLabel(s.at) }</option>) }
					</select>
				</Field> }
			{ previous && <Checkpoint key={previous.id} stop={previous} stopped={false} {...props}/> }
		</>
	);
}

function Checkpoint({
	stop, stopped, data, busy, me, send,
}: BoardProps & {
	stop: Stop;
	stopped: boolean;
}) {
	const [pace, select] = useState<Pace>();
	const {
		ask, dialog,
	} = useEventDecision();
	const { members } = data.group;
	const counts = attendance(members, stop, pace);
	const step = data.steps.find(s => s.id === stop.step);
	async function close() {
		const all = attendance(members, stop);
		const waiting = all.expected - all.present;
		if (await ask({
			title: "Clôturer l’appel ?",
			description: `Tous rythmes confondus, ${waiting} personne${waiting > 1 ? "s" : ""} encore attendue${waiting > 1 ? "s" : ""}. Les pointages de cette pause seront définitifs.`,
			action: "Clôturer",
		}) && await send({
			action: "endStop",
			id: stop.id,
		})) { toast.success("Appel clôturé"); }
	}
	return (
		<section className="hb-list">
			{ dialog }
			<div className="hb-between">
				<h3>{ stop.name }</h3>
				<span className="hb-chip">{ stop.closed ? "Clôturé" : "Appel en cours" }</span>
			</div>
			<small>{ step && `${step.name} · ` }{ dateLabel(stop.at) }</small>
			<Field name="Rythme">
				<select value={pace ?? ""} onChange={e => select(e.currentTarget.value as Pace || undefined)}>
					<option value="">Tous les rythmes</option>
					{ Object.entries(paces).map(([v, name]) =>
						members.some(m => m.pace === v) && <option key={v} value={v}>{ name }</option>) }
				</select>
			</Field>
			<div className="hb-row tabular-nums" role="status">
				<span className="hb-chip"><Users/>{ counts.present }/{ counts.expected } personnes</span>
				<span className="hb-chip"><Bike/>{ counts.bikesHere }/{ counts.bikes } motos</span>
			</div>
			<small>Sur place / attendus. Seuls les pilotes comptent pour les motos. Les départs et les membres qui rejoignent au prochain arrêt sont exclus du total attendu.</small>
			{ counts.rows.map(row =>
				<AttendanceRow
					key={`${row.member.id}-${row.version}`} row={row} stop={stop.id} busy={busy} send={send}
					editable={!stop.closed && canMark(me, row.member)} stopped={stopped}
				/>) }
			{ me.organizer && !stop.closed &&
				<Button tone="secondary" disabled={busy || !stopped} onClick={close}>Clôturer l’appel</Button> }
		</section>
	);
}

function AttendanceRow({
	row, stop, busy, send, editable, stopped,
}: Pick<BoardProps, "busy" | "send"> & {
	row: ReturnType<typeof attendance>["rows"][number];
	stop: number;
	editable: boolean;
	stopped: boolean;
}) {
	const {
		member, state, version,
	} = row;
	const [sending, mark] = useState<StopState>();
	const [failed, fail] = useState<StopState>();
	async function set(next: StopState) {
		if (!stopped || !editable || busy) { return; }
		fail(undefined);
		mark(next);
		if (!await send({
			action: "mark",
			id: stop,
			target: member.id,
			state: next,
			version,
		})) { fail(next); }
		mark(undefined);
	}
	return (
		<div className="hb-item">
			<div className="hb-between">
				<strong>{ member.name }</strong>
				<b className={state === "pending" ? "text-yellow" : "text-teal"}>{ stopStates[state] }</b>
			</div>
			<small>
				{ paces[member.pace] } · { member.pilot ? "Passager" : duties[member.duty] }
				{ version > 0 && " · Pointage enregistré" }
			</small>
			{ editable &&
				<div role="group" aria-label={`Pointage de ${member.name}`} className="hb-tabs">
					{ (Object.keys(stopStates) as StopState[]).map(value =>
						<button
							key={value} type="button" className="min-h-11" aria-pressed={value === state}
							onClick={() => set(value)} disabled={!stopped || busy || value === state}
						>
							{ stopStates[value] }
						</button>) }
				</div> }
			{ sending && <p role="status">Envoi en cours · { stopStates[sending] } en attente de confirmation</p> }
			{ failed && <p role="alert" className="text-red">Pointage « { stopStates[failed] } » non confirmé. Actualisez avant de réessayer.</p> }
		</div>
	);
}
