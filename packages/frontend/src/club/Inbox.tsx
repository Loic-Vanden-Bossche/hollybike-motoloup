import {
	Bell, CheckCheck, Settings2,
} from "lucide-preact";
import {
	useEffect, useState,
} from "preact/hooks";
import {
	Link, useNavigate,
} from "react-router-dom";
import { toast } from "react-toastify";
import { useApi } from "../utils/useApi";
import { Card } from "../components/Card/Card";
import { Button } from "../components/Button/Button";
import {
	dateLabel, Feedback, Field, Tabs, useAction,
} from "./shared";

type Settings = {
	enabled: boolean;
	muted: string[];
	discreet: boolean;
	quiet: boolean;
	from: number;
	until: number;
	zone: string;
};
type InboxPage = {
	items: {
		id: number;
		created: number;
		seen: boolean;
		notice: {
			category: string;
			title: string;
			body: string;
			event?: number;
			screen?: "registration" | "welcome" | "saddles";
			due?: number;
			departure?: number;
		};
	}[];
	unread: number;
	through: number;
	next?: number;
	settings: Partial<Settings>;
	push: boolean;
	weatherAlerts: boolean;
};
const labels: Record<string, string> = {
	club: "Nouvelles sorties",
	changes: "Changements",
	registration: "Inscriptions",
	day: "La veille",
	hour: "Une heure avant",
	weather: "Météo de mes sorties",
	recap: "Bilans",
};
const defaults: Settings = {
	enabled: true,
	muted: [],
	discreet: false,
	quiet: false,
	from: 1320,
	until: 480,
	zone: "Europe/Paris",
};
const path = "/notifications/inbox";
const changed = "hollybike-inbox";

