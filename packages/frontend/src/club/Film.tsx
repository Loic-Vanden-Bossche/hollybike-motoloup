import {
	useEffect, useRef, useState,
} from "preact/hooks";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import {
	api, useApi,
} from "../utils/useApi";
import {
	download, Feedback, useAction,
} from "./shared";
import {
	makeFilm, Reel, Consent,
} from "./filmRender";

export function Film({ id }: { id: number }) {
	const [open, toggle] = useState(false);
	const [revision, reload] = useState(0);
	return (
		<Card className="hb-stack">
			<div className="hb-between">
				<div>
					<h2>Film souvenir</h2>
					<small>Revivre la sortie et gérer mes autorisations de partage</small>
				</div>
				<Button tone="secondary" onClick={() => toggle(!open)}>
					{ open ? "Fermer le studio" : "Ouvrir le studio" }
				</Button>
			</div>
			{ open && <Studio key={revision} path={`/events/${id}/film`} retry={() => reload(t => t + 1)} /> }
		</Card>
	);
}
function Studio({
	path, retry,
}: {
	path: string;
	retry: () => void
}) {
	const {
		data, status,
	} = useApi<Reel>(path);
	const {
		run, busy,
	} = useAction();
	const [start, prepare] = useState(false);
	const [change, set] = useState<Consent>();
	if (!data) {
		return <Feedback status={status} retry={retry} />;
	}
	const current = change ?? data.consent;
	const labels = {
		track: "Mon tracé GPS",
		credit: "Mon nom au générique",
		photos: "Mes photos partagées",
	};
	return (
		<div className="hb-grid">
			<div className="hb-stack">
				<strong>Mon accord pour cette sortie</strong>
				<p>
					Les participants pourront exporter et partager le film. Un retrait concerne les prochains exports. Les
					vidéos déjà téléchargées restent disponibles.
				</p>
				{ (Object.keys(labels) as (keyof Consent)[]).map(k =>
					<label key={k} className="hb-row">
						<input
							type="checkbox"
							checked={current[k]}
							disabled={busy || k === "photos" && !data.publicPhotos}
							onChange={(e) => {
								prepare(false);
								set({
									...current,
									[k]: e.currentTarget.checked,
								});
							}}
						/>
						{ labels[k] }
					</label>) }
				{ !data.publicPhotos && <small>Partagez vos photos dans la galerie pour pouvoir les inclure.</small> }
				<div>
					<Button disabled={!change || busy} onClick={() => run<Reel>(path, current, retry, "PUT")}>
						Enregistrer mon choix
					</Button>
				</div>
			</div>
			<div className="hb-stack">
				<strong>
					{ count(data.photos.length, "photo") } · { count(data.tracks.length, "tracé partagé", "tracés partagés") }
				</strong>
				{ start ?
					<Player path={path} reel={data} retry={retry} /> :
					<>
						<p>
							Montage vertical à partir des étapes et d’une sélection de dix photos et huit tracés au maximum. Les
							déplacements sont illustratifs.
						</p>
						<div>
							<Button disabled={busy || !!change} onClick={() => prepare(true)}>
								Préparer le film
							</Button>
						</div>
					</> }
			</div>
		</div>
	);
}
function Player({
	reel, path, retry,
}: {
	reel: Reel;
	path: string;
	retry: () => void
}) {
	const canvas = useRef<HTMLCanvasElement>(null);
	const [error, fail] = useState("");
	const [movie, load] = useState<Awaited<ReturnType<typeof makeFilm>>>();
	const [state, set] = useState<"pause" | "play" | "record">("pause");
	const [time, seek] = useState(0);
	const start = useRef(0);
	const recording = state === "record";
	const supported =
		typeof MediaRecorder !== "undefined" &&
		MediaRecorder.isTypeSupported("video/webm") &&
		!!HTMLCanvasElement.prototype.captureStream;
	async function valid(signal: AbortSignal) {
		const response = await api<Reel>(path, { signal });
		if (signal.aborted) {
			return false;
		}
		if (!reel.revision || response.data?.revision !== reel.revision) {
			fail("Impossible de confirmer les autorisations actuelles. Rechargez le studio.");
			return false;
		}
		return true;
	}
	useEffect(() => {
		const ctl = new AbortController();
		const { signal } = ctl;
		const timeout = setTimeout(() => {
			fail("Préparation trop longue. Réessayez.");
			ctl.abort();
		}, 60000);
		void (async () => {
			try {
				if (!await valid(signal)) {
					return;
				}
				const video = await makeFilm(reel, signal);
				if (!signal.aborted && await valid(signal)) {
					load(video);
				}
			} catch (e) {
				if (!signal.aborted) {
					fail(e instanceof Error && e.message || "Impossible de charger le film.");
				}
			} finally {
				clearTimeout(timeout);
			}
		})();
		return () => {
			clearTimeout(timeout);
			ctl.abort();
		};
	}, [reel]);
	useEffect(() => {
		const ctx = canvas.current?.getContext("2d");
		if (!ctx || !movie || error) {
			return;
		}
		if (state === "pause") {
			movie.draw(ctx, start.current);
			return;
		}
		const ctl = new AbortController();
		const { signal } = ctl;
		let frame = 0,
			stream: MediaStream | undefined,
			recorder: MediaRecorder | undefined;
		function stop() {
			ctl.abort();
			cancelAnimationFrame(frame);
			if (recorder?.state === "recording") {
				recorder.stop();
			}
			stream?.getTracks().forEach(t => t.stop());
		}
		function interrupted() {
			if (recording && document.hidden) {
				stop();
				fail("Export interrompu. Gardez cet onglet visible pendant le rendu.");
			}
		}
		document.addEventListener("visibilitychange", interrupted);
		const video = movie;
		void (async () => {
			try {
				if (recording) {
					if (!await valid(signal)) {
						return;
					}
					stream = ctx.canvas.captureStream(30);
					recorder = new MediaRecorder(stream, {
						mimeType: "video/webm",
						videoBitsPerSecond: 4000000,
					});
					const chunks: Blob[] = [];
					recorder.ondataavailable = (e) => {
						if (e.data.size) {
							chunks.push(e.data);
						}
					};
					recorder.onerror = () => {
						stop();
						fail("Enregistrement interrompu.");
					};
					recorder.onstop = async () => {
						if (!signal.aborted && await valid(signal)) {
							if (chunks.length) {
								download(new Blob(chunks, { type: "video/webm" }), "hollybike.webm");
							} else {
								fail("Aucune image exportée.");
							}
							set("pause");
						}
					};
					recorder.start();
				}
				const begin = performance.now() - start.current * 1000;
				const draw = (now: number) => {
					const t = Math.min(video.seconds, Math.max(0, (now - begin) / 1000));
					start.current = t;
					video.draw(ctx, t);
					seek(t);
					if (t < video.seconds) {
						frame = requestAnimationFrame(draw);
					} else if (recorder) {
						recorder.stop();
					} else {
						set("pause");
					}
				};
				frame = requestAnimationFrame(draw);
			} catch {
				stop();
				fail("Ce navigateur ne permet pas cet export.");
			}
		})();
		return () => {
			document.removeEventListener("visibilitychange", interrupted);
			stop();
		};
	}, [
		movie,
		state,
		error,
	]);
	if (error) {
		return (
			<div role="alert">
				{ error } <Button onClick={retry}>Recharger</Button>
			</div>
		);
	}
	if (!movie) {
		return <p role="status">Préparation du montage…</p>;
	}
	function begin(s: "play" | "record") {
		if (s === "record" || time >= movie!.seconds) {
			start.current = 0;
		}
		set(s);
	}
	return (
		<>
			<canvas
				width={720}
				height={1280}
				ref={canvas}
				className="rounded-2xl max-w-full w-64 mx-auto"
				aria-label="Film souvenir de la sortie"
			/>
			<input
				aria-label="Position dans le film"
				type="range"
				min={0}
				max={movie.seconds}
				step={0.1}
				value={time}
				disabled={recording}
				onInput={(e) => {
					const t = Number(e.currentTarget.value);
					start.current = t;
					seek(t);
					set("pause");
					movie.draw(canvas.current!.getContext("2d")!, t);
				}}
			/>
			<div className="hb-between">
				<span>
					{ Math.floor(time) } / { movie.seconds } s
				</span>
				<Button onClick={() => state === "pause" ? begin("play") : set("pause")}>
					{ recording ? "Annuler l’export" : state === "play" ? "Pause" : "Lire" }
				</Button>
				{ supported && !recording &&
					<Button tone="secondary" onClick={() => begin("record")}>
						Exporter en WebM
					</Button> }
			</div>
			<small>
				{ count(movie.images, "photo") } · { count(movie.tracks, "tracé") }
				{ movie.skipped > 0 && ` · ${ count(movie.skipped, "média indisponible", "médias indisponibles")}` }
			</small>
			{ recording && <p role="status">Laissez cet onglet visible pendant l’export.</p> }
			{ !supported && <p>Export indisponible sur ce navigateur.</p> }
		</>
	);
}

function count(n: number, single: string, plural = `${single }s`) {
	return `${n } ${ n > 1 ? plural : single}`;
}
