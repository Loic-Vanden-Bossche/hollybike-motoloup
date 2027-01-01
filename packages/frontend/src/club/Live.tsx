import { rideToolPath } from "./rideToolPath";
import {
	useEffect, useRef, useState,
} from "preact/hooks";
import { Link } from "react-router-dom";
import { toast } from "react-toastify";
import { api } from "../utils/useApi";
import { backendBaseUrl } from "../config";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import { useEventDecision } from "../events/EventDecision";
import { EEventStatus } from "../types/EEventStatus";
import type { TEventDetail } from "../types/TEventDetail";
import type { TEventParticipation } from "../types/TEventParticipation";
import type { TList } from "../types/TList";
import { useTheme } from "../theme/context";
import {
	Screen, Point, themeOptions,
} from "./mapBridge";
import { readLine } from "./routePlan";

type Fix = {
	id: number;
	time: number;
	name: string;
	point: Point;
	speed: number
};
type LiveScreen = Screen & {
	syncEvent: (data: { positions: Fix[] }) => void;
	fit: () => void
};
function Live({ detail }: { detail: TEventDetail }) {
	const {
		dark, palette,
	} = useTheme();
	const { id } = detail.event;
	const step = detail.journey_steps.find(s => s.is_current);
	const [generation, reload] = useState(0);
	const [status, set] = useState("Connexion…");
	const [data, show] = useState<Fix[]>([]);
	const [frame, ready] = useState<LiveScreen>();
	const [mapError, fail] = useState(false);
	const [mapReady, setMapReady] = useState(false);
	const [now, clock] = useState(Date.now);
	useEffect(() => {
		const ctl = new AbortController();
		const { signal } = ctl;
		const names = new Map<number, string>();
		const fixes = new Map<number, Fix>();
		let ws: WebSocket | undefined;
		let expiry: number | undefined;
		const update = () => {
			const time = Date.now();
			for (const fix of fixes.values()) { if (time - fix.time > 60000) { fixes.delete(fix.id); } }
			show([...fixes.values()]);
			clock(time);
		};
		function disconnect() {
			clearInterval(expiry);
			fixes.clear();
			update();
			const socket = ws;
			ws = undefined;
			socket?.close();
		}
		async function start() {
			try {
				set("Connexion…");
				for (let i = 0; ; i++) {
					const r = await api<TList<TEventParticipation>>(
						`/events/${ id }/participations?sort=username.asc&per_page=50&page=${ i}`,
						{ signal },
					);
					if (signal.aborted || document.hidden) { return; }
					if (!r.data) { throw Error(); }
					for (const p of r.data.data) { names.set(p.user.id, p.user.username); }
					if (i + 1 >= r.data.total_page || !r.data.data.length) { break; }
				}
				const url = new URL(`${backendBaseUrl }/connect`, location.href);
				url.protocol = url.protocol === "https:" ? "wss:" : "ws:";
				const channel = `event/${ id}`;
				const socket = new WebSocket(url);
				ws = socket;
				socket.onopen = () => {
					const token = localStorage.getItem("token");
					if (!token || signal.aborted || socket !== ws) {
						socket.close();
						return;
					}
					socket.send(JSON.stringify({
						channel,
						data: {
							type: "subscribe",
							token,
						},
					}));
				};
				socket.onmessage = ({ data }) => {
					if (signal.aborted || ws !== socket) { return; }
					try {
						const msg = JSON.parse(data);
						if (msg.channel?.replace(/^\//, "") !== channel) { return; }
						const p = msg.data;
						if (p.type === "subscribed") {
							if (!p.subscribed) {
								disconnect();
								set("Accès refusé.");
								return;
							}
							set("En direct");
							expiry = window.setInterval(update, 5000);
						} else if (p.type === "stop-receive-user-position") {
							fixes.delete(p.user);
							update();
						} else if (p.type === "receive-user-position" && names.has(p.user)) {
							const time = Date.parse(p.time);
							const previous = fixes.get(p.user);
							if (
								!Number.isFinite(time) ||
								time > Date.now() + 3000 ||
								previous && previous.time >= time ||
								!Number.isFinite(p.latitude) ||
								!Number.isFinite(p.longitude) ||
								Math.abs(p.latitude) > 90 ||
								Math.abs(p.longitude) > 180
							) { return; }
							fixes.set(p.user, {
								id: p.user,
								name: names.get(p.user)!,
								time,
								speed: Math.max(0, Number(p.speed) || 0),
								point: [p.longitude, p.latitude],
							});
							update();
						}
					} catch {
						/* Ignore unrelated or malformed frames. */
					}
				};
				socket.onclose = () => {
					if (socket === ws) {
						disconnect();
						set("Connexion interrompue.");
					}
				};
			} catch {
				if (!signal.aborted) { set("Suivi indisponible."); }
			}
		}
		function visibility() {
			if (document.hidden) {
				disconnect();
				set("Suivi suspendu.");
			} else { reload(n => n + 1); }
		}
		document.addEventListener("visibilitychange", visibility);
		void start();
		return () => {
			document.removeEventListener("visibilitychange", visibility);
			ctl.abort();
			disconnect();
		};
	}, [id, generation]);
	useEffect(() => {
		if (!frame) { return; }
		if (!frame.openRide || !frame.syncEvent || !frame.fit) {
			fail(true);
			return;
		}
		const ctl = new AbortController();
		const { signal } = ctl;
		let timer: number | undefined;
		fail(false);
		void (async () => {
			try {
				const line = step?.journey.file ? await readLine(step, signal).catch(() => null) : null;
				if (signal.aborted) { return; }
				if (
					!frame.openRide(
						{
							points: line?.points ?? [],
							metrics: [],
						},
						{
							...themeOptions(frame, !dark, palette.maps),
							title: detail.event.name,
							event: {
								positions: [],
								photos: [],
							},
						},
					)
				) { throw Error(); }
				let attempts = 0;
				timer = window.setInterval(() => {
					if (frame.document.getElementById("loading")?.hidden) {
						clearInterval(timer);
						frame.syncEvent({ positions: latest.current });
						frame.fit();
						setMapReady(true);
					} else if (++attempts > 100) {
						clearInterval(timer);
						fail(true);
					}
				}, 150);
			} catch {
				if (!signal.aborted) { fail(true); }
			}
		})();
		return () => {
			ctl.abort();
			clearInterval(timer);
		};
	}, [frame]);
	const latest = useRef<Fix[]>([]);
	useEffect(() => {
		latest.current = data;
		if (mapReady) { frame?.syncEvent({ positions: data }); }
	}, [data, frame]);
	return (
		<>
			<div className="hb-between">
				<strong role="status">
					{ status } · { data.length } position{ data.length > 1 ? "s" : "" }
				</strong>
				<div className="hb-row">
					<Button tone="secondary" onClick={() => reload(v => v + 1)}>
						Reconnecter
					</Button>
					<Button
						tone="secondary"
						disabled={!mapReady}
						onClick={() => frame?.fit()}
					>
						Recentrer
					</Button>
				</div>
			</div>
			<small>Uniquement les positions partagées depuis moins d’une minute. Aucun relevé GPS du navigateur.</small>
			<div className="hb-row">
				{ data.map(p =>
					<span key={p.id} className="hb-chip">
						{ p.name } · il y a { Math.max(0, Math.floor((now - p.time) / 1000)) } s
					</span>) }
			</div>
			{ mapError ?
				<div className="hb-row" role="status">
					Carte indisponible.
					<Button
						tone="secondary" onClick={() => {
							ready(undefined);
							fail(false);
						}}
					>Réessayer
					</Button>
				</div> :
				<iframe
					className="hb-maps"
					title="Position du groupe"
					src={`${rideToolPath}index.html`}
					onLoad={e => ready(e.currentTarget.contentWindow as LiveScreen)}
				/> }
		</>
	);
}
export function RideSession({
	detail, onChange,
}: {
	detail: TEventDetail;
	onChange: () => void
}) {
	const [open, toggle] = useState(false);
	const [busy, wait] = useState(false);
	const { dark } = useTheme();
	const {
		ask, dialog,
	} = useEventDecision();
	const {
		event, callerParticipation: caller,
	} = detail;
	if (!caller) { return null; }
	const current = event.status === EEventStatus.Now;
	const rows = caller.stepJourneys?.length ? caller.stepJourneys : [
		{
			...caller,
			stepId: undefined,
		},
	];
	const records = rows.filter(r => r.journey || r.hasRecordedPositions);
	if (!current && !records.length) { return null; }
	async function change(reset: boolean, stepId?: number) {
		const confirmed = await ask(reset ?
			{
				title: "Réinitialiser mon trajet ?",
				description: "Les données de ce trajet seront supprimées. Cette opération est définitive.",
				action: "Réinitialiser",
				danger: true,
			} :
			{
				title: "Terminer mon trajet ?",
				description:
					"Terminez d’abord l’enregistrement sur votre téléphone. Le trajet sera calculé à partir des positions déjà reçues.",
				action: "Terminer",
			});
		if (!confirmed || busy) { return; }
		wait(true);
		const path =
			`/events/${ event.id }${stepId ? `/journey-steps/${ stepId}` : "" }/participations/me/journey/`;
		const res = await api(path + (reset ? "reset" : "terminate"), { method: reset ? "PATCH" : "POST" });
		wait(false);
		if (res.status === 204 || res.status === 201) {
			onChange();
			toast.success(reset ? "Trajet réinitialisé" : "Trajet terminé");
		} else { toast.error(res.message || "Impossible de mettre à jour le trajet."); }
	}
	return (
		<Card className="hb-stack">
			{ dialog }
			<div className="hb-between">
				<h2>{ current ? "Suivi de la sortie" : "Mes trajets" }</h2>
				{ current && <Button onClick={() => toggle(!open)}>{ open ? "Fermer le suivi" : "Suivre le groupe" }</Button> }
			</div>
			{ current && open && <Live key={String(dark) + detail.current_step_id} detail={detail} /> }
			{ records.map((r) => {
				const step = detail.journey_steps.find(s => s.id === r.stepId);
				return (
					<div key={r.stepId ?? 0} className="hb-between">
						<strong>{ step?.name || step?.journey.name || "Mon trajet" }</strong>
						<div className="hb-row">
							{ r.journey ?
								<Link to={`/user-journey/${ r.journey.id}`}>Voir le débrief</Link> :
								<Button disabled={busy} onClick={() => change(false, r.stepId)}>
									Terminer mon trajet
								</Button> }
							{ current &&
								<Button tone="secondary" disabled={busy} onClick={() => change(true, r.stepId)}>
									Réinitialiser
								</Button> }
						</div>
					</div>
				);
			}) }
		</Card>
	);
}
