import { useTheme } from "../theme/context";
import { rideToolPath } from "./rideToolPath";
import {
	useEffect, useState,
} from "preact/hooks";
import {
	CloudRain, LocateFixed, Pause, Play,
} from "lucide-preact";
import { Modal } from "../components/Modal/Modal";
import { Button } from "../components/Button/Button";
import {
	Point, themeOptions,
} from "./mapBridge";
import {
	fetchRadar, RadarFrame,
} from "./radarTimeline";
import { dateLabel } from "./shared";

type RadarLocation = {
	kind: "radar";
	lines: Point[][];
	focus: Point;
	focusLabel: string;
};

export type WeatherDetails = RadarLocation | {
	kind: "passages";
	index: number;
	simulated: boolean;
	jump: (index: number) => void;
	stops: {
		name: string;
		time: string;
		distance: string;
		condition: string;
		rain: string;
		warning?: string;
	}[];
};

type RadarWindow = Window & {
	openRadar: (options: object) => boolean;
	radarFrame: (time: number, opacity: number, path: string) => void;
	radarFit: () => void;
	radarPause: () => void;
};

export function WeatherOverlay({
	details, day, close,
}: {
	details: WeatherDetails;
	day: boolean;
	close: () => void;
}) {
	const [attempt, retry] = useState(0);
	const title = details.kind === "radar" ? "Radar de précipitations" :
		details.simulated ? "Passages simulés" : "Horaires de passage";
	return (
		<Modal visible setVisible={close} title={title} width="w-full max-w-3xl">
			{ details.kind === "radar" ?
				<Radar key={attempt} location={details} day={day} retry={() => retry(n => n + 1)} /> :
				<div className="hb-list">
					<small>Sélectionnez un passage pour le retrouver sur la carte.</small>
					{ details.stops.map((stop, i) =>
						<button
							key={i} type="button" className="hb-item" aria-pressed={i === details.index}
							onClick={() => {
								details.jump(i);
								close();
							}}
						>
							<span className="hb-between">
								<strong>{ stop.name }</strong>
								<span className="hb-chip">{ stop.time } · { stop.distance }</span>
							</span>
							<span className="hb-between">
								{ stop.condition }
								<small className="hb-row"><CloudRain size={16}/>Pluie { stop.rain }</small>
							</span>
							{ stop.warning && <strong>{ stop.warning }</strong> }
						</button>) }
				</div> }
		</Modal>
	);
}

function Radar({
	location, day, retry,
}: {
	location: RadarLocation;
	day: boolean;
	retry: () => void;
}) {
	const { palette } = useTheme();
	const [map, ready] = useState<RadarWindow>();
	const [error, fail] = useState("");
	const [frames, update] = useState<RadarFrame[]>([]);
	const [index, select] = useState(0);
	const [displayed, show] = useState<number>();
	const [playing, play] = useState(false);
	const current = frames[index];
	const latest = frames[frames.length - 1];
	const mapError = "Carte radar indisponible. Vérifiez la connexion et la prise en charge de WebGL.";
	useEffect(() => {
		if (error) {
			return;
		}
		if (!map) {
			const timer = setTimeout(() => fail(mapError), 15000);
			return () => clearTimeout(timer);
		}
		let request: AbortController | undefined;
		const refresh = async () => {
			request?.abort();
			request = undefined;
			if (document.hidden) {
				play(false);
				map.radarPause();
				show(undefined);
				return;
			}
			const ctl = new AbortController();
			request = ctl;
			const timeout = setTimeout(() => ctl.abort(), 9000);
			try {
				const results = await fetchRadar(ctl.signal);
				if (request === ctl) {
					update(results);
					select(results.length - 1);
				}
			} catch {
				if (request === ctl) {
					fail("Observations RainViewer récentes indisponibles.");
				}
			} finally {
				clearTimeout(timeout);
			}
		};
		refresh();
		document.addEventListener("visibilitychange", refresh);
		const interval = setInterval(refresh, 300000);
		return () => {
			clearInterval(interval);
			document.removeEventListener("visibilitychange", refresh);
			request?.abort();
			request = undefined;
		};
	}, [map, error]);
	useEffect(() => {
		if (current && !error) {
			map?.radarFrame(current.time, 0.76, current.path);
		}
	}, [
		map,
		current,
		error,
	]);
	useEffect(() => {
		if (!playing || !current || displayed !== current.time || error) {
			return;
		}
		const timer = setTimeout(() => select(i => (i + 1) % frames.length), current === latest ? 1500 : 650);
		return () => clearTimeout(timer);
	}, [
		playing,
		current,
		displayed,
		error,
		frames,
	]);

	if (error) {
		return (
			<div className="hb-list" role="alert">
				<p>{ error } Fermez le radar pour retrouver vos prévisions.</p>
				<Button tone="secondary" onClick={retry}>Réessayer</Button>
			</div>
		);
	}
	return (
		<div className="hb-list">
			<div className="hb-between">
				<strong>{ location.focusLabel }</strong>
				<Button disabled={!map} tone="secondary" onClick={() => map?.radarFit()}>
					<LocateFixed size={16}/>Recentrer
				</Button>
			</div>
			<iframe
				src={`${rideToolPath}radar.html`} title="Précipitations sur le parcours"
				className="w-full h-[42dvh] rounded-2xl"
				onLoad={(e) => {
					try {
						const frame = e.currentTarget.contentWindow as RadarWindow;
						if (!frame.openRadar({
							...themeOptions(frame, day, palette.maps),
							...location,
							onStatus: (event: string, time?: number) => {
								if (event === "ready") { ready(frame); }
								if (event === "loaded") { show(time); }
								if (event === "error") { fail(mapError); }
								if (event === "failed") { fail("Impossible de charger les images radar."); }
							},
						})) { fail(mapError); }
					} catch { fail(mapError); }
				}}
			/>
			<p role="status">
				{ displayed ? `Observation du ${dateLabel(displayed * 1000)}` : "Chargement du radar…" }
				{ displayed && displayed !== current?.time && " · Actualisation…" }
				{ latest && latest.time < Date.now() / 1000 - 1200 && " · Bulletin en retard" }
			</p>
			{ frames.length > 1 &&
				<div className="hb-row">
					<Button tone="secondary" onClick={() => play(!playing)}>
						{ playing ? <><Pause size={16}/>Pause</> : <><Play size={16}/>Lire</> }
					</Button>
					<input
						className="flex-1 accent-teal" type="range" min={0} max={frames.length - 1} value={index}
						aria-label="Heure de l’observation" aria-valuetext={dateLabel(current.time * 1000)}
						onInput={(e) => {
							play(false);
							select(e.currentTarget.valueAsNumber);
						}}
					/>
				</div> }
			<small>
				Observations récentes · Zones grises hors couverture · { " " }
				<a href="https://www.rainviewer.com/" target="_blank" rel="noreferrer">RainViewer</a> · { " " }
				<a href="https://openfreemap.org/" target="_blank" rel="noreferrer">OpenFreeMap</a> · { " " }
				<a href="https://openmaptiles.org/" target="_blank" rel="noreferrer">© OpenMapTiles</a> · { " " }
				<a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noreferrer">© OpenStreetMap</a> · Mapzen
			</small>
		</div>
	);
}
