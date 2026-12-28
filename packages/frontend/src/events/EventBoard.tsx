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

export const plannedTabs = {
	people: "Présences",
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
	self: number;
	active: boolean;
	tab: Exclude<keyof typeof groupTabs, "people">;
	onChange?: () => void;
}

export function EventBoard({
	event, self, active, tab, onChange,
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

	const me = data?.group.members.find(m => m.id === self);
	if (!data || !me) { return <Feedback status={status} retry={refresh}/>; }
	const props = {
		me,
		data,
		busy,
		send,
	};
	return (
		<section className="hb-stack">
			<div className="hb-between">
				<h3>{ groupTabs[tab] } de la sortie</h3>
				<Button tone="secondary" disabled={busy} onClick={refresh}><RefreshCw size={16}/>Actualiser</Button>
			</div>
			{ status !== 200 &&
				<p role="alert" className="text-red">Dernière mise à jour impossible. Actualisez pour vérifier les informations.</p> }
			{ tab === "messages" && <Messages {...props}/> }
			{ tab === "timing" && active && <EndTime {...props} current={status === 200}/> }
			{ tab === "plan" && active && <PlanB {...props} event={event}/> }
			{ tab === "stops" && active && <RollCall {...props}/> }
			{ tab === "incidents" && active && <Assistance {...props} current={status === 200}/> }
		</section>
	);
}
