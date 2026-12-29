import {
	useState, useRef, useEffect,
} from "preact/hooks";
import { QRCodeSVG } from "qrcode.react";
import {
	CircleCheck, QrCode, Flag, HandHeart,
} from "lucide-preact";
import { toast } from "react-toastify";
import {
	dateLabel, Feedback, Field,
} from "../club/shared";
import { Button } from "../components/Button/Button";
import { useEventDecision } from "../events/EventDecision";
import {
	localMinute, instant,
} from "../events/eventValues";
import { useUser } from "../user/useUser";
import { backendBaseUrl } from "../config";
import { usePanel } from "./usePanel";
import {
	checkpointKey, countLabel,
} from "./model";

type Station = {
	id: number;
	name: string;
	clue?: string;
	code?: string;
	volunteer?: number;
	from?: number;
	until?: number;
	done: boolean;
	at?: number;
	expected: string[];
	visits: string[];
};
type RallyView = {
	manager: boolean;
	steps: Station[];
	team?: string;
	members: {
		member: number;
		name: string
	}[];
	teams: string[];
	points: number;
	help: number;
};
type Send = (body: object, fail?: (status: number) => boolean) => Promise<RallyView | undefined>;
type Props = {
	event: number;
	start: number;
	end: number
};
export function Rally(props: Props) {
	const [open, show] = useState(false);
	return (
		<details
			className="hb-stack rounded-2xl border border-surface-2 p-4 mb-4"
			onToggle={e => show(e.currentTarget.open)}
		>
			<summary>Programme · Rallye</summary>
			{ open && <Trail {...props} /> }
		</details>
	);
}

