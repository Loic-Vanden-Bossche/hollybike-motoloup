import {
	activityOf, practices,
} from "./activities";
import { Planner } from "../workshop/Planner";
import { Slots } from "../workshop/Slots";
import { supplies } from "./supplies";
import { rideToolPath } from "./rideToolPath";
import type { TJourney } from "../types/TJourney";
import type { Bike } from "./Garage";
import { useMemo } from "preact/hooks";
import {
	attachMemories, replayTrack,
} from "./replay";
import { TrackMap } from "../journey/TrackMap";
import {
	WeatherOverlay, WeatherDetails,
} from "./WeatherOverlay";
import {
	useState, useRef, useEffect,
} from "preact/hooks";
import {
	Link, useNavigate, useLocation, useSearchParams,
} from "react-router-dom";
import {
	ArrowLeft, LocateFixed, RefreshCw,
} from "lucide-preact";
import { toast } from "react-toastify";
import {
	api, useApi,
} from "../utils/useApi";
import { useUser } from "../user/useUser";
import { useTheme } from "../theme/context";
import { EEventRole } from "../types/EEventRole";
import { EEventStatus } from "../types/EEventStatus";
import { EUserScope } from "../types/EUserScope";
import type { TEventDetail } from "../types/TEventDetail";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import {
	Feedback, dateLabel, download, Field, problem,
} from "./shared";
import {
	Point, Screen, keep, stored, fuelBridge, places, publisher, themeOptions,
} from "./mapBridge";
import {
	Line, Notice, forecast, nearby, readLine, copyRoute, gpx, variant, checkpoints,
} from "./routePlan";
import {
	localMinute, instant,
} from "../events/eventValues";

