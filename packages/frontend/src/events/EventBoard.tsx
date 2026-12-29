import {
	useCallback, useEffect, useRef, useState,
} from "preact/hooks";
import { toast } from "react-toastify";
import { RefreshCw } from "lucide-preact";
import { api } from "../utils/useApi";
import { Button } from "../components/Button/Button";
import {
	Feedback, problem,
} from "../club/shared";
import type {
	Board, BoardRequest,
} from "./board";
import { Messages } from "./Messages";
import { RollCall } from "./RollCall";
import { Assistance } from "./Assistance";
import { PlanB } from "./PlanB";
import { EndTime } from "./EndTime";
import { useCoordination } from "./coordination/useCoordination";
import { Departures } from "./coordination/Departures";
import { Regroupement } from "./coordination/Regroupement";
import { MealCounts } from "./coordination/Meeting";
import {
	Intent, Requests,
} from "./coordination/Requests";
import type { Step } from "../club/routePlan";
import { EEventStatus } from "../types/EEventStatus";

export const plannedTabs = {
	people: "Présences",
	departures: "Départs",
	messages: "Messages",
	plan: "Plan B",
	timing: "Horaires",
};

export const groupTabs = {
	...plannedTabs,
	stops: "Regroupements",
	incidents: "Assistance",
};

interface Props {
	event: number;
	steps: Step[];
	start: number;
	intent?: Intent;
	self: number;
	active: boolean;
	tab: Exclude<keyof typeof groupTabs, "people">;
	onChange?: () => void;
}

export function EventBoard({
	event, self, active, tab, onChange, steps, start, intent,
}: Props) {
	const path = `/events/${event}/group/board`;
	const [data, setData] = useState<Board>();
	const [status, setStatus] = useState(0);
	const [busy, setBusy] = useState(false);
	const read = useRef<AbortController | null>(null);
	const writing = useRef(false);
	const mounted = useRef(true);
	const accept = useCallback((response: {
		status: number;
		data?: Board
	}) => {
		const board = response.data;
		if (board?.group.self === self && board.group.members.some(m => m.id === self)) {
			setStatus(200);
			setData(board);
			return true;
		}
		const error = board ? 403 : response.status;
		if (error === 401 || error === 403 || error === 404) {
			setData(undefined);
		}
		setStatus(error);
		return false;
	}, [self]);

	const refresh = useCallback(async () => {
		if (writing.current || document.hidden) { return; }
		read.current?.abort();
		const controller = new AbortController();
		read.current = controller;
		// All dates are milliseconds. A message or a poll option can itself be ISO text.
		const result = await api<Board>(path, {
			signal: controller.signal,
			parseDates: false,
		});
		if (!controller.signal.aborted) { accept(result); }
	}, [path, accept]);

	useEffect(() => {
		mounted.current = true;
		return () => { mounted.current = false; };
	}, []);
	useEffect(() => {
		if (!active) { return; }
		const visibility = () => {
			if (document.hidden) { read.current?.abort(); } else { void refresh(); }
		};
		void refresh();
		const timer = window.setInterval(refresh, 15000);
		document.addEventListener("visibilitychange", visibility);
		return () => {
			read.current?.abort();
			clearInterval(timer);
			document.removeEventListener("visibilitychange", visibility);
		};
	}, [active, refresh]);

	async function send(body: BoardRequest) {
		if (!mounted.current || writing.current || !active) { return false; }
		writing.current = true;
		setBusy(true);
		read.current?.abort();
		let conflict = false;
		try {
			const result = await api<Board>(path, {
				method: "PATCH",
				parseDates: false,
				body,
			});
			if (!mounted.current) { return false; }
			if (result.data) {
				const accepted = accept(result);
				if (accepted && body.action === "extend") { onChange?.(); }
				return accepted;
			}
			conflict = result.status === 409;
			if (result.status !== 400 && !conflict) { accept(result); }
			toast.error(result.status === 409 ?
				body.action === "remind" ?
					"Relance déjà envoyée ou annonce modifiée. Attendez 15 minutes entre deux relances." :
					"Les informations ont changé. Vérifiez la dernière version avant de réessayer." :
				problem(result.status));
			return false;
		} finally {
			writing.current = false;
			if (mounted.current) {
				setBusy(false);
				if (conflict) {
					void refresh();
					if (body.action === "extend") { onChange?.(); }
				}
			}
		}
	}

	const [stopped, setStopped] = useState(false);
	useEffect(() => {
		setStopped(false);
		const reset = () => { if (document.hidden) { setStopped(false); } };
		document.addEventListener("visibilitychange", reset);
		return () => document.removeEventListener("visibilitychange", reset);
	}, [
		active,
		tab,
		data?.stops.find(s => !s.closed)?.id,
	]);
	const canWrite = status === 200 && !busy && (data?.group.phase === EEventStatus.Scheduled || data?.group.phase === EEventStatus.Now && stopped);
	const coordination = useCoordination(event, active, data?.group.now, refresh, canWrite);
	const me = data?.group.members.find(m => m.id === self);
	if (!data || !me) { return <Feedback status={status} retry={refresh}/>; }
	const { coord } = coordination;
	const ongoing = data.group.phase === EEventStatus.Now;
	const planned = data.group.phase === EEventStatus.Scheduled;
	const locked = !canWrite || coordination.busy || coordination.status !== 200;
	const programme = coord && {
		coord,
		steps,
		start,
		board: data,
		me,
		locked,
		send: coordination.send,
	};
	const props = {
		me,
		data,
		busy: busy || coordination.busy,
		send,
	};
	if (coord?.mealOnly) {
		return (
			<div className="hb-stack">
				<MealCounts coord={coord} start={start}/>
				<Button tone="secondary" onClick={refresh}>Actualiser</Button>
			</div>
		);
	}
	const inbox = programme?.coord.requests.some(r => r.pending.includes(self));
	return (
		<section className="hb-stack">
			<div className="hb-between">
				<h3>{ groupTabs[tab] } de la sortie</h3>
				<Button tone="secondary" disabled={busy} onClick={refresh}><RefreshCw size={16}/>Actualiser</Button>
			</div>
			{ status !== 200 &&
				<p role="alert" className="text-red">Dernière mise à jour impossible. Actualisez pour vérifier les informations.</p> }
			{ programme && coordination.status !== 200 && <p role="alert" className="text-red">État du groupe non confirmé. Actualisez avant de continuer.</p> }
			{ ongoing && (tab === "stops" || tab === "departures" || tab === "messages" && inbox) &&
				<label className="flex items-center min-h-11 font-semibold">
					<input type="checkbox" checked={stopped} onChange={() => setStopped(!stopped)}/>Je suis à l’arrêt
				</label> }
			{ tab === "departures" && (ongoing || planned) && (programme ?
				<Departures {...programme}/> : <Feedback status={coordination.status} retry={refresh}/>) }
			{ tab === "messages" && ongoing && programme && <Requests {...programme} inbox/> }
			{ tab === "messages" && <Messages {...props} branches={coord?.branches}/> }
			{ tab === "timing" && active && <EndTime {...props} current={status === 200}/> }
			{ tab === "plan" && active && <PlanB {...props} event={event}/> }
			{ tab === "stops" && active && ongoing &&
				<>
					{ programme && <Regroupement {...programme} intent={intent}/> }
					<RollCall {...props} stopped={stopped} coord={coord}/>
				</> }
			{ tab === "incidents" && active && <Assistance {...props} current={status === 200}/> }
		</section>
	);
}
