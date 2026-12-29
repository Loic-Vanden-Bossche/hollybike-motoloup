import {
	useEffect, useState,
} from "preact/hooks";
import {
	Route, Moon, Download,
} from "lucide-preact";
import { toast } from "react-toastify";
import { Button } from "../components/Button/Button";
import {
	download, Field,
} from "../club/shared";
import {
	practices, type Activity,
} from "../club/activities";
import {
	readLine, type Step, trackFile,
} from "../club/routePlan";
import { Comparison } from "../workshop/Comparison";
import type { Point } from "../workshop/model";
import { distance } from "../journey/metrics";
import {
	calendar, duration, nearest, validStops, type Context, type Stage,
} from "./model";
import { useSimulation } from "./Simulate";
import { useEventDecision } from "../events/EventDecision";

async function parse(file: File) {
	if (file.size > 12 * 1024 * 1024) { throw Error("Fichier GPX trop volumineux (12 Mo au maximum)."); }
	const xml = new DOMParser().parseFromString(await file.text(), "application/xml");
	const tracks = xml.querySelectorAll("trkseg, rte");
	if (xml.documentElement.localName !== "gpx" || tracks.length !== 1) { throw Error("Sélectionnez un fichier GPX avec une seule trace continue."); }
	const points = Array.from(tracks[0].querySelectorAll("trkpt, rtept"), (el) => {
		const point = ["lon", "lat"].map(k => Number(el.getAttribute(k) ?? "NaN"));
		const altitude = el.querySelector("ele")?.textContent?.trim();
		if (altitude) { point.push(Number(altitude)); }
		if (!point.every(Number.isFinite) || Math.abs(point[0]) > 180 || Math.abs(point[1]) > 90) { throw Error("Le GPX contient des coordonnées invalides."); }
		return point;
	});
	if (points.length < 2 || points.length > 30000) { throw Error("Le GPX doit contenir entre 2 et 30 000 points."); }
	return points;
}
type Split = {
	points: Point[];
	count: number;
	activity: Activity;
	minutes: number;
	load: number;
	range?: number;
	stops: number[];
};
export function Planner({
	ctx, steps,
}: {
	ctx?: Context;
	steps: Step[]
}) {
	const [file, setFile] = useState<Point[]>();
	const [id, choose] = useState(ctx?.view.stages[0]?.step ?? steps[0]?.id);
	const [shape, display] = useState<Point[]>([]);
	const [practice, setPractice] = useState<Activity>(ctx?.view.activity ?? "gravel");
	const [input, setInput] = useState<Split>();
	const [index, pick] = useState(0);
	const [km, move] = useState("");
	const [interactive, enable] = useState(false);
	const {
		ask, dialog,
	} = useEventDecision();
	const {
		result, simulate, clear, busy,
	} = useSimulation<{ stages: Stage[] }>(ctx);
	const step = steps.find(s => s.id === id);
	useEffect(() => {
		const request = new AbortController();
		display([]);
		if (step?.journey.file) {
			readLine(step, request.signal)
				.then((result) => {
					if (!request.signal.aborted) { display(result.points.map(p => p.slice(0, 2))); }
				})
				.catch(() => {});
		}
		return () => request.abort();
	}, [step?.journey.file]);
	const club = !!ctx;
	const trace = club ? shape : file ?? shape;
	const activity = club ? ctx.view.steps.find(s => s.id === id)?.activity ?? ctx.view.activity : practice;
	const stages = result?.stages ?? (ctx?.view.stages[0]?.step === id ? ctx?.view.stages : undefined) ?? [];
	const halts = stages.slice(0, -1);
	const corners = halts.map(s => s.line[s.line.length - 1]).filter(Boolean);
	const editable = !club || ctx.editable;
	const selected = stages[index];
	const stop = selected?.end;
	function reset() {
		clear();
		pick(0);
		setInput(undefined);
		move("");
	}
	async function calculate(split: Split) {
		const response = await simulate(club ? {
			action: "split",
			step: id,
			split,
		} : split);
		if (response) {
			setInput(split);
			move("");
		}
	}
	return (
		<div className="hb-stack">
			{ dialog }
			<h2 className="hb-row">
				<Route size={19} />
				Préparer les journées
			</h2>
			{ club && !steps.length &&
				<p>Pour répartir un long parcours, ajoutez d’abord une étape avec son tracé à la sortie.</p> }
			{ steps.length > 0 &&
				<Field name="Trace longue">
					<select
						value={id}
						onChange={(e) => {
							reset();
							choose(+e.currentTarget.value);
							setFile(undefined);
						}}
					>
						{ steps.map(s =>
							<option key={s.id} value={s.id}>
								{ s.name || s.journey.name }
							</option>) }
					</select>
				</Field> }
			{ !club && !steps.length &&
				<>
					<Field name="Trace continue GPX">
						<input
							type="file"
							accept=".gpx,application/gpx+xml"
							onChange={async (e) => {
								reset();
								setFile(undefined);
								const source = e.currentTarget.files?.[0];
								if (source) {
									try {
										setFile(await parse(source));
									} catch (err) {
										toast.error((err as Error).message);
									}
								}
							}}
						/>
					</Field>
					<small>
						Seuls les points du tracé et les paramètres sont envoyés pour le calcul. Aucune réservation ni
						publication dans le club.
					</small>
				</> }
			<div className="hb-grid">
				<div className="hb-list">
					{ stages.length || trace.length ?
						<Comparison
							current={stages.length ? stages.map(s => s.line) : [trace]}
							places={corners}
							title="Tracé et haltes de nuit"
							still={!interactive}
							onPick={(point) => {
								if (halts.length) { move(String(nearest(stages, point) / 1000)); }
							}}
						/> :
						<p className="hb-item">Le tracé apparaîtra ici dès qu’il sera disponible.</p> }
					{ !interactive && (stages.length > 0 || trace.length > 0) &&
						<Button tone="secondary" onClick={() => enable(true)}>
							Ouvrir la carte interactive
						</Button> }
				</div>
				{ editable &&
					<form
						className="hb-item"
						onInput={reset}
						onSubmit={async (e) => {
							e.preventDefault();
							const f = new FormData(e.currentTarget);
							pick(0);
							const points = club ? [] : file ?? shape;
							if (!club && points.length < 2) { return toast.warn("Chargez une trace continue."); }
							const count = ctx?.view.days.length ?? Number(f.get("days"));
							const split = {
								points,
								count,
								activity,
								minutes: Number(f.get("minutes")),
								load: Number(f.get("load")),
								range: Math.round(Number(f.get("range")) * 1000) || undefined,
								stops: [],
							};
							await calculate(split);
						}}
					>
						<div className="hb-grid">
							{ club ?
								<strong>
									{ ctx.view.days.length } journée{ ctx.view.days.length > 1 ? "s" : "" } · { practices[activity] }
								</strong> :
								<>
									<Field name="Pratique">
										<select value={practice} onChange={e => setPractice(e.currentTarget.value as Activity)}>
											{ Object.entries(practices).map(([v, n]) =>
												<option key={v} value={v}>
													{ n }
												</option>) }
										</select>
									</Field>
									<Field name="Journées">
										<input name="days" type="number" min="1" max="60" required defaultValue="3" />
									</Field>
								</> }
							<Field name="Temps par jour (min)">
								<input name="minutes" type="number" min="10" max="1440" required defaultValue="300" />
							</Field>
							<Field name="Chargement (kg)">
								<input name="load" type="number" min="0" max="150" step=".1" defaultValue="0" required />
							</Field>
							<Field name="Autonomie (km, facultatif)">
								<input name="range" type="number" min="1" max="5000" step=".1" />
							</Field>
						</div>
						<Button type="submit" loading={busy} disabled={club ? !step : trace.length < 2}>
							Répartir sur plusieurs jours
						</Button>
					</form> }
			</div>
			{ stages.length > 0 &&
				<>
					<div className="hb-grid">
						{ stages.map((s, i) => {
							const d = ctx?.view.days.find(day => day.id === s.day);
							const lodge = d?.bookings.find(b => b.kind === "stay");
							return (
								<div className="hb-item" data-active={index === i} key={s.day}>
									<h3>{ d ? calendar(d.date) : `Jour ${i + 1}` }</h3>
									<strong>
										{ distance(s.meters) } · { duration(s.minutes) }
									</strong>
									<small>
										{ s.ascent == null ? "Dénivelé inconnu" : `D+ ${s.ascent} m` } · du km { s.start / 1000 } au km{ " " }
										{ s.end / 1000 }
									</small>
									{ s.overTime && <span className="text-yellow">Temps disponible dépassé</span> }
									{ s.overRange && <span className="text-yellow">Autonomie dépassée</span> }
									{ (i < halts.length || lodge) &&
										<p className="hb-row">
											<Moon size={16} />
											{ lodge?.name ?? `Halte ${i + 1} · ${distance(s.end)}` }
										</p> }
									{ s.changes.length > 0 && <p className="text-yellow">À vérifier · { s.changes.join(", ") }</p> }
									{ editable && input && result && i < halts.length &&
										<Button
											tone="secondary"
											onClick={() => {
												pick(i);
												move(String(s.end / 1000));
											}}
										>
											Déplacer cette halte
										</Button> }
								</div>
							);
						}) }
					</div>
					{ input && result && halts.length > 0 &&
						<form
							className="hb-item"
							onSubmit={async (e) => {
								e.preventDefault();
								const stops = halts.map((s, i) =>
									i === index ? Math.round(Number(km || stop / 1000) * 1000) : s.end);
								if (!validStops(stops, stages[stages.length - 1].end)) { return toast.warn("Placez la halte entre la précédente et la suivante."); }
								await calculate({
									...input,
									stops,
								});
							}}
						>
							<div className="hb-row">
								<Field name="Halte à déplacer">
									<select
										value={index}
										onChange={(e) => {
											pick(+e.currentTarget.value);
											move("");
										}}
									>
										{ halts.map((s, i) =>
											<option key={s.day} value={i}>
												Nuit { i + 1 } · { distance(s.end) }
											</option>) }
									</select>
								</Field>
								<Field name="Depuis le départ (km)">
									<input
										type="number"
										step=".001"
										min="0"
										value={km || stop / 1000}
										onInput={e => move(e.currentTarget.value)}
										required
									/>
								</Field>
								<Button type="submit" loading={busy} tone="secondary">
									Recalculer les journées
								</Button>
							</div>
							<small>
								Choisissez le kilomètre ou cliquez sur le tracé de la carte interactive. Le recalcul ne déplace
								aucune réservation.
							</small>
						</form> }
					<div className="hb-row">
						{ ctx && ctx.editable && input && result &&
							<Button
								disabled={busy || !!km}
								loading={ctx.busy}
								onClick={async () => {
									const warnings = stages.flatMap(s => s.changes);
									if (
										await ask({
											title: "Confirmer la répartition ?",
											description: `Seul le découpage du tracé sera enregistré. Les dates, repas, couchages et billets restent inchangés. ${warnings.length ? `À vérifier · ${ warnings.join(", ")}` : ""}`,
											action: "Enregistrer ce découpage",
										})
									) {
										if (await ctx.send({
											action: "applySplit",
											step: id,
											split: input,
										})) { reset(); }
									}
								}}
							>
								Enregistrer ce découpage
							</Button> }
						<Button
							tone="secondary"
							onClick={() =>
								download(
									new Blob([
										trackFile(stages.map((s, i) => ({
											name: `Jour ${i + 1}`,
											points: s.line,
										}))),
									], { type: "application/gpx+xml" }),
									"voyage-apercu.gpx",
								)}
						>
							<Download size={15} />
							Télécharger l’aperçu GPX
						</Button>
					</div>
					<small>
						Les traits simplifiés de l’aperçu servent à préparer les haltes. Utilisez le parcours d’origine pour
						le guidage.
					</small>
				</> }
		</div>
	);
}