const types: Record<string, string> = {
	winter: "Fermeture hivernale",
	closed: "Fermeture",
	blocked: "Circulation bloquée",
	works: "Travaux",
	lanes: "Restriction",
	ice: "Verglas",
	snow: "Neige",
	surface: "Chaussée",
	gravel: "Gravillons",
	oil: "Hydrocarbures sur la chaussée",
	animals: "Animaux sur la chaussée",
	congestion: "Bouchon signalé",
	slow: "Trafic ralenti",
	accident: "Accident",
	obstacle: "Obstacle",
};
function Alternative({
	line,
	file,
	notice,
	all,
	from,
	to,
}: {
	line: Line;
	file: string;
	notice: Notice;
	all: Notice[];
	from: number;
	to: number;
}) {
	const [url, set] = useState("");
	const [error, fail] = useState("");
	const [pending, wait] = useState(false);
	const ctl = useRef<AbortController | null>(null);
	useEffect(
		() => () => {
			ctl.current?.abort();
			if (url) {
				URL.revokeObjectURL(url);
			}
		},
		[url],
	);
	async function calculate() {
		if (pending) {
			return;
		}
		wait(true);
		fail("");
		ctl.current = new AbortController();
		const { signal } = ctl.current;
		try {
			const shape = await variant(line, notice, all, from, to, async (body) => {
				const result = await api<{
					shape: Point[];
					cycle?: { variant: string }
				}>("/roadbooks/leg", {
					method: "POST",
					body,
					signal,
				});
				if (!result.data) {
					throw Error(result.status === 422 ? "Aucune variante trouvée entre les arrêts." : problem(result.status));
				}
				if (body.activity && body.activity !== "moto" && result.data.cycle?.variant !== body.variant) {
					throw Error("Le calcul cyclable est indisponible.");
				}
				return result.data.shape;
			});
			if (signal.aborted) {
				return;
			}
			if (!shape) {
				throw Error("Aucune variante vérifiable pour cet avis.");
			}
			set(URL.createObjectURL(new Blob(
				[
					JSON.stringify({
						type: "LineString",
						coordinates: shape,
					}),
				],
				{ type: "application/geo+json" },
			)));
		} catch (e) {
			if (!signal.aborted) {
				fail(e instanceof Error ? e.message : "Calcul indisponible.");
			}
		} finally {
			if (!signal.aborted) {
				wait(false);
			}
		}
	}
	if (!line.feature.properties?.roadbook?.doc) {
		return null;
	}
	return (
		<div className="hb-stack">
			{ url ?
				<>
					<strong>Variante calculée · arrêts conservés</strong>
					<small>
						Comparaison indicative. Ce calcul ne modifie pas la sortie. Vérifiez le tracé et la signalisation avant
						de partir.
					</small>
					<div className="hb-grid">
						<div>
							Initial
							<TrackMap file={file} loading={false} />
						</div>
						<div>
							Variante
							<TrackMap file={url} loading={false} />
						</div>
					</div>
				</> :
				<div>
					{ line.activity && line.activity !== "moto" && <small>Les points choisis sont transmis à BRouter via le serveur HollyBike pour le calcul à vélo.</small> }
					<Button tone="secondary" loading={pending} onClick={calculate}>
						Chercher une variante
					</Button>
				</div> }
			{ error && <p role="status">{ error }</p> }
		</div>
	);
}
function Conditions({
	line, start, end, file,
}: {
	line: Line;
	file: string;
	start: Date;
	end?: Date
}) {
	const [tick, retry] = useState(0);
	const {
		data, status,
	} = useApi<{
		published: number;
		notices: Notice[];
	}>("/roadbooks/conditions", [tick]);
	if (!data) {
		return <Feedback status={status} retry={() => retry(t => t + 1)} />;
	}
	const from = Math.max(Date.now(), +start) / 1000;
	const to = end && +end / 1000 > from ? +end / 1000 : from + 14400;
	const items = nearby(line.points, data.notices, from, to);
	return (
		<Card className="hb-stack">
			<div className="hb-between">
				<h2>Conditions de route</h2>
				<Button tone="secondary" onClick={() => retry(t => t + 1)}>
					<RefreshCw size={16} />
					Actualiser
				</Button>
			</div>
			<small>
				Bulletin DIR du { dateLabel(data.published * 1000) } · Réseau national couvert, dans un rayon de 150 m du
				tracé. { end && +end < Date.now() ? "Sortie passée, avis des quatre prochaines heures." : "" } Vérifiez la
				situation avant le départ.
			</small>
			{ items.length === 0 && <p>Aucun avis correspondant dans ce bulletin. La couverture est partielle.</p> }
			{ items.map(({
				notice: n, at, closest,
			}, i) =>
				<div key={`${data.published}-${i}`} className="hb-item">
					<div className="hb-between">
						<h3>
							{ types[n.kind] ?? n.kind } · { n.place }
						</h3>
						<span className="hb-chip">
							Km { (at / 1000).toLocaleString("fr-FR", { maximumFractionDigits: 1 }) } · à { Math.round(closest) } m
						</span>
					</div>
					<p>{ n.details }</p>
					<small>
						Depuis le { dateLabel(n.start * 1000) }
						{ n.end ? ` · Fin prévue le ${dateLabel(n.end * 1000)}` : "" }
					</small>
					{ n.points.length > 0 && n.points.length <= 8 && [
						"closed",
						"winter",
						"works",
						"obstacle",
						"animals",
						"gravel",
						"oil",
						"congestion",
						"slow",
						"accident",
						"blocked",
					].includes(n.kind) &&
						<Alternative line={line} file={file} notice={n} all={data.notices} from={from} to={to} /> }
				</div>) }
		</Card>
	);
}

export default function RideTools() {
	const {
		pathname, search,
	} = useLocation();
	const [params] = useSearchParams();
	const { user } = useUser();
	const event = Number(params.get("event"));
	const [tick, refresh] = useState(0);
	const details = useApi<TEventDetail>(`/events/${event}/details`, [tick], { if: !!event });
	const journey = event ? 0 : Number(params.get("journey"));
	const library = useApi<TJourney>(`/journeys/${ journey}`, [tick], { if: !!journey });
	if (journey && !library.data) { return <Feedback status={library.status} retry={() => refresh(t => t + 1)} />; }
	if (event && !details.data) {
		return <Feedback status={details.status} retry={() => refresh(t => t + 1)} />;
	}
	if (!user) {
		return null;
	}
	return (
		<Tool
			key={pathname + search + user.id}
			name={pathname.split("/")[1].toLowerCase()}
			library={library.data}
			details={details.data}
		/>
	);
}