function Trail({
	event, start, end,
}: Props) {
	const {
		data, status, busy, refresh, send,
	} = usePanel<RallyView>(`/events/${event}/rally`);
	const {
		ask, dialog,
	} = useEventDecision();
	const [staff, appoint] = useState("");
	const { user } = useUser();
	// Recheck volunteer privileges when a shift starts or ends.
	useEffect(() => {
		const now = Date.now();
		const boundary = Math.min(...(data?.steps ?? []).flatMap(s => [s.from, s.until]).filter((t): t is number => !!t && t > now));
		if (!Number.isFinite(boundary)) {
			return;
		}
		const timer = setTimeout(refresh, Math.min(2147483647, boundary - now + 100));
		return () => clearTimeout(timer);
	}, [data, refresh]);
	if (!data || !user) {
		return <Feedback status={status} retry={refresh} />;
	}
	const {
		manager, team, steps,
	} = data;
	const next = steps.find(s => !s.done);
	const count = steps.filter(s => s.done).length;
	return (
		<div className="hb-stack">
			{ dialog }
			<div className="hb-between">
				<h3 className="hb-row">
					<Flag className="text-teal" size={18} />
					Rallye découverte
				</h3>
				<Button tone="secondary" disabled={busy} onClick={refresh}>
					Actualiser
				</Button>
			</div>
			{ manager &&
				<details>
					<summary>Créer une étape</summary>
					<form
						className="hb-list"
						onSubmit={async (e) => {
							e.preventDefault();
							const form = e.currentTarget;
							const f = new FormData(form);
							const from = instant(String(f.get("from")));
							const until = instant(String(f.get("until")));
							if (staff && (!from || !until || +until <= +from)) {
								return toast.error("Précisez le début et la fin de la permanence.");
							}
							if (
								await send({
									action: "add",
									name: String(f.get("name")).trim(),
									clue: String(f.get("clue")).trim(),
									volunteer: Number(staff) || undefined,
									from: from?.getTime(),
									until: until?.getTime(),
								})
							) {
								form.reset();
								appoint("");
								toast.success("Étape ajoutée");
							}
						}}
					>
						<Field name="Nom de l’étape">
							<input required name="name" maxLength={60} />
						</Field>
						<Field name="Énigme ou indice">
							<textarea required name="clue" maxLength={300} />
						</Field>
						<Field name="Bénévole">
							<select value={staff} onChange={e => appoint(e.currentTarget.value)}>
								<option value="">Poste autonome</option>
								{ data.members.map(m =>
									<option key={m.member} value={m.member}>
										{ m.name }
									</option>) }
							</select>
						</Field>
						{ staff &&
							<div className="hb-grid">
								<Field name="Début de permanence">
									<input required name="from" type="datetime-local" defaultValue={localMinute(new Date(start))} />
								</Field>
								<Field name="Fin de permanence">
									<input required name="until" type="datetime-local" defaultValue={localMinute(new Date(end))} />
								</Field>
							</div> }
						<Button type="submit" loading={busy}>
							Ajouter l’étape
						</Button>
					</form>
				</details> }
			{ !steps.length ?
				<small>Aucune étape prévue pour le moment.</small> :
				<>
					{ team &&
						<div className="hb-item" data-active>
							<div className="hb-between">
								<strong>{ team }</strong>
								<span className="hb-chip">
									<HandHeart />
									{ countLabel(data.points, "point") } · { countLabel(data.help, "aide") }
								</span>
							</div>
							<progress value={count} max={steps.length} aria-label="Étapes validées" />
							<small>
								{ count } sur { countLabel(steps.length, "découverte") } · Le temps de parcours ne compte pas.
							</small>
						</div> }
					{ !count &&
						<form
							className="hb-list"
							onSubmit={(e) => {
								e.preventDefault();
								void send({
									action: "team",
									team: String(new FormData(e.currentTarget).get("team")).trim(),
								});
							}}
						>
							<Field name="Créer ou rejoindre une équipe">
								<input name="team" required list="rally-teams" defaultValue={team ?? ""} minLength={2} maxLength={40} />
							</Field>
							<datalist id="rally-teams">
								{ data.teams.map(t =>
									<option key={t} value={t} />) }
							</datalist>
							<Button type="submit" tone={team ? "secondary" : "primary"} loading={busy}>
								{ team ? "Changer d’équipe" : "Rejoindre l’équipe" }
							</Button>
						</form> }
					<ol className="hb-list pl-3 border-l-2 border-teal/30">
						{ steps.map((s, i) =>
							<li className="hb-item" key={s.id} data-active={s === next}>
								<div className="hb-between">
									<strong>
										{ i + 1 }. { s.name }
									</strong>
									{ s.done &&
										<span className="hb-chip">
											<CircleCheck />
											Validé { s.at && dateLabel(s.at) }
										</span> }
								</div>
								{ s.clue && <p>{ s.clue }</p> }
								{ s === next && team &&
									<Checkpoint
										team={team}
										key={team}
										storage={checkpointKey(backendBaseUrl, user.id, event, team, s.id)}
										station={s}
										send={send}
										busy={busy}
									/> }
								{ s.code &&
									<details>
										<summary>Poste bénévole · { s.name }</summary>
										<div className="hb-list">
											{ s.from && s.until &&
												<small>
													{ dateLabel(s.from) } → { dateLabel(s.until) }
												</small> }
											<QRCodeSVG value={s.code} marginSize={4} size={184} className="max-w-full" />
											<strong>Code manuel · { s.code }</strong>
											<p>Équipes attendues · { s.expected.join(", ") || "Aucune" }</p>
											{ s.visits.map(t =>
												<div key={t} className="hb-between">
													<span>Passage reçu · { t }</span>
													<Button
														tone="secondary"
														disabled={busy}
														onClick={async () => {
															if (await send({
																action: "help",
																id: s.id,
																team: t,
															})) {
																toast.success("Entraide enregistrée");
															}
														}}
													>
														Remercier pour une aide
													</Button>
												</div>) }
										</div>
									</details> }
								{ manager && !s.visits.length &&
									<button
										className="text-red min-h-11 justify-self-start"
										disabled={busy}
										onClick={async () => {
											if (await ask({
												title: "Retirer cette étape ?",
												action: "Retirer",
												danger: true,
											})) {
												await send({
													action: "remove",
													id: s.id,
												});
											}
										}}
									>
										Retirer l’étape
									</button> }
							</li>) }
					</ol>
				</> }
		</div>
	);
}