export function InboxLink() {
	const [key, reload] = useState(0);
	useEffect(() => {
		const refresh = () => {
			if (!document.hidden) {
				reload(v => v + 1);
			}
		};
		const id = setInterval(refresh, 60000);
		document.addEventListener("visibilitychange", refresh);
		window.addEventListener(changed, refresh);
		return () => {
			clearInterval(id);
			document.removeEventListener("visibilitychange", refresh);
			window.removeEventListener(changed, refresh);
		};
	}, []);
	const { data } = useApi<InboxPage>(`${path}?summary=true`, [key]);
	const n = data?.unread ?? 0;
	return (
		<Link
			to="/notifications"
			className="ui-trigger relative grid place-items-center size-11 shrink-0"
			aria-label={`Notifications · ${n} non lues`}
		>
			<Bell size={19} />
			{ n > 0 &&
				<b className="absolute -top-1 -right-1 rounded-full bg-teal text-mantle min-w-5 text-center text-xs p-0.5">
					{ n > 99 ? "99+" : n }
				</b> }
		</Link>
	);
}
const hhmm = (n: number) => `${String(Math.floor(n / 60)).padStart(2, "0")}:${String(n % 60).padStart(2, "0")}`;
export function Inbox() {
	const [page, setPage] = useState<number[]>([]);
	const [tick, refresh] = useState(0);
	const [mode, setMode] = useState<"all" | "unread">("all");
	const [prefs, edit] = useState<Settings>();
	const navigate = useNavigate();
	const {
		run, busy,
	} = useAction();
	const before = page[page.length - 1];
	const {
		data, status,
	} = useApi<InboxPage>(
		`${path}?unread=${mode === "unread"}${before ? `&before=${before}` : ""}`,
		[tick],
	);
	const reload = () => {
		refresh(n => n + 1);
		window.dispatchEvent(new Event(changed));
	};
	function change(action: string, id?: number, open = false) {
		if (action === "settings" && prefs?.quiet && prefs.from === prefs.until) {
			return toast.error("Choisissez deux heures différentes.");
		}
		run<{ event?: number }>(
			path,
			{
				action,
				id,
				through: data?.through,
				settings: action === "settings" ? prefs : undefined,
			},
			(res) => {
				if (action === "settings") {
					edit(undefined);
					toast.success("Préférences enregistrées");
				}
				if (action === "all") {
					setPage([]);
				}
				reload();
				if (open && res.event) {
					const screen = data?.items.find(i => i.id===id)?.notice.screen;
					navigate(screen ? `/balades/${res.event}#${screen}` : `/events/${res.event}`);
				}
			},
		);
	}
	if (!data) {
		return <Feedback status={status} retry={reload} />;
	}
	return (
		<div className="hb-stack hb-enter">
			<div className="hb-between">
				<Tabs
					items={{
						all: "Toutes",
						unread: `Non lues · ${data.unread}`,
					}}
					current={mode}
					onSelect={(v) => {
						setMode(v);
						setPage([]);
					}}
				/>
				<div className="hb-row">
					<Button tone="secondary" disabled={busy || !data.unread} onClick={() => change("all")}>
						<CheckCheck size={17} />
						Tout marquer comme lu
					</Button>
					<Button
						tone="secondary"
						onClick={() =>
							edit(prefs ?
								undefined :
								{
									...defaults,
									...data.settings,
								})}
					>
						<Settings2 size={17} />
						Préférences
					</Button>
				</div>
			</div>
			{ prefs &&
				<Card className="hb-stack">
					<h2>Alertes sur mes appareils</h2>
					<small>
						{ data.push ?
							"Ces choix concernent les alertes Android." :
							"Les envois Android ne sont pas activés sur ce serveur." }{ " " }
						Les notifications restent accessibles ici.
					</small>
					<div className="hb-grid">
						{ ([
							"enabled",
							"discreet",
							"quiet",
						] as const).map((k, i) =>
							<label key={k}>
								<input
									type="checkbox"
									checked={prefs[k]}
									onChange={() =>
										edit({
											...prefs,
											[k]: !prefs[k],
										})}
								/>
								{ [
									"Autoriser les alertes",
									"Masquer le contenu",
									"Heures silencieuses",
								][i] }
							</label>) }
					</div>
					{ prefs.quiet &&
						<div className="hb-grid">
							{ (["from", "until"] as const).map(k =>
								<Field key={k} name={k === "from" ? "Début" : "Fin"}>
									<input
										type="time"
										required
										value={hhmm(prefs[k])}
										onChange={(e) => {
											if (e.currentTarget.value) {
												edit({
													...prefs,
													[k]: e.currentTarget.valueAsNumber / 60000,
												});
											}
										}}
									/>
								</Field>) }
							<Field name="Fuseau horaire">
								<select
									value={prefs.zone}
									onChange={e =>
										edit({
											...prefs,
											zone: e.currentTarget.value,
										})}
								>
									{ [
										...new Set([
											prefs.zone,
											Intl.DateTimeFormat().resolvedOptions().timeZone,
											"Europe/Paris",
											"UTC",
											...(
												Intl as typeof Intl & { supportedValuesOf?: (key: string) => string[] }
											).supportedValuesOf?.("timeZone") ?? [],
										]),
									].map(z =>
										<option key={z}>{ z }</option>) }
								</select>
							</Field>
						</div> }
					<h3>Recevoir les alertes pour</h3>
					<div className="hb-grid">
						{ Object.entries(labels).filter(([k]) => k !== "weather" || data.weatherAlerts).map(([k, label]) =>
							<label key={k}>
								<input
									type="checkbox"
									checked={!prefs.muted.includes(k)}
									onChange={() =>
										edit({
											...prefs,
											muted: prefs.muted.includes(k) ? prefs.muted.filter(x => x !== k) : [...prefs.muted, k],
										})}
								/>
								{ label }
							</label>) }
					</div>
					<div className="hb-row">
						<Button loading={busy} onClick={() => change("settings")}>
							Enregistrer
						</Button>
						<Button tone="secondary" onClick={() => edit(undefined)}>
							Annuler
						</Button>
					</div>
				</Card> }
			<Card className="hb-list">
				{ !data.items.length &&
					<p role="status">
						{ mode === "unread" ? "Aucune notification non lue." : "Aucune notification sur cette page." }
					</p> }
				{ data.items.map(({
					id, seen, created, notice: n,
				}) =>
					<article key={id} className="hb-item" data-active={!seen}>
						<div className="hb-between">
							<div className="hb-row">
								<span className="hb-chip">{ labels[n.category] ?? "Sortie du club" }</span>
								{ !seen && <strong>Non lue</strong> }
							</div>
							<small>{ dateLabel(created) }</small>
						</div>
						<h3>{ n.title }</h3>
						<p>{ n.body }</p>
						{ n.due && <small>Échéance · { dateLabel(n.due) }</small> }
						{ n.departure && <small>Départ · { dateLabel(n.departure) }</small> }
						<div className="hb-between">
							{ n.event &&
								<button
									className="text-teal font-semibold"
									disabled={busy}
									onClick={() => change("read", id, true)}
								>
									Voir la sortie →
								</button> }
							<button
								className="text-subtext-0 text-sm py-2"
								disabled={busy}
								onClick={() => change(seen ? "unread" : "read", id)}
							>
								{ seen ? "Marquer comme non lue" : "Marquer comme lue" }
							</button>
						</div>
					</article>) }
				<div className="hb-between">
					{ before &&
						<Button tone="secondary" onClick={() => setPage(page.slice(0, -1))}>
							Plus récentes
						</Button> }
					<Button tone="secondary" onClick={reload}>
						Actualiser
					</Button>
					{ data.next &&
						<Button tone="secondary" onClick={() => setPage([...page, data.next!])}>
							Plus anciennes
						</Button> }
				</div>
			</Card>
		</div>
	);
}