function Tool({
	name, details, library,
}: {
	name: string;
	library?: TJourney;
	details?: TEventDetail
}) {
	const { user } = useUser();
	const {
		dark, palette,
	} = useTheme();
	const navigate = useNavigate();
	const [params] = useSearchParams();
	const event = details?.event;
	const stepID = Number(params.get("step"));
	const step = useMemo<TEventDetail["journey_steps"][number] | undefined>(
		() =>
			library ?
				{
					id: library.id,
					name: library.name,
					is_current: false,
					position: 1,
					journey: library,
					journey_id: library.id,
				} :
				details?.journey_steps.find(s => s.id === stepID),
		[
			library,
			details,
			stepID,
		],
	);
	const [line, load] = useState<Line>();
	const activity = activityOf(step?.activity ?? line?.activity ?? params.get("activity") ?? event?.activity);
	const supply = name === "supplies" || name === "fuel" && activity !== "moto";
	const replay = name === "replay",
		weather = name === "weather",
		conditions = name === "conditions",
		fuel = name === "fuel" && !supply,
		club = name === "places";
	const editable =
		!!user &&
		(!event || details?.callerParticipation?.role === EEventRole.Organizer || user.scope === EUserScope.Root) &&
		event?.status !== EEventStatus.Cancelled &&
		event?.status !== EEventStatus.Finished;
	const base = event ? `/events/${event.id}` : library ? `/journeys/view/${ library.id}` : "/journeys";
	const key = `hollybike.${user!.id}.${user!.association.id}.`;
	const draftKey = `${key}book.${event?.id ?? "library"}.${step?.id ?? "new"}${activity === "moto" ? "" : `.${activity}`}`;
	const [placesSnapshot, setPlaces] = useState<Awaited<ReturnType<typeof supplies>>>();
	const [supplyError, warn] = useState("");
	const [error, fail] = useState("");
	const [tick, retry] = useState(0);
	const [picker, pick] = useState<{
		points: Point[];
		resolve: (v: unknown) => void;
	}>();
	const [plan, preview] = useState<object>();
	const [weatherDetails, showWeatherDetails] = useState<WeatherDetails>();
	const [time, change] = useState(localMinute(event?.start_date_time ?? new Date()));
	const [fetching, wait] = useState(false);
	const [departure, select] = useState<Date>();
	const publish = useRef(publisher(event?.association.id ?? user!.association.id, event?.id));
	const frameRef = useRef<HTMLIFrameElement>(null);
	const [fuelReady, setFuelReady] = useState(false);
	const fuelKey = `${key}fuel`;
	const close = () => navigate(base);
	useEffect(() => {
		if (!supply || !step || event && event.association.id !== user?.association.id) { return; }
		const controller = new AbortController();
		supplies(controller.signal).then((result) => {
			if (!controller.signal.aborted) { setPlaces(result); warn(""); }
		}).catch((e) => {
			if (!controller.signal.aborted) { warn(e.message); }
		});
		return () => controller.abort();
	}, [
		supply,
		step,
		tick,
		event,
		user?.association.id,
	]);
	const bikes = useApi<{ bikes: Bike[] }>("/rider?garage=2", [], { if: fuel });
	const bike = bikes.data?.bikes.find(b => b.active && !b.archived)?.spec;
	const canImport = !!(bike?.tankDl && bike.consumptionDl && bike.fuel);
	function applyBike() {
		if (!bike?.tankDl || !bike.consumptionDl || !bike.fuel) {
			return;
		}
		const saved = keep(fuelKey, {
			...stored(fuelKey) ?? {},
			fuel: bike.fuel,
			consumption: bike.consumptionDl / 10,
			bike: {
				name: `${bike.brand} ${bike.model}`,
				tank: bike.tankDl / 10,
				reserve: 25,
			},
			reading: null,
		});
		if (!saved) {
			return toast.error("Stockage local indisponible.");
		}
		setFuelReady(false);
		retry(t => t + 1);
		toast.success("Moto importée. Indiquez votre autonomie restante dans Ma moto.");
	}
	useEffect(() => {
		if (!step) {
			return;
		}
		const ctl = new AbortController();
		readLine(step, ctl.signal)
			.then((result) => {
				if (!ctl.signal.aborted) {
					load(result);
				}
			})
			.catch(() => {
				if (!ctl.signal.aborted) {
					fail("Tracé indisponible. Réessayez ou rouvrez la sortie.");
				}
			});
		return () => ctl.abort();
	}, [tick, step]);
	useEffect(() => {
		if (!line || !step || !departure) {
			return;
		}
		const ctl = new AbortController();
		wait(true);
		const timer = setTimeout(() => ctl.abort(), 16000);
		let active = true;
		forecast(line, step, departure, ctl.signal)
			.then((p) => {
				if (active) {
					preview(p);
				}
			})
			.catch((e) => {
				if (active) {
					toast.error(e instanceof Error && e.name === "Error" ? e.message : "Météo indisponible.");
				}
			})
			.finally(() => {
				if (active) {
					wait(false);
					clearTimeout(timer);
				}
			});
		return () => {
			active = false;
			clearTimeout(timer);
			ctl.abort();
		};
	}, [
		departure,
		line,
		step,
	]);

	function start(frame: Screen) {
		const options = themeOptions(frame, !dark, palette.maps);
		if (replay && step && line) {
			const memories = !!details?.callerParticipation;
			if (memories && event) {
				attachMemories(frame, line.points, event.id, step.id);
			}
			if (
				!frame.openRide(replayTrack(line), {
					...options,
					title: step.name || step.journey.name,
					memories,
				})
			) {
				throw Error();
			}
			return;
		}
		if (weather) {
			if (!frame.openWeather(plan!, {
				...options,
				zone: Intl.DateTimeFormat().resolvedOptions().timeZone,
				onDetails: showWeatherDetails,
			})) {
				throw Error();
			}
			frame.document.getElementById("back")!.onclick = close;
			return;
		}
		if (fuel) {
			const stepId =
				details?.callerParticipation && event?.status === EEventStatus.Now && step?.is_current ?
					step.id :
					undefined;
			fuelBridge(frame, fuelKey, close, stepId);
			if (!frame.openFuel(
				{ points: line?.points ?? []},
				{
					...options,
					along: !!line,
					preferences: stored(fuelKey) ?? {},
					title: step?.name ?? "Stations à proximité",
					stepId,
				},
			)) { throw Error(); }
			setFuelReady(true);
			return;
		}
		const file = line?.feature?.properties?.roadbook?.version === 1 ? line.feature : undefined;
		const copy = params.has("copy") && editable;
		frame.onAddToCollection = ({
			name, point,
		}) => navigate("/collections", {
			state: {
				account: key,
				place: {
					name: name.slice(0, 80),
					point: point.slice(0, 2),
					kind: "other",
				},
			},
		});
		frame.flutter_inappwebview = {
			callHandler: async (channel, command, input) => {
				if (channel !== "roadbook") {
					return null;
				}
				switch (command) {
					case "back":
						return close();
					case "draft":
						return keep(draftKey, input);
					case "places":
						return places(input);
					case "station":
						if (activity !== "moto") { return null; }
						return new Promise(resolve =>
							pick({
								points: input,
								resolve,
							}));
					case "route": {
						const res = await api("/roadbooks/leg", {
							method: "POST",
							body: input,
						});
						return (
							res.data ?? {
								unroutable: res.status === 422,
								error: input.activity && res.status >= 500 ? "Calcul à vélo indisponible. Gardez le brouillon." : res.status === 422 ? "Aucune route trouvée entre ces points." : problem(res.status),
							}
						);
					}
					case "export":
						download(new Blob([input], { type: "application/gpx+xml" }), "hollybike.gpx");
						return true;
					case "save": {
						if (!editable || club) {
							return false;
						}
						const saved = await publish.current(input);
						if (!saved) {
							return false;
						}
						try {
							localStorage.removeItem(draftKey);
						} catch {
							/* Storage can be disabled. */
						}
						toast.success(event ? "Étape ajoutée à la sortie" : "Parcours enregistré dans la bibliothèque");
						navigate(event ? base : `/journeys/view/${saved}`);
						return true;
					}
					default:
						return null;
				}
			},
		};
		const draft =
			stored(draftKey) ??
			(copy && line ?
				file?.properties?.roadbook?.doc ??
					copyRoute(line.points, step?.name || "Mon parcours", event?.start_date_time ?? new Date()) :
				undefined);
		if (
			!frame.openRoadbook({
				...options,
				name: event?.name ?? "Ma balade",
				activity,
				supplyTrack: supply ? line?.points : undefined,
				supplies: placesSnapshot?.items ?? [],
				supplyError,
				start: event ? +event.start_date_time : Date.now(),
				generate: params.has("classic"),
				file: copy || supply ? undefined : file,
				placesOnly: club,
				club: !event || event.association.id === user?.association.id,
				library: !event,
				draft: copy && draft && !stored(draftKey) ? {
					...draft,
					activity,
				} : draft,
				consumption: stored(fuelKey)?.consumption,
			})
		) {
			throw new Error();
		}
	}
	const tool = replay ? "index" : weather ? "weather" : fuel ? "fuel" : "roadbook";
	if (supply && (!step || event && event.association.id !== user?.association.id || activity === "moto")) {
		return <Link to={base}>Ravitaillement indisponible · Retour</Link>;
	}
	if (
		(params.has("step") || weather || conditions || replay) && !step ||
		!editable && !fuel && !weather && !conditions && !step
	) {
		return <Link to={base}>Étape indisponible · Retour</Link>;
	}
	if (name === "roadbook" && params.has("generate") && editable) {
		const departure = event?.start_date_time ?? new Date();
		const place = step?.journey.start ?? details?.journey_steps[0]?.journey.start;
		const classic = new URLSearchParams(params);
		classic.delete("generate");
		classic.set("classic", "1");
		return (
			<div className="hb-stack hb-enter">
				<div className="hb-between">
					<Link className="hb-row" to={base}><ArrowLeft size={17}/>{ event?.name ?? "Bibliothèque" }</Link>
					<Link to={`?${classic}`}>Générateur sur la carte</Link>
				</div>
				<Planner
					activity={activity}
					start={line?.points[0] ?? (place ? [place.longitude, place.latitude] : undefined)}
					departure={+departure}
					onChoose={(doc) => {
						const suffix = doc.activity === "moto" ? "" : `.${doc.activity}`;
						const accountDraft = `${key}book.${event?.id ?? "library"}.new${suffix}`;
						if (stored(accountDraft) && !window.confirm("Remplacer le brouillon local de cette pratique par la boucle choisie ?")) {
							return;
						}
						if (!keep(accountDraft, doc)) {
							toast.error("Impossible de conserver ce brouillon. Vérifiez le stockage du navigateur.");
							return;
						}
						navigate(`/roadbook?activity=${doc.activity}${event ? `&event=${event.id}` : ""}`);
					}}
				/>
			</div>
		);
	}
	const invalid =
		name === "roadbook" &&
		line &&
		line.feature.properties?.roadbook?.version !== 1 &&
		!(params.has("copy") && editable);
	const reset = () => {
		fail("");
		retry(t => t + 1);
	};
	return (
		<div className="hb-stack hb-enter">
			<div className="hb-between">
				<Link to={base} className="hb-row">
					<ArrowLeft size={17} />
					{ event?.name ?? library?.name ?? "Bibliothèque" }
				</Link>
				{ step && <span className="hb-chip">{ practices[activity] }</span> }
				{ supply && <Button tone="secondary" onClick={() => retry(t => t + 1)}>Actualiser les lieux</Button> }
				{ event && <span className="hb-chip">{ step?.name ?? "Nouvelle étape" }</span> }
				{ line &&
					<Button
						tone="secondary"
						onClick={() => download(new Blob([gpx(line.points)], { type: "application/gpx+xml" }), "etape.gpx")}
					>
						Exporter GPX
					</Button> }
				{ invalid && <small>Tracé importé · La copie sera recalculée à partir de points de passage.</small> }
				{ name === "roadbook" && (!step || params.has("copy")) &&
					<div className="hb-row">
						<Link to={nameWithQuery(params, "generate")}>Générer une boucle</Link>
						<Button
							tone="secondary"
							onClick={() => {
								if (window.confirm("Effacer le brouillon local de ce parcours ?")) {
									try {
										localStorage.removeItem(draftKey);
										reset();
									} catch {
										toast.error("Impossible d’effacer le brouillon. Vérifiez le stockage du navigateur.");
									}
								}
							}}
						>
							Recommencer
						</Button>
					</div> }
				{ event && step && details?.callerParticipation &&
					<Link to={`/atelier/${event.id}?step=${step.id}${weather ? "&tab=weather" : conditions ? "&tab=notes" : ""}`}>
						{ weather ? "Comparer les tracés" : conditions ? "Observations" : "Contributions" }
					</Link> }
				{ name === "roadbook" && line && editable && !params.has("copy") &&
					<Link to={nameWithQuery(params, "copy")}>Modifier une copie</Link> }
				{ fuel && canImport && bike &&
					<Button tone="secondary" onClick={applyBike}>
						Utiliser ma { bike.brand } { bike.model }
					</Button> }
				{ fuel && fuelReady && !error &&
					<Button
						tone="secondary"
						onClick={() => frameRef.current?.contentDocument?.getElementById("center")?.click()}
					>
						<LocateFixed size={18} />
						Me localiser
					</Button> }
			</div>
			{ error ?
				<div className="hb-row" role="alert">
					{ error }
					{ replay && step && <TrackMap file={step.journey.file} loading={false} /> }
					<Button onClick={reset}>Réessayer</Button>
				</div> :
				step && !line || supply && !placesSnapshot && !supplyError ?
					<p role="status">Lecture du tracé…</p> :
					conditions && line && step?.journey.file ?
						<Conditions
							file={step.journey.file}
							line={line}
							start={event?.start_date_time ?? new Date()}
							end={event?.end_date_time}
						/> :
						invalid ?
							<TrackMap file={step?.journey.file} loading={false} /> :
							<>
								{ weather &&
						<Card className="hb-stack">
							<div className="hb-row">
								<Field name="Départ de cette étape">
									<input type="datetime-local" value={time} onChange={e => change(e.currentTarget.value)} />
								</Field>
								<Button
									disabled={!instant(time)}
									loading={fetching}
									onClick={() => {
										preview(undefined);
										select(instant(time));
									}}
								>
									Consulter la météo
								</Button>
							</div>
							<small>
								Simulation sans modifier la sortie. Seuls les points du parcours arrondis au millième de degré sont
								transmis à Open-Meteo.
							</small>
							{ line && step &&
								<details>
									<summary>Comparer les créneaux</summary>
									<StageWeather line={line} step={step} start={instant(time)?.getTime() ?? Date.now()}/>
								</details> }
						</Card> }
								{ (!weather || plan) &&
						<iframe
							ref={frameRef}
							key={tool + dark + tick + (placesSnapshot?.at ?? "") + supplyError}
							title={replay ? "Relecture 3D" : club ? "Carte du club" : tool}
							className="hb-maps"
							src={`${rideToolPath}${tool}.html`}
							onLoad={(e) => {
								try {
									start(e.currentTarget.contentWindow as Screen);
								} catch {
									fail("Cet outil n’a pas pu démarrer. Vérifiez la connexion et réessayez.");
								}
							}}
						/> }
							</> }
			{ weatherDetails &&
				<WeatherOverlay details={weatherDetails} day={!dark} close={() => showWeatherDetails(undefined)} /> }
			{ picker &&
				<StationPicker
					points={picker.points}
					fuelKey={fuelKey}
					finish={(v) => {
						picker.resolve(v);
						pick(undefined);
					}}
				/> }
		</div>
	);
}
function StageWeather({
	line, step, start,
}: {
	line: Line;
	step: TEventDetail["journey_steps"][number];
	start: number
}) {
	const stops = checkpoints(line, step);
	const end = stops[stops.length - 1];
	const pause = stops.reduce((n, s) => n + s.pause, 0);
	return <Slots
		start={start} routes={[
			{
				name: step.name || step.journey.name,
				shape: line.points.map(p => p.slice(0, 2)),
				seconds: Math.max(1, end.seconds - (pause - end.pause) * 60),
				pause,
				stops: stops.map(s => ({
					meters: Math.round(s.meters),
					pause: s.pause,
				})),
			},
		]}
	/>;
}
function nameWithQuery(params: URLSearchParams, mode: string) {
	const query = new URLSearchParams(params);
	query.set(mode, "1");
	return `?${query}`;
}
function StationPicker({
	points,
	fuelKey,
	finish,
}: {
	points: Point[];
	fuelKey: string;
	finish: (v: unknown) => void;
}) {
	const ref = useRef<HTMLDialogElement>(null);
	const [failed, fail] = useState(false);
	const {
		dark, palette,
	} = useTheme();
	useEffect(() => {
		const dialog = ref.current!;
		dialog.showModal();
		return () => dialog.close();
	}, []);
	return (
		<dialog ref={ref} aria-label="Choisir une station" className="m-auto bg-mantle rounded-3xl w-[min(95vw,62rem)]" onCancel={() => finish(null)}>
			{ failed ?
				<div className="hb-stack p-6">
					<p role="alert">La carte des stations est indisponible.</p>
					<div className="hb-row">
						<Button onClick={() => fail(false)}>Réessayer</Button>
						<Button tone="secondary" onClick={() => finish(null)}>Retour au parcours</Button>
					</div>
				</div> :
				<iframe
					title="Choisir une station"
					className="hb-maps"
					src={`${rideToolPath}fuel.html`}
					onError={() => fail(true)}
					onLoad={(e) => {
						try {
							const frame = e.currentTarget.contentWindow as Screen;
							fuelBridge(frame, fuelKey, () => finish(null), undefined, finish);
							if (!frame.openFuel({ points }, {
								...themeOptions(frame, !dark, palette.maps),
								picker: true,
								along: true,
								preferences: stored(fuelKey) ?? {},
							})) { fail(true); }
						} catch {
							fail(true);
						}
					}}
				/> }
		</dialog>
	);
}
