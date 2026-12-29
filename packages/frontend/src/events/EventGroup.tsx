import {
	useAction, dateLabel, Tabs, Feedback,
} from "../club/shared";
import {
	EventBoard, groupTabs, plannedTabs,
} from "./EventBoard";
import {
	Group, Member, paces, duties, signals,
} from "./board";
import { EEventStatus } from "../types/EEventStatus";
import {
	useState, useRef, useEffect,
} from "preact/hooks";
import type { Step } from "../club/routePlan";
import { useCoordination } from "./coordination/useCoordination";
import { Departures } from "./coordination/Departures";
import type { Intent } from "./coordination/Requests";
import { toast } from "react-toastify";
import { Button } from "../components/Button/Button.tsx";
import { Modal } from "../components/Modal/Modal.tsx";
import {
	api, useApi,
} from "../utils/useApi.ts";
import { useEventDecision } from "./EventDecision.tsx";

export function EventGroup({
	id, refresh, onChange, steps, start, departures,
}: {
	id: number;
	steps: Step[];
	start: number;
	departures: number;
	refresh: boolean;
	onChange?: () => void
}) {
	const path = `/events/${id}/group`;
	const [tick, setTick] = useState(0);
	const section = useRef<HTMLDetailsElement>(null);
	const [intent, direct] = useState<Intent>();
	const [expanded, setExpanded] = useState(false);
	const [tab, setTab] = useState<keyof typeof groupTabs>("people");
	const {
		data: group, status,
	} = useApi<Group>(path, [
		id,
		refresh,
		tick,
	]);
	const [target, setTarget] = useState<Member>();
	const reload = () => setTick(t => t + 1);
	const draft = group?.phase === EEventStatus.Pending && group.members.some(m => m.id === group.self && m.organizer);
	const schedule = useCoordination(id, !!draft && expanded && tab === "departures", group?.now, reload);
	const loaded = !!group;
	useEffect(() => {
		if (!departures || !loaded || !section.current) { return; }
		direct(undefined);
		setTab("departures");
		section.current.open = true;
		section.current.scrollIntoView({ block: "start" });
	}, [departures, loaded]);
	const [busy, setBusy] = useState(false);
	const {
		ask, dialog,
	} = useEventDecision();
	const update = useAction();
	const [delay, setDelay] = useState("15");
	const change = (action: string, value: string, target?: number) =>
		update.run<Group>(
			path,
			{
				action,
				value,
				target,
				minutes: value === "late" ? Number(delay) : undefined,
			},
			() => setTick(t => t + 1),
			"PATCH",
		);
	if (!group) {
		return status === 0 ? null : <p role={"status"}>Groupe indisponible. Actualisez la sortie pour réessayer.</p>;
	}
	const {
		members, self,
	} = group;
	const me = members.find(m => m.id === self);
	const organizer = !!me?.organizer;
	const active = group.phase === EEventStatus.Scheduled || group.phase === EEventStatus.Now;
	const passenger = members.find(m => m.pilot === target?.id && m.pilot != null);
	const pilots = members.filter(m => m.id !== target?.id && m.branch === target?.branch && !m.pilot && !members.some(p => p.pilot === m.id && p.id !== target?.id));
	async function save(member: Member) {
		if (!organizer || busy) {
			return;
		}
		const duty = member.pilot ? "rider" : member.duty;
		const former =
			duty === "rider" ?
				undefined :
				members.find(m => m.id !== member.id && m.duty === duty && m.pace === member.pace);
		if (
			former &&
			!await ask({
				title: "Transférer le rôle ?",
				action: "Transférer",
				description: `${member.name} remplacera ${former.name} comme ${duties[duty].toLowerCase()} du groupe ${paces[member.pace]}.`,
			})
		) {
			return;
		}
		setBusy(true);
		try {
			const res = await api<Group>(path, {
				method: "PATCH",
				body: {
					action: "assign",
					target: member.id,
					duty,
					pace: member.pace,
					pilot: member.pilot ?? null,
					replace: former?.id,
				},
			});
			if (res.status === 200) {
				toast.success("Groupe mis à jour");
				onChange?.();
			} else {
				toast.error("Attribution impossible. Vérifiez la capacité et les binômes du groupe.");
			}
			setTarget(undefined);
			setTick(t => t + 1);
		} catch {
			toast.error("Connexion interrompue. Actualisez avant de réessayer.");
		} finally {
			setBusy(false);
		}
	}
	return (
		<details ref={section} className={"rounded-2xl border border-surface-2 mb-4 scroll-mt-24"} onToggle={e => setExpanded(e.currentTarget.open)}>
			<summary className={"p-4 font-semibold cursor-pointer"}>
				Groupe · Présences { members.filter(m => m.attendance === "here").length }/{ members.length }
			</summary>
			{ draft && me &&
				<div className="hb-stack px-4 pb-4">
					<Tabs
						items={{
							people: "Présences",
							departures: "Départs",
						}} current={tab === "departures" ? tab : "people"} onSelect={setTab}
					/>
					{ expanded && tab === "departures" && (schedule.coord ?
						<Departures
							coord={schedule.coord} board={{ group }} steps={steps} start={start} me={me}
							locked={schedule.busy || schedule.status !== 200} send={schedule.send}
						/> : <Feedback status={schedule.status} retry={reload}/>) }
				</div> }
			{ active &&
				<div className="hb-stack px-4 pb-4">
					{ group.phase === EEventStatus.Now ?
						<Tabs
							items={groupTabs} current={tab}
							onSelect={(value) => {
								direct(undefined);
								setTab(value);
								if (value === "people") { setTick(t => t + 1); }
							}}
						/> :
						<Tabs items={plannedTabs} current={tab === "incidents" || tab === "stops" ? "people" : tab} onSelect={setTab}/> }
					{ tab !== "people" &&
						<EventBoard steps={steps} start={start} intent={intent} key={`${id}-${self}`} event={id} self={self} active={expanded} tab={tab} onChange={onChange}/> }
				</div> }
			<div className={active && tab !== "people" || draft && tab === "departures" ? "hidden" : "px-4 pb-4 grid gap-3"}>
				<div className="hb-stack">
					<div className="hb-between">
						<strong>Mon groupe</strong>
						<Button tone="secondary" disabled={update.busy || busy} onClick={() => setTick(t => t + 1)}>
							Actualiser
						</Button>
					</div>
					{ group.phase !== EEventStatus.Pending &&
						<div className="hb-item">
							<div className="hb-row">
								<Button disabled={update.busy} onClick={() => change("attendance", "here")}>
									Je suis sur place
								</Button>
								<Button tone="secondary" disabled={update.busy} onClick={() => change("attendance", "pending")}>
									À confirmer
								</Button>
							</div>
							<form
								className="hb-row"
								onSubmit={(e) => {
									e.preventDefault();
									void change("attendance", "late");
								}}
							>
								<label>
									Retard{ " " }
									<input
										type="number"
										className="ui-control p-2 w-20"
										min={1}
										max={180}
										required
										value={delay}
										onInput={e => setDelay(e.currentTarget.value)}
									/>{ " " }
									min
								</label>
								<Button tone="secondary" disabled={update.busy}>
									Prévenir le groupe
								</Button>
							</form>
						</div> }
					{ group.phase === EEventStatus.Now &&
						<div className="hb-item">
							<strong>Mon statut · à l’arrêt</strong>
							<div className="hb-row">
								{ Object.entries({
									...signals,
									clear: "Effacer",
								}).map(([value, label]) =>
									<Button
										key={value}
										disabled={update.busy}
										tone="secondary"
										onClick={() => change("signal", value)}
									>
										{ label }
									</Button>) }
							</div>
							{ (me?.signal === "mechanical" || me?.signal === "fuel") &&
								<Button tone="secondary" onClick={() => setTab("incidents")}>Demander de l’aide</Button> }
						</div> }
				</div>
				{ members.map(m =>
					<div key={m.id} className={"flex items-center flex-wrap gap-2"}>
						<div className={"flex-1 min-w-32 break-words"}>
							<strong>{ m.name }</strong>
							<p className={"text-sm text-subtext-1"}>
								{ paces[m.pace] } · { m.pilot ? "Passager" : duties[m.branchDuty ?? m.duty] }
							</p>
							<p className={"text-sm text-teal"}>
								{ m.attendance === "late" ? "En retard" : m.attendance === "here" ? "Sur place" : "À confirmer" }
								{ m.signal && ` · ${signals[m.signal]}` }
							</p>
							{ m.arrival && <small>Arrivée estimée · { dateLabel(m.arrival) }</small> }
							{ m.reported && <small>Statut du { dateLabel(m.reported) }</small> }
						</div>
						{ organizer && m.id !== self && group.phase !== EEventStatus.Pending &&
							<Button
								tone="secondary"
								disabled={update.busy || busy}
								onClick={() => change("attendance", m.attendance === "here" ? "pending" : "here", m.id)}
							>
								{ m.attendance === "here" ? "Annuler le pointage" : "Pointer" }
							</Button> }
						{ organizer &&
							<Button tone={"secondary"} onClick={() => setTarget(m)}>
								Répartir
							</Button> }
					</div>) }
			</div>
			{ target &&
				<Modal
					visible
					setVisible={() => {
						if (!busy) {
							setTarget(undefined);
						}
					}}
					title={`Groupe de ${target.name}`}
				>
					<fieldset disabled={busy} className={"grid gap-4 min-w-0"}>
						<label>
							Équipage
							<select
								className={"ui-control w-full p-3"}
								value={target.pilot ?? ""}
								onChange={e =>
									setTarget({
										...target,
										pilot: Number(e.currentTarget.value) || null,
									})}
							>
								<option value={""}>Pilote</option>
								{ !passenger &&
									pilots.map(m =>
										<option key={m.id} value={m.id}>
											Passager de { m.name }
										</option>) }
							</select>
						</label>
						{ !target.pilot &&
							<>
								<label>
									Rythme
									<select
										className={"ui-control w-full p-3"}
										disabled={target.branch != null} value={target.pace}
										onChange={e =>
											setTarget({
												...target,
												pace: e.currentTarget.value as Member["pace"],
											})}
									>
										{ Object.entries(paces).map(([v, name]) =>
											<option key={v} value={v}>
												{ name }
											</option>) }
									</select>
								</label>
								<label>
									Rôle
									<select
										className={"ui-control w-full p-3"}
										value={target.duty}
										onChange={e =>
											setTarget({
												...target,
												duty: e.currentTarget.value as Member["duty"],
											})}
									>
										{ Object.entries(duties).map(([v, name]) =>
											<option key={v} value={v}>
												{ name }
											</option>) }
									</select>
								</label>
							</> }
						{ target.branch != null && <p>Le rythme et les responsables de ce départ se règlent dans Départs.</p> }
						{ passenger && <p>{ passenger.name } suivra le même rythme.</p> }
						<Button onClick={() => save(target)}>Enregistrer le groupe</Button>
						{ group.phase === EEventStatus.Now && target.branch &&
							<Button
								tone="secondary" onClick={() => {
									direct({
										target: target.id,
										kind: "transfer",
									});
									setTarget(undefined);
									setTab("stops");
								}}
							>Transférer l’équipage à la pause
							</Button> }
						{ group.phase === EEventStatus.Now && target.branch && !target.pilot &&
							<Button
								tone="secondary" onClick={() => {
									direct({
										target: target.id,
										kind: "relay",
									});
									setTarget(undefined);
									setTab("stops");
								}}
							>Proposer la relève
							</Button> }
					</fieldset>
				</Modal> }
			{ dialog }
		</details>
	);
}