function Checkpoint({
	team,
	station,
	send,
	busy,
	storage,
}: {
	team: string;
	station: Station;
	send: Send;
	busy: boolean;
	storage: string;
}) {
	const [saved, remember] = useState(() => {
		try {
			return localStorage.getItem(storage) ?? "";
		} catch {
			return "";
		}
	});
	const [code, enter] = useState(saved);
	const [open, show] = useState(!!saved);
	const [camera, scan] = useState(false);
	function clear() {
		try {
			localStorage.removeItem(storage);
		} catch {
			/* Local storage may be disabled. */
		}
		remember("");
	}
	async function submit() {
		const value = code.trim();
		if (!value) {
			return;
		}
		const result = await send({
			action: "check",
			team,
			id: station.id,
			code: value,
		}, (status) => {
			if (status !== -1) {
				return false;
			}
			try {
				localStorage.setItem(storage, value);
				remember(value);
			} catch {
				toast.error("Stockage indisponible. Gardez le code pour un nouvel essai.");
			}
			return true;
		});
		if (result?.steps.some(s => s.id === station.id && s.done)) {
			clear();
			toast.success("Passage validé");
		}
	}
	if (!open) {
		return (
			<Button disabled={busy} onClick={() => show(true)}>
				Valider le passage
			</Button>
		);
	}
	return (
		<form
			className="hb-list"
			onSubmit={(e) => {
				e.preventDefault();
				void submit();
			}}
		>
			<small>À l’arrêt uniquement. Scannez le code du poste ou saisissez-le ci-dessous.</small>
			{ camera ?
				<Scanner
					stop={() => scan(false)}
					read={(value) => {
						enter(value);
						scan(false);
					}}
				/> :
				<Button type="button" disabled={busy} tone="secondary" onClick={() => scan(true)}>
					<QrCode size={16} />
					Scanner le code QR
				</Button> }
			<Field name="Code du poste">
				<input required autoComplete="off" maxLength={128} value={code} onInput={e => enter(e.currentTarget.value)} />
			</Field>
			{ saved &&
				<div role="status" className="hb-list">
					<strong className="text-yellow">Sur cet appareil · validation non reçue</strong>
					<small>Au retour du réseau, renvoyez le code pour vérifier le passage.</small>
					<button
						type="button"
						className="text-red"
						onClick={() => {
							clear();
							enter("");
						}}
					>
						Effacer la saisie locale
					</button>
				</div> }
			<Button type="submit" loading={busy} disabled={camera || !code.trim()}>
				{ saved ? "Renvoyer le passage" : "Envoyer le passage" }
			</Button>
		</form>
	);
}

type Reader = { detect: (video: HTMLVideoElement) => Promise<{ rawValue: string }[]> };
function Scanner({
	stop, read,
}: {
	stop: () => void;
	read: (value: string) => void
}) {
	const video = useRef<HTMLVideoElement>(null);
	useEffect(() => {
		let active = true;
		let stream: MediaStream | undefined;
		let timer: number | undefined;
		function close() {
			active = false;
			clearTimeout(timer);
			stream?.getTracks().forEach(t => t.stop());
		}
		function fallback() {
			if (!active) {
				return;
			}
			close();
			toast.info("Caméra ou lecture QR indisponible. Saisissez le code du poste.");
			stop();
		}
		async function start() {
			const { BarcodeDetector } = window as Window & { BarcodeDetector?: new (o: { formats: string[] }) => Reader };
			if (!BarcodeDetector || !video.current) {
				return fallback();
			}
			const detector = new BarcodeDetector({ formats: ["qr_code"]});
			stream = await navigator.mediaDevices.getUserMedia({
				video: { facingMode: { ideal: "environment" }},
				audio: false,
			});
			if (!active || !video.current) {
				return close();
			}
			video.current.srcObject = stream;
			await video.current.play();
			async function detect() {
				if (!active || !video.current) {
					return;
				}
				const [hit] = await detector.detect(video.current);
				if (!active) {
					return;
				}
				if (hit?.rawValue && hit.rawValue.length <= 128) {
					close();
					read(hit.rawValue);
					return;
				}
				timer = window.setTimeout(() => detect().catch(fallback), 300);
			}
			await detect();
		}
		void start().catch(fallback);
		return close;
	}, []);
	return (
		<>
			<video playsInline muted ref={video} className="max-h-60 rounded-xl w-full" />
			<Button type="button" tone="secondary" onClick={stop}>
				Passer à la saisie manuelle
			</Button>
		</>
	);
}
