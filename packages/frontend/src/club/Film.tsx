import {
	useEffect, useLayoutEffect, useRef, useState,
} from "preact/hooks";
import { Link } from "react-router-dom";
import { useTheme } from "../theme/context";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import {
	api, useApi,
} from "../utils/useApi";
import {
	download, Feedback,
} from "./shared";
import {
	makeFilm, Reel,
} from "./filmRender";

export function Film({ id }: { id: number }) {
	const [open, toggle] = useState(false);
	const [revision, reload] = useState(0);
	return (
		<Card className="hb-stack">
			<div className="hb-between">
				<div>
					<h2>Film souvenir</h2>
					<small>Le parcours, les photos de la sortie et tout le groupe au générique.</small>
				</div>
				<Link className="ui-trigger px-4 py-3" to="/saison?vue=recit">Récit de saison</Link>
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
	if (!data) {
		return <Feedback status={status} retry={retry} />;
	}
	return (
		<div className="hb-stack mx-auto w-full max-w-md">
			<Player path={path} reel={data} retry={retry} />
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
	// The poster always sits on a dark background, including in day mode.
	const artwork = useTheme().palette.maps?.dark;
	const canvas = useRef<HTMLCanvasElement>(null);
	const [error, fail] = useState("");
	const [movie, load] = useState<Awaited<ReturnType<typeof makeFilm>>>();
	const [state, set] = useState<"pause" | "play" | "record">("pause");
	const [time, seek] = useState(0);
	const start = useRef(0);
	const frame = useRef(0);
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
			fail("Le contenu de la sortie a changé ou est indisponible. Rechargez le studio.");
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
				const video = await makeFilm(reel, signal, artwork);
				if (!signal.aborted && await valid(signal)) {
					load(video);
					if (!matchMedia("(prefers-reduced-motion: reduce)").matches) {
						set("play");
					}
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
	useLayoutEffect(() => {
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
		let stream: MediaStream | undefined,
			recorder: MediaRecorder | undefined;
		function stop() {
			ctl.abort();
			cancelAnimationFrame(frame.current);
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
					video.draw(ctx, 0);
					stream = ctx.canvas.captureStream(30);
					recorder = new MediaRecorder(stream, {
						mimeType: "video/webm",
						videoBitsPerSecond: 6000000,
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
						frame.current = requestAnimationFrame(draw);
					} else if (recorder) {
						recorder.stop();
					} else {
						set("pause");
					}
				};
				frame.current = requestAnimationFrame(draw);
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
		cancelAnimationFrame(frame.current);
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
				className="rounded-2xl max-w-full w-80 mx-auto"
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
					cancelAnimationFrame(frame.current);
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
				{ count(reel.participants, "participant") } · { count(movie.images, "photo") } · { count(movie.tracks, "tracé") }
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
